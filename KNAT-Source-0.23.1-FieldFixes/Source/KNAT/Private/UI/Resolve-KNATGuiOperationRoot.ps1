function Resolve-KNATGuiOperationRoot {
    <#
    .SYNOPSIS
        Resolves the operation-history root used by the GUI Operations workspace.

    .DESCRIPTION
        A blank value returns the default KNAT operation root without creating it.
        An operator-supplied value must be an absolute path on a local drive that
        already exists as a directory. Network, URI, provider-qualified, wildcard,
        drive-relative, and mapped-network paths are rejected. No directory is
        created and no file is read.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][AllowEmptyString()][string]$OperationRoot
    )

    if ([string]::IsNullOrWhiteSpace($OperationRoot)) {
        return Get-KNATOperationRoot
    }

    $candidate = $OperationRoot.Trim()
    if ($candidate.Length -gt 240) {
        throw 'The operation-history folder path must be 240 characters or fewer.'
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
        throw 'The operation-history folder must be a local file-system path.'
    }
    if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($candidate)) {
        throw 'The operation-history folder path cannot contain wildcard characters.'
    }
    if ($candidate -notmatch '^[A-Za-z]:[\\/]') {
        throw 'The operation-history folder must be an absolute path that starts with a drive letter, such as C:\.'
    }

    try {
        $fullPath = [IO.Path]::GetFullPath($candidate)
    }
    catch {
        throw "The operation-history folder path is not valid: $($_.Exception.Message)"
    }
    $fullPathHasNetworkPrefix = (
        $fullPath.Length -ge 2 -and
        (($fullPath[0] -eq [char]92 -and $fullPath[1] -eq [char]92) -or
         ($fullPath[0] -eq [char]47 -and $fullPath[1] -eq [char]47))
    )
    if ($fullPathHasNetworkPrefix) {
        throw 'The operation-history folder must be a local file-system path.'
    }

    $driveRoot = [IO.Path]::GetPathRoot($fullPath)
    if ([string]::IsNullOrWhiteSpace($driveRoot)) {
        throw 'The operation-history folder does not have a valid local drive root.'
    }
    try {
        $driveType = Get-KNATGuiDriveType -DriveRoot $driveRoot
    }
    catch {
        throw "The operation-history drive could not be validated as local: $driveRoot"
    }
    if ($driveType -eq [IO.DriveType]::Network) {
        throw 'The operation-history folder cannot be on a mapped network drive.'
    }
    if (-not (Test-Path -LiteralPath $fullPath -PathType Container)) {
        throw "The operation-history folder does not exist: $fullPath"
    }

    if ($fullPath.Length -gt $driveRoot.Length) {
        $fullPath = $fullPath.TrimEnd([char]92, [char]47)
    }
    return $fullPath
}
