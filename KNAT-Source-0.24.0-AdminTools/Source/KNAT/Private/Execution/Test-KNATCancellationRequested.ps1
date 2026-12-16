function Test-KNATCancellationRequested {
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)][guid]$OperationId,
        [string]$OperationRoot
    )

    $path = Get-KNATCancellationRequestPath -OperationId $OperationId -OperationRoot $OperationRoot
    return (Test-Path -LiteralPath $path -PathType Leaf)
}
