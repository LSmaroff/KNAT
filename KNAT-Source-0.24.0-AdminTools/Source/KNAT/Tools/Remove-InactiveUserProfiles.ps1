#Requires -Version 5.1
# Administrator rights are checked at run time instead of with #Requires -RunAsAdministrator,
# so the script can relaunch itself elevated (for example from "Run with PowerShell").

<#
.SYNOPSIS
    Removes stale Windows user profiles and optionally removes explicitly selected
    certificates from Cert:\LocalMachine\My.

.DESCRIPTION
    A profile is removed only when ALL of the following are true:
      - It belongs to a local, Active Directory, or Microsoft Entra ID user
        (SID S-1-5-21-* or S-1-12-1-*). Service, virtual, IIS app pool and other
        non-user accounts are never touched.
      - It is not the built-in Administrator (RID 500), even if that account was renamed.
      - It is not loaded, special, temporary, or mandatory.
      - It is not a roaming profile, unless -IncludeRoamingProfiles is used.
      - It has been inactive for at least -InactiveForDays, unless
        -IncludeAllUnloadedProfiles is used.
      - It is not excluded by folder name, account name, or SID.

    Inactivity is measured from the ProfileList registry timestamps
    (LocalProfileLoadTime* / LocalProfileUnloadTime*), taking the later of the two.
    Win32_UserProfile.LastUseTime is only a fallback, because antivirus, indexing and
    other software that touches NTUSER.DAT can refresh it on every profile.

    If -InactiveForDays is omitted, the script prompts for it. In a non-interactive
    session it stops with an error instead of hanging.

    Machine certificates are removed only when their exact thumbprints are supplied.
    The script does not infer certificate ownership from a deleted user SID, EKU,
    Smart Card status, certificate subject, or issuer. Private keys are left in place.

    Every run, including -WhatIf runs, writes a new log. The log file is created with
    CreateNew semantics, so an existing file or link at the log path is never
    overwritten or followed.

.PARAMETER ExcludedProfiles
    Profile folder names, account names (DOMAIN\user or user), or SIDs to protect.
    A folder name also matches its suffixed variants, so 'SDC_Admin' protects
    'SDC_Admin.CONTOSO' and 'SDC_Admin.000'.

.PARAMETER InactiveForDays
    Minimum number of days (1-3650) since last use before a profile is eligible
    for removal. If omitted, the script prompts. Cannot be combined with
    -IncludeAllUnloadedProfiles.

.PARAMETER IncludeAllUnloadedProfiles
    Removes all eligible unloaded profiles regardless of last use.
    Use only when that broad deletion scope is explicitly intended.

.PARAMETER IncludeRoamingProfiles
    Allows deletion of profiles whose Win32_UserProfile.Status has the Roaming flag.

.PARAMETER CleanMachineCertificates
    Enables removal of certificates explicitly identified through
    -MachineCertificateThumbprint.

.PARAMETER MachineCertificateThumbprint
    One or more SHA-1 certificate thumbprints in Cert:\LocalMachine\My to remove.

.PARAMETER LogPath
    Full path for the execution log. The file must not already exist.
    Defaults to %SystemRoot%\Logs\UserProfileCleanup\, which only administrators
    can write to.

.EXAMPLE
    .\Remove-InactiveUserProfiles.ps1 -WhatIf -Verbose

    Prompts for the inactivity threshold, then reports intended actions.

.EXAMPLE
    .\Remove-InactiveUserProfiles.ps1 -InactiveForDays 45 -WhatIf -Verbose

