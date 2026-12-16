function New-KNATProgressEvent {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][guid]$OperationId,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$FunctionName,
        [ValidateSet('Initialized', 'Running', 'CancellationRequested', 'Cancelling', 'Cancelled', 'Completed', 'CompletedWithErrors', 'Failed')]
        [string]$Status = 'Running',
        [ValidateRange(0, [int]::MaxValue)][int]$TotalCount = 0,
        [ValidateRange(0, [int]::MaxValue)][int]$CompletedCount = 0,
        [ValidateRange(0, [int]::MaxValue)][int]$SucceededCount = 0,
        [ValidateRange(0, [int]::MaxValue)][int]$FailedCount = 0,
        [ValidateRange(0, [int]::MaxValue)][int]$SkippedCount = 0,
        [ValidateRange(0, [int]::MaxValue)][int]$CancelledCount = 0,
        [ValidateRange(0, [int]::MaxValue)][int]$TimedOutCount = 0,
        [ValidateRange(0, [int]::MaxValue)][int]$CurrentBatch = 0,
        [ValidateRange(0, [int]::MaxValue)][int]$BatchCount = 0,
        [AllowNull()][string]$CurrentTarget,
        [AllowNull()][string]$Message,
        [datetimeoffset]$Timestamp = [datetimeoffset]::Now
    )

    if ($OperationId -eq [guid]::Empty) {
        throw 'OperationId cannot be an empty GUID.'
    }
    if ($CompletedCount -gt $TotalCount) {
        throw 'CompletedCount cannot exceed TotalCount.'
    }
    $outcomeCount = $SucceededCount + $FailedCount + $SkippedCount + $CancelledCount + $TimedOutCount
    if ($outcomeCount -gt $CompletedCount) {
        throw 'The sum of progress outcome counts cannot exceed CompletedCount.'
    }
    if ($CurrentBatch -gt $BatchCount -and $BatchCount -gt 0) {
        throw 'CurrentBatch cannot exceed BatchCount.'
    }

    $percentComplete = if ($TotalCount -eq 0) {
        100
    }
    else {
        [int][math]::Floor(($CompletedCount / [double]$TotalCount) * 100)
    }

    $result = [pscustomobject][ordered]@{
        SchemaVersion  = '1.0'
        OperationId    = $OperationId
        Timestamp      = $Timestamp
        Function       = $FunctionName
        Status         = $Status
        TotalCount     = $TotalCount
        CompletedCount = $CompletedCount
        SucceededCount = $SucceededCount
        FailedCount    = $FailedCount
        SkippedCount   = $SkippedCount
        CancelledCount = $CancelledCount
        TimedOutCount  = $TimedOutCount
        PercentComplete = $percentComplete
        CurrentBatch   = $CurrentBatch
        BatchCount     = $BatchCount
        CurrentTarget  = $CurrentTarget
        Message        = $Message
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ProgressEvent')
    return $result
}
