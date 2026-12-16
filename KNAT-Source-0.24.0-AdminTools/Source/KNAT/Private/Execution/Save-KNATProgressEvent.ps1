function Save-KNATProgressEvent {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$ProgressEvent,
        [string]$OperationRoot
    )

    if ($ProgressEvent.PSObject.TypeNames -notcontains 'KNAT.ProgressEvent') {
        throw 'ProgressEvent must be a KNAT.ProgressEvent object.'
    }

    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists
    $operationDirectory = Join-Path -Path $root -ChildPath $ProgressEvent.OperationId.ToString('D')
    if (-not (Test-Path -LiteralPath $operationDirectory -PathType Container)) {
        $null = New-Item -Path $operationDirectory -ItemType Directory -Force -ErrorAction Stop
    }

    $record = [pscustomobject][ordered]@{
        SchemaVersion   = $ProgressEvent.SchemaVersion
        OperationId     = $ProgressEvent.OperationId.ToString('D')
        Timestamp       = ([datetimeoffset]$ProgressEvent.Timestamp).ToString('o')
        Function        = $ProgressEvent.Function
        Status          = $ProgressEvent.Status
        TotalCount      = $ProgressEvent.TotalCount
        CompletedCount  = $ProgressEvent.CompletedCount
        SucceededCount  = $ProgressEvent.SucceededCount
        FailedCount     = $ProgressEvent.FailedCount
        SkippedCount    = $ProgressEvent.SkippedCount
        CancelledCount  = $ProgressEvent.CancelledCount
        TimedOutCount   = $ProgressEvent.TimedOutCount
        PercentComplete = $ProgressEvent.PercentComplete
        CurrentBatch    = $ProgressEvent.CurrentBatch
        BatchCount      = $ProgressEvent.BatchCount
        CurrentTarget   = $ProgressEvent.CurrentTarget
        Message         = $ProgressEvent.Message
    }

    $currentPath = Join-Path -Path $operationDirectory -ChildPath 'progress.json'
    $historyPath = Join-Path -Path $operationDirectory -ChildPath 'progress.jsonl'
    Write-KNATJsonFile -Path $currentPath -InputObject $record
    $json = ConvertTo-Json -InputObject $record -Depth 8 -Compress
    Write-KNATJsonLine -Path $historyPath -Json $json

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        OperationId   = $ProgressEvent.OperationId
        CurrentPath   = $currentPath
        HistoryPath   = $historyPath
        WrittenAt     = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ProgressWriteResult')
    return $result
}
