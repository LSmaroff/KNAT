function Resolve-KNATLocalGuiExportPath {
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
        throw 'GUI exports must be written to a local file-system path.'
    }
    if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($Path)) {
        throw 'GUI export paths cannot contain wildcard characters.'
    }

    $candidate = $Path
    if (-not [IO.Path]::IsPathRooted($candidate)) {
        $location = Get-Location
        if ($null -eq $location.Provider -or $location.Provider.Name -ne 'FileSystem') {
            throw 'A relative GUI export path requires a FileSystem working location.'
        }
        $candidate = Join-Path -Path $location.ProviderPath -ChildPath $candidate
    }

    $expectedExtension = if ($Format -eq 'Csv') { '.csv' } else { '.json' }
    $extension = [IO.Path]::GetExtension($candidate)
    if ([string]::IsNullOrWhiteSpace($extension)) {
        $candidate += $expectedExtension
    }
    elseif ($extension -ine $expectedExtension) {
        throw "The GUI export path extension must be $expectedExtension for format $Format."
    }

    $fullPath = [IO.Path]::GetFullPath($candidate)
    $fullPathHasNetworkPrefix = (
        $fullPath.Length -ge 2 -and
        (($fullPath[0] -eq [char]92 -and $fullPath[1] -eq [char]92) -or
         ($fullPath[0] -eq [char]47 -and $fullPath[1] -eq [char]47))
    )
    if ($fullPathHasNetworkPrefix) {
        throw 'GUI exports must be written to a local file-system path.'
    }

    $driveRoot = [IO.Path]::GetPathRoot($fullPath)
    if ([string]::IsNullOrWhiteSpace($driveRoot)) {
        throw 'The GUI export path does not have a valid local drive root.'
    }
    try {
        $driveInfo = New-Object -TypeName IO.DriveInfo -ArgumentList $driveRoot -ErrorAction Stop
    }
    catch {
        throw "The GUI export drive could not be validated as local: $driveRoot"
    }
    if ($driveInfo.DriveType -eq [IO.DriveType]::Network) {
        throw 'GUI exports cannot be written to mapped network drives.'
    }
    return $fullPath
}
