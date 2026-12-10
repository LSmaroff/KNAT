function ConvertFrom-KNATProgressRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][object]$Record)

    $operationId = [guid]::Empty
    if (-not [guid]::TryParse([string]$Record.OperationId, [ref]$operationId) -or
        $operationId -eq [guid]::Empty) {
        throw 'Stored progress record contains an invalid OperationId.'
    }

    return New-KNATProgressEvent `
        -OperationId $operationId `
        -FunctionName ([string]$Record.Function) `
        -Status ([string]$Record.Status) `
        -TotalCount ([int]$Record.TotalCount) `
        -CompletedCount ([int]$Record.CompletedCount) `
        -SucceededCount ([int]$Record.SucceededCount) `
        -FailedCount ([int]$Record.FailedCount) `
        -SkippedCount ([int]$Record.SkippedCount) `
        -CancelledCount ([int]$Record.CancelledCount) `
        -TimedOutCount ([int]$Record.TimedOutCount) `
        -CurrentBatch ([int]$Record.CurrentBatch) `
        -BatchCount ([int]$Record.BatchCount) `
        -CurrentTarget $Record.CurrentTarget `
        -Message $Record.Message `
        -Timestamp ([datetimeoffset]$Record.Timestamp)
}
