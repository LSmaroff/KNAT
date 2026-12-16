function Resolve-KNATLocalHealthReportPath {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [Parameter(Mandatory)][ValidateSet('Csv','Json')][string]$Format
    )

    $hasNetworkPrefix = (
        $Path.Length -ge 2 -and
        (($Path[0] -eq [char]92 -and $Path[1] -eq [char]92) -or
         ($Path[0] -eq [char]47 -and $Path[1] -eq [char]47))
    )
    if ($hasNetworkPrefix -or
        $Path -match '^[A-Za-z][A-Za-z0-9+.-]*://' -or
        $Path -match '^[^\\/:]+::' -or
        ($Path -match '^[^\\/:]+:' -and $Path -notmatch '^[A-Za-z]:[\\/]')) {
        throw 'Health reports must be written to a local file-system path.'
    }
    if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($Path)) {
        throw 'Health report paths cannot contain wildcard characters.'
    }

    $candidate = $Path
    if (-not [IO.Path]::IsPathRooted($candidate)) {
        $location = Get-Location
        if ($null -eq $location.Provider -or $location.Provider.Name -ne 'FileSystem') {
            throw 'A relative health report path requires a FileSystem working location.'
        }
        $candidate = Join-Path -Path $location.ProviderPath -ChildPath $candidate
    }
    $extension = [IO.Path]::GetExtension($candidate)
    $expectedExtension = if ($Format -eq 'Csv') { '.csv' } else { '.json' }
    if ([string]::IsNullOrWhiteSpace($extension)) { $candidate += $expectedExtension }
    elseif ($extension -ine $expectedExtension) { throw "The report path extension must be $expectedExtension for format $Format." }

    # Resolve PowerShell drive names (for example a session-only New-PSDrive rooted at a share)
    # to the real file-system path, so the checks below validate the location that is written.
    $providerInfo = $null
    $psDriveInfo = $null
    try {
        $candidate = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($candidate, [ref]$providerInfo, [ref]$psDriveInfo)
    }
    catch {
        throw "The health report drive could not be validated as local: $([IO.Path]::GetPathRoot($candidate))"
    }
    if ($null -eq $providerInfo -or $providerInfo.Name -ne 'FileSystem') {
        throw 'Health reports must be written to a local file-system path.'
    }

    $fullPath = [IO.Path]::GetFullPath($candidate)
    $fullPathHasNetworkPrefix = (
        $fullPath.Length -ge 2 -and
        (($fullPath[0] -eq [char]92 -and $fullPath[1] -eq [char]92) -or
         ($fullPath[0] -eq [char]47 -and $fullPath[1] -eq [char]47))
    )
    if ($fullPathHasNetworkPrefix) {
        throw 'Health reports must be written to a local file-system path.'
    }
    $driveRoot = [IO.Path]::GetPathRoot($fullPath)
    if ([string]::IsNullOrWhiteSpace($driveRoot)) {
        throw 'The health report path does not have a valid local drive root.'
    }
    try {
        $driveInfo = New-Object -TypeName IO.DriveInfo -ArgumentList $driveRoot -ErrorAction Stop
    }
    catch {
        throw "The health report drive could not be validated as local: $driveRoot"
    }
    if ($driveInfo.DriveType -eq [IO.DriveType]::Network) {
        throw 'Health reports cannot be written to mapped network drives.'
    }
    if ($driveInfo.DriveType -eq [IO.DriveType]::NoRootDirectory -or $driveInfo.DriveType -eq [IO.DriveType]::Unknown) {
        throw "The health report drive could not be validated as local: $driveRoot"
    }
    return $fullPath
}
