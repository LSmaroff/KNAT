function Get-KNATCancellationRequestPath {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][guid]$OperationId,
        [string]$OperationRoot,
        [switch]$EnsureOperationDirectory
    )

    if ($OperationId -eq [guid]::Empty) {
        throw 'OperationId cannot be an empty GUID.'
    }

    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists:$EnsureOperationDirectory
    $operationDirectory = Join-Path -Path $root -ChildPath $OperationId.ToString('D')
    if ($EnsureOperationDirectory -and -not (Test-Path -LiteralPath $operationDirectory -PathType Container)) {
        $null = New-Item -Path $operationDirectory -ItemType Directory -Force -ErrorAction Stop
    }

    return [IO.Path]::GetFullPath(
        (Join-Path -Path $operationDirectory -ChildPath 'cancel.requested.json')
    )
}