.EXAMPLE
    .\Remove-InactiveUserProfiles.ps1 `
        -InactiveForDays 60 `
        -ExcludedProfiles 'SDC_Admin', 'USAF_Admin', 'CONTOSO\Tier0Admin' `
        -Confirm

.EXAMPLE
    .\Remove-InactiveUserProfiles.ps1 -InactiveForDays 90 -Confirm:$false

    Unattended run (SYSTEM, Intune, ConfigMgr, scheduled task). Both
    -InactiveForDays and -Confirm:$false are required when nobody can answer prompts.

.EXAMPLE
    .\Remove-InactiveUserProfiles.ps1 `
        -InactiveForDays 30 `
        -CleanMachineCertificates `
        -MachineCertificateThumbprint '0123456789ABCDEF0123456789ABCDEF01234567' `
        -WhatIf

.NOTES
    ConfirmImpact is High, so every deletion prompts by default. Use -Confirm:$false
    for unattended runs.
#>

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
[OutputType([string])]
param (
    [Parameter()]
    [string[]]$ExcludedProfiles = @(
        'Default',
        'Public',
        'Administrator',
        'SDC_Admin',
        'USAF_Admin'
    ),

    [Parameter()]
    [ValidateRange(1, 3650)]
    [int]$InactiveForDays,

    [Parameter()]
    [switch]$IncludeAllUnloadedProfiles,

    [Parameter()]
    [switch]$IncludeRoamingProfiles,

    [Parameter()]
    [switch]$CleanMachineCertificates,

    [Parameter()]
    [string[]]$MachineCertificateThumbprint = @(),

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$LogPath = (
        Join-Path -Path $env:SystemRoot -ChildPath (
            'Logs\UserProfileCleanup\UserProfileCleanup_{0}.log' -f (Get-Date -Format 'yyyyMMdd_HHmmss')
        )
    )
)

Set-StrictMode -Version Latest

# Win32_UserProfile.Status bit flags.
$StatusTemporary = 0x1
$StatusRoaming = 0x2
$StatusMandatory = 0x4

# Only real user accounts are eligible: local/AD (S-1-5-21-*) and Entra ID (S-1-12-1-*).
# The strict pattern also guarantees the SID is safe to embed in a WQL filter.
$EligibleSidPattern = '^S-1-(5-21|12-1)(-\d+){4,}$'
$BuiltInAdministratorSidPattern = '^S-1-5-21-\d+-\d+-\d+-500$'

$script:LogWriter = $null

#region Helper functions

function Write-ScriptLog {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Message,

        [Parameter()]
        [ValidateSet('INFO', 'WARN', 'ERROR')]
        [string]$Level = 'INFO'
    )

    $logEntry = '[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message

    try {
        # Writes through a .NET stream rather than Add-Content, so -WhatIf and -Confirm
        # on the script never suppress or prompt for log writes.
        $script:LogWriter.WriteLine($logEntry)
    }
    catch {
        throw "Unable to write to required log file '$LogPath'. $($_.Exception.Message)"
    }

    switch ($Level) {
        'WARN' { Write-Warning $Message }
        'ERROR' { Write-Error -Message $Message -ErrorAction Continue }
        default { Write-Verbose $Message }
    }
}

function Open-ScriptLog {
    [CmdletBinding()]
    [OutputType([System.IO.StreamWriter])]
    param (
        [Parameter(Mandatory)]
        [string]$Path
    )

    $directory = [System.IO.Path]::GetDirectoryName($Path)

    if ([string]::IsNullOrWhiteSpace($directory)) {
        throw "LogPath must include a directory path. Received: '$Path'"
    }

    [void][System.IO.Directory]::CreateDirectory($directory)

    # Refuse to log through a junction or symbolic link anywhere in the directory chain.
    $current = [System.IO.DirectoryInfo]::new($directory)
    while ($null -ne $current) {
        if ($current.Exists -and
            ($current.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
            throw "Log directory chain contains a junction or symbolic link: '$($current.FullName)'."
        }
        $current = $current.Parent
    }

    if (Test-NonAdminWritableDirectory -Path $directory) {
        Write-Warning (
            "Log directory '$directory' is writable by non-administrators. " +
            'Log contents could be read or tampered with. Consider the default log location.'
        )
    }

    # CreateNew fails if anything (file, symlink, hard link) already exists at the path,
    # so a pre-planted file or link cannot redirect or pre-own the log.
    $stream = [System.IO.FileStream]::new(
        $Path,
        [System.IO.FileMode]::CreateNew,
        [System.IO.FileAccess]::Write,
        [System.IO.FileShare]::Read
    )

    $writer = [System.IO.StreamWriter]::new($stream, [System.Text.UTF8Encoding]::new($false))
    $writer.AutoFlush = $true

    return $writer
}

function Test-NonAdminWritableDirectory {
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)]
        [string]$Path
    )

    # Everyone, Authenticated Users, Interactive, BUILTIN\Users
    $broadSids = @('S-1-1-0', 'S-1-5-11', 'S-1-5-4', 'S-1-5-32-545')
    $writeRights = [System.Security.AccessControl.FileSystemRights]::WriteData -bor
                   [System.Security.AccessControl.FileSystemRights]::AppendData

    try {
        $rules = (Get-Acl -LiteralPath $Path -ErrorAction Stop).GetAccessRules(
            $true, $true, [System.Security.Principal.SecurityIdentifier]
        )

        foreach ($rule in $rules) {
            if ($rule.AccessControlType -eq 'Allow' -and
                $broadSids -contains $rule.IdentityReference.Value -and
                ($rule.FileSystemRights -band $writeRights)) {
                return $true
            }
        }
    }
    catch {
        Write-Verbose "Could not evaluate ACL for '$Path'. $($_.Exception.Message)"
    }

    return $false
}

function Test-IsAdministrator {
    [CmdletBinding()]
    [OutputType([bool])]
    param ()

    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()

    return ([System.Security.Principal.WindowsPrincipal]$identity).IsInRole(
        [System.Security.Principal.WindowsBuiltInRole]::Administrator
    )
}

function ConvertTo-PowerShellLiteral {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return '$null'
    }

    if ($Value -is [System.Management.Automation.SwitchParameter] -or $Value -is [bool]) {
        return '$' + ([bool]$Value).ToString().ToLowerInvariant()
    }

    if ($Value -is [int]) {
        return $Value.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }

    if ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string]) {
        $items = @(foreach ($item in $Value) { ConvertTo-PowerShellLiteral -Value $item })
        return '@(' + ($items -join ',') + ')'
    }

    # Escapes ' and the typographic quotes PowerShell also treats as quote characters.
    $escaped = [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent([string]$Value)
    return "'" + $escaped + "'"
}

function Test-InteractiveSession {
    [CmdletBinding()]
    [OutputType([bool])]
    param ()

    if (-not [Environment]::UserInteractive) {
        return $false
    }

    foreach ($argument in [Environment]::GetCommandLineArgs()) {
        if ($argument -match '^[-/]noni') {
            return $false
        }
    }

    return $true
}

function Read-InactivityThreshold {
    [CmdletBinding()]
    [OutputType([int])]
    param ()

    while ($true) {
        $inputValue = Read-Host -Prompt (
            'How many days since last use must a profile be before deletion? ' +
            'Enter 1-3650, or Q to cancel'
        )

        if ($inputValue -match '^\s*(q|quit|cancel)\s*$') {
            throw 'Profile cleanup canceled by end user before any profile deletion occurred.'
        }

        [int]$parsedDays = 0

        if ([int]::TryParse($inputValue, [ref]$parsedDays) -and
            $parsedDays -ge 1 -and
            $parsedDays -le 3650) {
            return $parsedDays
        }

        Write-Warning 'Enter a whole number from 1 through 3650, or Q to cancel.'
    }
}

function ConvertFrom-RegistryFileTime {
    [CmdletBinding()]
    [OutputType([datetime])]
    param (
        [Parameter()]
        [AllowNull()]
        [object]$High,

        [Parameter()]
        [AllowNull()]
        [object]$Low
    )

    if ($null -eq $High -or $null -eq $Low) {
        return $null
    }

    # REG_DWORD values arrive as signed Int32. A plain [uint32] cast throws for values
    # above 0x7FFFFFFF, so reinterpret the bits instead.
    $highPart = [uint64][BitConverter]::ToUInt32([BitConverter]::GetBytes([int32]$High), 0)
    $lowPart = [uint64][BitConverter]::ToUInt32([BitConverter]::GetBytes([int32]$Low), 0)
    $fileTime = ($highPart -shl 32) -bor $lowPart

    if ($fileTime -eq 0) {
        return $null
    }

    return [datetime]::FromFileTime([int64]$fileTime)
}

function Get-ProfileLastActivity {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [string]$Sid,

        [Parameter()]
        [AllowNull()]
        [object]$FallbackLastUseTime
    )

    $latest = $null

    try {
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey(
            "SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$Sid"
        )

        if ($null -ne $key) {
            try {
                foreach ($prefix in 'LocalProfileLoadTime', 'LocalProfileUnloadTime') {
                    $fileTimeParts = @{
                        High = $key.GetValue("${prefix}High")
                        Low = $key.GetValue("${prefix}Low")
                    }
                    $time = ConvertFrom-RegistryFileTime @fileTimeParts

                    if ($null -ne $time -and ($null -eq $latest -or $time -gt $latest)) {
                        $latest = $time
                    }
                }
            }
            finally {
                $key.Dispose()
            }
        }
    }
    catch {
        Write-Verbose "Could not read ProfileList timestamps for $Sid. $($_.Exception.Message)"
    }

    if ($null -ne $latest) {
        return [pscustomobject]@{ Time = $latest; Source = 'ProfileList registry' }
    }

    if ($null -ne $FallbackLastUseTime) {
        try {
            return [pscustomobject]@{
                Time = [datetime]$FallbackLastUseTime
                Source = 'Win32_UserProfile.LastUseTime (fallback)'
            }
        }
        catch {
            Write-Verbose "Unreadable LastUseTime for $Sid."
        }
    }

    return $null
}

function Test-ProfileExcluded {
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)]
        [string]$FolderName,

        [Parameter(Mandatory)]
        [string]$Sid,

        [Parameter(Mandatory)]
        [System.Collections.Generic.HashSet[string]]$ExcludedSet
    )

    if ($ExcludedSet.Contains($FolderName) -or $ExcludedSet.Contains($Sid)) {
        return $true
    }

    # Profile folders are often suffixed: 'jdoe.CONTOSO', 'jdoe.000'. Errs toward keeping.
    $folderBaseName = ($FolderName -split '\.', 2)[0]

    if ($ExcludedSet.Contains($folderBaseName)) {
        return $true
    }

    try {
        $accountName = (
            [System.Security.Principal.SecurityIdentifier]::new($Sid)
        ).Translate(
            [System.Security.Principal.NTAccount]
        ).Value

        if ($ExcludedSet.Contains($accountName) -or
            $ExcludedSet.Contains(($accountName -split '\\')[-1])) {
            return $true
        }
    }
    catch {
        # Deleted, orphaned, or unreachable-domain accounts cannot be translated.
        # Folder-name and SID exclusions above still apply.
        Write-Verbose "SID $Sid could not be translated to an account name. $($_.Exception.Message)"
    }

    return $false
}

function Remove-ExplicitMachineCertificate {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [string[]]$Thumbprint
    )

    $removed = 0
    $failed = 0
    $skipped = 0

    $seenThumbprints = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )

    foreach ($rawThumbprint in $Thumbprint) {
        $normalizedThumbprint = ($rawThumbprint -replace '\s', '').ToUpperInvariant()

        if ($normalizedThumbprint -notmatch '^[A-F0-9]{40}$') {
            Write-ScriptLog -Level 'WARN' -Message (
                "Skipping invalid certificate thumbprint '$rawThumbprint'. " +
                'Expected a 40-character SHA-1 thumbprint.'
            )
            $skipped++
            continue
        }

        if (-not $seenThumbprints.Add($normalizedThumbprint)) {
            Write-ScriptLog -Level 'INFO' -Message "Skipping duplicate certificate thumbprint: $normalizedThumbprint"
            $skipped++
            continue
        }

        try {
            $certificate = Get-Item -LiteralPath "Cert:\LocalMachine\My\$normalizedThumbprint" -ErrorAction Stop
        }
        catch {
            Write-ScriptLog -Level 'WARN' -Message (
                "Certificate not found: $normalizedThumbprint. $($_.Exception.Message)"
            )
            $skipped++
            continue
        }

        $subject = if ([string]::IsNullOrWhiteSpace($certificate.Subject)) {
            '<No Subject>'
        }
        else {
            $certificate.Subject
        }

        $targetDescription = '{0} (Thumbprint: {1})' -f $subject, $normalizedThumbprint

        if ($PSCmdlet.ShouldProcess($targetDescription, 'Remove certificate from Cert:\LocalMachine\My')) {
            try {
                # Intentionally does not use -DeleteKey; the private key is left in place.
                Remove-Item -LiteralPath $certificate.PSPath -Confirm:$false -ErrorAction Stop
                Write-ScriptLog -Level 'INFO' -Message "Removed machine certificate: $targetDescription"
                $removed++
            }
            catch {
                Write-ScriptLog -Level 'ERROR' -Message (
                    "Failed to remove machine certificate $normalizedThumbprint. $($_.Exception.Message)"
                )
                $failed++
            }
        }
    }

    return [pscustomobject]@{
        Removed = $removed
        Failed = $failed
        Skipped = $skipped
    }
}

#endregion

#region Elevation

if (-not (Test-IsAdministrator)) {
    if (-not (Test-InteractiveSession)) {
        throw 'This script must run as Administrator. Start it from an elevated session.'
    }

    Write-Warning 'Administrator rights are required. Requesting elevation...'

    $forwardedArguments = foreach ($entry in $PSBoundParameters.GetEnumerator()) {
        $value = $entry.Value

        if ($entry.Key -eq 'LogPath') {
            # The elevated window starts in System32, so pass an absolute path.
            $value = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($value)
        }

        if ($value -is [System.Management.Automation.SwitchParameter]) {
            '-{0}:{1}' -f $entry.Key, (ConvertTo-PowerShellLiteral -Value $value)
        }
        else {
            '-{0} {1}' -f $entry.Key, (ConvertTo-PowerShellLiteral -Value $value)
        }
    }

    $relaunchCommand = '& {0} {1}' -f (ConvertTo-PowerShellLiteral -Value $PSCommandPath), ($forwardedArguments -join ' ')
    $encodedCommand = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($relaunchCommand))

    # -NoExit keeps the elevated window open so results and errors stay readable.
    $hostArguments = @('-NoProfile', '-NoExit')

    # Mirror "Run with PowerShell": bypass only for this process, never under AllSigned.
    if ((Get-ExecutionPolicy) -ne 'AllSigned') {
        $hostArguments += @('-ExecutionPolicy', 'Bypass')
    }

    $hostArguments += @('-EncodedCommand', $encodedCommand)

    try {
        Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $hostArguments -Verb RunAs -ErrorAction Stop
    }
    catch {
        Write-Warning "Could not start an elevated PowerShell window. $($_.Exception.Message)"
        [void](Read-Host -Prompt 'Press Enter to close')
        exit 1
    }

    return
}

#endregion

#region Parameter validation and threshold prompt

$thresholdSupplied = $PSBoundParameters.ContainsKey('InactiveForDays')

if ($IncludeAllUnloadedProfiles -and $thresholdSupplied) {
    throw '-IncludeAllUnloadedProfiles and -InactiveForDays cannot be used together.'
}

if (-not $IncludeAllUnloadedProfiles -and -not $thresholdSupplied) {
    if (-not (Test-InteractiveSession)) {
        throw (
            'No -InactiveForDays value was supplied and this session is non-interactive, ' +
            'so the script cannot prompt for one. Re-run with -InactiveForDays <1-3650>.'
        )
    }

    $InactiveForDays = Read-InactivityThreshold
}

#endregion

#region Log initialization

try {
    # .NET file APIs resolve relative paths against the process directory, not the
    # PowerShell location, so resolve the path the PowerShell way first.
    $LogPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LogPath)
    $script:LogWriter = Open-ScriptLog -Path $LogPath
}
catch {
    throw "Failed to initialize execution log '$LogPath'. $($_.Exception.Message)"
}

#endregion

try {
    $isWhatIf = [bool]$WhatIfPreference

    $inactiveCutoff = if ($IncludeAllUnloadedProfiles) {
        $null
    }
    else {
        (Get-Date).AddDays(-$InactiveForDays)
    }

    $thresholdDescription = if ($IncludeAllUnloadedProfiles) {
        'All eligible unloaded profiles'
    }
    else {
        "$InactiveForDays day(s); last used on or before $($inactiveCutoff.ToString('yyyy-MM-dd HH:mm:ss'))"
    }

    $script:LogWriter.Write(@"
============================================================
=== User Profile and Certificate Cleanup Run ===
Date: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
Machine: $env:COMPUTERNAME
Run as: $env:USERDOMAIN\$env:USERNAME
Mode: $(if ($isWhatIf) { 'WhatIf (no changes will be made)' } else { 'Live' })
Log: $LogPath
Inactive threshold: $thresholdDescription
Include roaming profiles: $IncludeRoamingProfiles
Machine certificate cleanup requested: $CleanMachineCertificates
============================================================

"@)

    $excludedSet = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )

    foreach ($excludedProfile in $ExcludedProfiles) {
        if (-not [string]::IsNullOrWhiteSpace($excludedProfile)) {
            [void]$excludedSet.Add($excludedProfile.Trim())
        }
    }

    Write-ScriptLog -Level 'INFO' -Message "Configured exclusions: $(@($excludedSet) -join ', ')"

    if ($MachineCertificateThumbprint.Count -gt 0 -and -not $CleanMachineCertificates) {
        Write-ScriptLog -Level 'WARN' -Message (
            'Certificate thumbprints were supplied without -CleanMachineCertificates. ' +
            'No machine certificates will be removed.'
        )
    }

    try {
        $allProfiles = @(
            Get-CimInstance -ClassName Win32_UserProfile -Filter 'Special = FALSE' -ErrorAction Stop
        )
    }
    catch {
        $message = "Failed to query Win32_UserProfile. $($_.Exception.Message)"
        Write-ScriptLog -Level 'ERROR' -Message $message
        throw $message
    }

    $removedSids = [System.Collections.Generic.List[string]]::new()
    $matchedProfiles = 0
    $failedProfileRemovals = 0
    $skippedProfiles = 0

    foreach ($userProfile in $allProfiles) {
        $sid = [string]$userProfile.SID
        $localPath = [string]$userProfile.LocalPath

        if ([string]::IsNullOrWhiteSpace($localPath) -or [string]::IsNullOrWhiteSpace($sid)) {
            Write-ScriptLog -Level 'WARN' -Message 'Skipping profile with a missing LocalPath or SID.'
            $skippedProfiles++
            continue
        }

        $folderName = [System.IO.Path]::GetFileName($localPath.TrimEnd('\'))
        $label = "$folderName ($sid)"

        # Cheap checks first; the account-name lookup in Test-ProfileExcluded can hit a
        # domain controller, so it runs only for profiles that pass everything else.
        $skipReason = $null
        $status = [uint32]$userProfile.Status

        if ($sid -notmatch $EligibleSidPattern) {
            $skipReason = 'not a local, domain, or Entra ID user SID'
        }
        elseif ($sid -match $BuiltInAdministratorSidPattern) {
            $skipReason = 'built-in Administrator account (RID 500)'
        }
        elseif ($userProfile.Loaded) {
            $skipReason = 'profile is loaded'
        }
        elseif ($status -band $StatusTemporary) {
            $skipReason = 'temporary profile'
        }
        elseif ($status -band $StatusMandatory) {
            $skipReason = 'mandatory profile'
        }
        elseif (($status -band $StatusRoaming) -and -not $IncludeRoamingProfiles) {
            $skipReason = 'roaming profile'
        }

        if (-not $skipReason -and -not $IncludeAllUnloadedProfiles) {
            $activity = Get-ProfileLastActivity -Sid $sid -FallbackLastUseTime $userProfile.LastUseTime

            if ($null -eq $activity) {
                $skipReason = 'no readable last-use time'
            }
            elseif ($activity.Time -gt $inactiveCutoff) {
                $skipReason = (
                    'recently used; last use {0} from {1}' -f
                    $activity.Time.ToString('yyyy-MM-dd HH:mm:ss'), $activity.Source
                )
            }
        }

        if (-not $skipReason -and
            (Test-ProfileExcluded -FolderName $folderName -Sid $sid -ExcludedSet $excludedSet)) {
            $skipReason = 'explicitly excluded'
        }

        if ($skipReason) {
            Write-ScriptLog -Level 'INFO' -Message "Skipping ${label}: $skipReason."
            $skippedProfiles++
            continue
        }

        $matchedProfiles++
        $targetDescription = 'Profile: {0}; Path: {1}; SID: {2}' -f $folderName, $localPath, $sid
        Write-ScriptLog -Level 'INFO' -Message "Profile meets removal criteria: $targetDescription"

        if (-not $PSCmdlet.ShouldProcess($targetDescription, 'Remove inactive user profile')) {
            continue
        }

        try {
            # Re-query immediately before deletion to narrow the load-state race window.
            $currentProfile = @(
                Get-CimInstance -ClassName Win32_UserProfile -Filter "SID = '$sid'" -ErrorAction Stop
            )

            if ($currentProfile.Count -ne 1) {
                Write-ScriptLog -Level 'WARN' -Message (
                    "Skipping ${label}: current CIM instance could not be uniquely resolved."
                )
                $skippedProfiles++
                continue
            }

            if ($currentProfile[0].Special -or $currentProfile[0].Loaded) {
                Write-ScriptLog -Level 'WARN' -Message (
                    "Skipping ${label}: profile became special or loaded before deletion."
                )
                $skippedProfiles++
                continue
            }

            Remove-CimInstance -InputObject $currentProfile[0] -Confirm:$false -ErrorAction Stop

            $removedSids.Add($sid)
            Write-ScriptLog -Level 'INFO' -Message "Successfully removed profile: $label"
        }
        catch {
            Write-ScriptLog -Level 'ERROR' -Message (
                "Failed to remove profile $label. $($_.Exception.Message)"
            )
            $failedProfileRemovals++
        }
    }

    $certificateResult = [pscustomobject]@{
        Removed = 0
        Failed = 0
        Skipped = 0
    }

    if ($CleanMachineCertificates) {
        if ($MachineCertificateThumbprint.Count -eq 0) {
            Write-ScriptLog -Level 'WARN' -Message (
                'Machine certificate cleanup was requested, but no explicit thumbprints were supplied. ' +
                'No machine certificates will be removed.'
            )
        }
        else {
            $certificateResult = Remove-ExplicitMachineCertificate -Thumbprint $MachineCertificateThumbprint
        }
    }

    $summaryMessage = @(
        $(if ($isWhatIf) { 'WhatIf run completed; no changes were made.' } else { 'Cleanup completed.' })
        "Profiles matching criteria: $matchedProfiles."
        "Profiles removed: $($removedSids.Count)."
        "Profiles failed: $failedProfileRemovals."
        "Profiles skipped: $skippedProfiles."
        "Machine certificates removed: $($certificateResult.Removed)."
        "Machine certificates failed: $($certificateResult.Failed)."
        "Machine certificates skipped: $($certificateResult.Skipped)."
        "Log: $LogPath"
    ) -join ' '

    Write-ScriptLog -Level 'INFO' -Message $summaryMessage
    Write-Output $summaryMessage
}
finally {
    if ($null -ne $script:LogWriter) {
        $script:LogWriter.Dispose()
        $script:LogWriter = $null
    }
}
