function Get-KNATDataRoot {
    <#
    .SYNOPSIS
        Returns the KNAT directory beneath the current identity's Documents folder.

    .DESCRIPTION
        Uses the Windows Documents known-folder value for the current process
        identity and appends the KNAT directory name. The directory is created
        only when EnsureExists is explicitly requested.

    .PARAMETER EnsureExists
        Creates the KNAT data directory when it does not already exist.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [switch]$EnsureExists
    )

    $documentsPath = [Environment]::GetFolderPath(
        [Environment+SpecialFolder]::MyDocuments
    )

    if ([string]::IsNullOrWhiteSpace($documentsPath)) {
        throw 'Windows did not return a Documents known-folder path for the current identity.'
    }

    $dataRoot = [IO.Path]::GetFullPath(
        (Join-Path -Path $documentsPath -ChildPath 'KNAT')
    )

    if ($EnsureExists -and -not (Test-Path -LiteralPath $dataRoot -PathType Container)) {
        $null = New-Item -Path $dataRoot -ItemType Directory -Force -ErrorAction Stop
    }

    return $dataRoot
}
