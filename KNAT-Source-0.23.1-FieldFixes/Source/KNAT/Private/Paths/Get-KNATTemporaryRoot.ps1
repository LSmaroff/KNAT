function Get-KNATTemporaryRoot {
    <#
    .SYNOPSIS
        Returns the KNAT temporary root or an operation-specific temporary path.

    .DESCRIPTION
        Builds a path beneath the current Windows temporary directory. When an
        operation identifier is supplied, the returned path is scoped to that
        operation. No directory is created unless EnsureExists is requested.

    .PARAMETER OperationId
        Optional operation identifier used as a dedicated child directory.

    .PARAMETER EnsureExists
        Creates the returned temporary directory when it does not already exist.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [guid]$OperationId,

        [switch]$EnsureExists
    )

    $windowsTemporaryPath = [IO.Path]::GetTempPath()
    if ([string]::IsNullOrWhiteSpace($windowsTemporaryPath)) {
        throw 'Windows did not return a temporary directory path.'
    }

    $temporaryRoot = [IO.Path]::GetFullPath(
        (Join-Path -Path $windowsTemporaryPath -ChildPath 'KNAT')
    )

    $resultPath = $temporaryRoot
    if ($PSBoundParameters.ContainsKey('OperationId')) {
        if ($OperationId -eq [guid]::Empty) {
            throw 'OperationId cannot be an empty GUID.'
        }

        $resultPath = [IO.Path]::GetFullPath(
            (Join-Path -Path $temporaryRoot -ChildPath $OperationId.ToString('D'))
        )
    }

    if ($EnsureExists -and -not (Test-Path -LiteralPath $resultPath -PathType Container)) {
        $null = New-Item -Path $resultPath -ItemType Directory -Force -ErrorAction Stop
    }

    return $resultPath
}
