function Write-KNATTaniumSavedApiToken {
    <#
    .SYNOPSIS
        Saves a Tanium API token encrypted with Windows DPAPI for the current user.

    .DESCRIPTION
        Writes the envelope
        { SchemaVersion, Protection = 'DPAPI-CurrentUser', ServerUrl, SavedAt, EncryptedToken }
        as UTF-8 JSON without BOM. EncryptedToken is ConvertFrom-SecureString output without
        -Key (DPAPI, current user, on Windows PowerShell 5.1 and PowerShell 7); the plaintext is
        never written. The file is written as tanium-api-token.json.tmp in the same folder and then
        swapped in, and its access list is reduced to the current user (FullControl) without
        inherited entries. The folder gets the same access list when KNAT creates it or when it
        is the default %LOCALAPPDATA%\KNAT\Secrets folder; an existing folder given with
        -SecretRoot keeps its own access list. Replaces an existing saved token.

        DPAPI protects against other users and offline copies of the file, not against code that
        runs as the same Windows user.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [Parameter(Mandatory)]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    $secretPath = Get-KNATTaniumSecretPath -SecretRoot $SecretRoot
    $currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().User

    # Set-Acl also rewrites the audit section (SACL) when the item's access rules are already
    # protected, and that needs SeSecurityPrivilege, which a normal account does not hold: a
    # second save on a normal account then failed. SetAccessControl writes only the sections
    # this code changed (the access rules), so it works on any account.
    $setAccess = {
        param([string]$Path, [System.Security.AccessControl.FileSystemSecurity]$Security)
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if ($null -ne $item.PSObject.Methods['SetAccessControl']) { $item.SetAccessControl($Security) }
        else { [System.IO.FileSystemAclExtensions]::SetAccessControl($item, $Security) }
    }

    $folderCreated = $false
    if (-not [IO.Directory]::Exists($secretPath.Root)) {
        $null = [IO.Directory]::CreateDirectory($secretPath.Root)
        $folderCreated = $true
    }
    if ($folderCreated -or $secretPath.IsDefault) {
        $folderSecurity = New-Object System.Security.AccessControl.DirectorySecurity
        $folderSecurity.SetAccessRuleProtection($true, $false)
        $folderRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            $currentUser,
            [System.Security.AccessControl.FileSystemRights]::FullControl,
            ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
            [System.Security.AccessControl.PropagationFlags]::None,
            [System.Security.AccessControl.AccessControlType]::Allow)
        $folderSecurity.AddAccessRule($folderRule)
        & $setAccess $secretPath.Root $folderSecurity
    }

    $setFileAccess = {
        param([string]$Path)
        $fileSecurity = New-Object System.Security.AccessControl.FileSecurity
        $fileSecurity.SetAccessRuleProtection($true, $false)
        $fileRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            $currentUser,
            [System.Security.AccessControl.FileSystemRights]::FullControl,
            [System.Security.AccessControl.AccessControlType]::Allow)
        $fileSecurity.AddAccessRule($fileRule)
        & $setAccess $Path $fileSecurity
    }

    $savedAt = [datetimeoffset]::UtcNow
    $envelope = [ordered]@{
        SchemaVersion  = '1.0'
        Protection     = 'DPAPI-CurrentUser'
        ServerUrl      = [string]$Settings.ServerUrl
        SavedAt        = $savedAt.ToString('o', [System.Globalization.CultureInfo]::InvariantCulture)
        EncryptedToken = (ConvertFrom-SecureString -SecureString $ApiToken -ErrorAction Stop)
    }
    $json = ConvertTo-Json -InputObject ([pscustomobject]$envelope) -Depth 4
    $encoding = New-Object System.Text.UTF8Encoding($false)

    try {
        [IO.File]::WriteAllText($secretPath.TemporaryPath, $json + [Environment]::NewLine, $encoding)
        & $setFileAccess $secretPath.TemporaryPath
        if ([IO.File]::Exists($secretPath.Path)) {
            # [NullString]::Value: PowerShell would pass $null to a string parameter as an empty string.
            [IO.File]::Replace($secretPath.TemporaryPath, $secretPath.Path, [NullString]::Value)
        }
        else {
            [IO.File]::Move($secretPath.TemporaryPath, $secretPath.Path)
        }
        # File.Replace keeps the access list of the file it replaces, so set it again.
        & $setFileAccess $secretPath.Path
    }
    finally {
        if ([IO.File]::Exists($secretPath.TemporaryPath)) {
            try { [IO.File]::Delete($secretPath.TemporaryPath) } catch { }
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        Path          = $secretPath.Path
        ServerUrl     = [string]$Settings.ServerUrl
        SavedAt       = $savedAt
        Protection    = 'DPAPI-CurrentUser'
        TokenIncluded = $false
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.SavedToken')
    return $result
}
