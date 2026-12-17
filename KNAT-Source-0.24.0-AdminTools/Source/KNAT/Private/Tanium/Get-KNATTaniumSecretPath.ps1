function Get-KNATTaniumSecretPath {
    <#
    .SYNOPSIS
        Returns the folder and file used for a saved Tanium API token.

    .DESCRIPTION
        The default folder is %LOCALAPPDATA%\KNAT\Secrets (from
        [Environment]::GetFolderPath('LocalApplicationData')), outside Documents\KNAT, which the
        support bundle and operation history read. -SecretRoot replaces the folder, mainly for
        tests; it must be an absolute path on a local drive. UNC, URI, provider-qualified,
        wildcard, relative and mapped-network paths are rejected, as for the GUI operation root.
        The folder does not have to exist. Nothing is created or read here. ExpiryPath is the
        file beside the token that records when the token expires (a date, never the token).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    $fail = {
        param([string]$Reason)
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SECRET_ROOT_INVALID' -Category 'Validation' -Message $Reason)
    }

    $isDefault = [string]::IsNullOrWhiteSpace($SecretRoot)
    if ($isDefault) {
        $localApplicationData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
        if ([string]::IsNullOrWhiteSpace($localApplicationData)) {
            & $fail 'The local application data folder of the current user is not available, so a Tanium API token cannot be saved or read.'
        }
        $root = [IO.Path]::Combine($localApplicationData, 'KNAT', 'Secrets')
    }
    else {
        $candidate = $SecretRoot.Trim()
        if ($candidate.Length -gt 240) {
            & $fail 'The -SecretRoot path must be 240 characters or fewer.'
        }
        $hasNetworkPrefix = (
            $candidate.Length -ge 2 -and
            (($candidate[0] -eq [char]92 -and $candidate[1] -eq [char]92) -or
             ($candidate[0] -eq [char]47 -and $candidate[1] -eq [char]47))
        )
        if ($hasNetworkPrefix -or
            $candidate -match '^[A-Za-z][A-Za-z0-9+.-]*://' -or
            $candidate -match '^[^\\/:]+::' -or
            ($candidate -match '^[^\\/:]+:' -and $candidate -notmatch '^[A-Za-z]:[\\/]')) {
            & $fail 'The -SecretRoot folder must be a local file-system path.'
        }
        if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($candidate)) {
            & $fail 'The -SecretRoot path cannot contain wildcard characters.'
        }
        if ($candidate -notmatch '^[A-Za-z]:[\\/]') {
            & $fail 'The -SecretRoot folder must be an absolute path that starts with a drive letter, such as C:\.'
        }
        try {
            $root = [IO.Path]::GetFullPath($candidate)
        }
        catch {
            & $fail "The -SecretRoot path is not valid: $($_.Exception.Message)"
        }
        $driveRoot = [IO.Path]::GetPathRoot($root)
        $driveType = $null
        try {
            $driveType = Get-KNATGuiDriveType -DriveRoot $driveRoot
        }
        catch {
            & $fail "The -SecretRoot drive could not be validated as local: $driveRoot"
        }
        if ($driveType -eq [IO.DriveType]::Network) {
            & $fail 'The -SecretRoot folder cannot be on a mapped network drive.'
        }
        if ($root.Length -gt $driveRoot.Length) {
            $root = $root.TrimEnd([char]92, [char]47)
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        Root          = $root
        Path          = [IO.Path]::Combine($root, 'tanium-api-token.json')
        TemporaryPath = [IO.Path]::Combine($root, 'tanium-api-token.json.tmp')
        ExpiryPath    = [IO.Path]::Combine($root, 'tanium-api-token.expiry.json')
        IsDefault     = [bool]$isDefault
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.SecretPath')
    return $result
}
