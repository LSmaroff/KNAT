function Complete-KNATTaniumOperation {
    <#
    .SYNOPSIS
        Writes the final operation record and progress event of a Tanium operation.

    .DESCRIPTION
        -Status is the final operation status: Completed, CompletedWithErrors, Cancelled, Failed
        or Interrupted. Progress events have no Interrupted status, so an interrupted operation
        writes a Failed progress event with the -Message (the DRA pattern). Marks the context
        Finalized after operation.json is written.

        -BestEffort is for finally blocks (Ctrl+C, GUI Cancel, an unexpected error): every write
        is attempted and any failure is ignored, so the original stop or error still reaches the
        caller.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [object]$Context,

        [Parameter(Mandatory)]
        [ValidateSet('Completed', 'CompletedWithErrors', 'Cancelled', 'Failed', 'Interrupted')]
        [string]$Status,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Message,

        [switch]$BestEffort
    )

    $writeOperation = {
        $endTime = [datetime]::Now
        if ($endTime.ToUniversalTime() -lt $Context.StartTime.ToUniversalTime()) {
            $endTime = $Context.StartTime
        }
        $mode = if ($Context.StateChanging) { @{ StateChanging = $true } } else { @{ ReadOnly = $true } }
        $operation = New-KNATOperation @mode -FunctionName $Context.FunctionName -Category $Context.Category `
            -OperationId $Context.OperationId -StartTime $Context.StartTime -EndTime $endTime -TargetCount $Context.TargetCount `
            -CompletedCount $Context.CompletedCount -SucceededCount $Context.SucceededCount -FailedCount $Context.FailedCount `
            -SkippedCount $Context.SkippedCount -CancelledCount $Context.CancelledCount -TimedOutCount $Context.TimedOutCount `
            -Status $Status -ReportPath $Context.ReportPath
        $null = Save-KNATOperationRecord -Operation $operation -OperationRoot $Context.OperationRoot
        $Context.Status = $Status
        $Context.Finalized = $true
    }
    $writeProgress = {
        $progressStatus = if ($Status -eq 'Interrupted') { 'Failed' } else { $Status }
        $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $Context.OperationId `
                -FunctionName $Context.FunctionName -Status $progressStatus -TotalCount $Context.TargetCount `
                -CompletedCount $Context.CompletedCount -SucceededCount $Context.SucceededCount -FailedCount $Context.FailedCount `
                -SkippedCount $Context.SkippedCount -CancelledCount $Context.CancelledCount -TimedOutCount $Context.TimedOutCount `
                -Message $Message) -OperationRoot $Context.OperationRoot
    }

    if ($BestEffort) {
        try { & $writeOperation } catch { $null = $_ }
        try { & $writeProgress } catch { $null = $_ }
        return
    }

    & $writeOperation
    try {
        & $writeProgress
    }
    catch {
        Write-Warning ("The final progress record of the Tanium operation could not be written. {0}" -f $_.Exception.Message)
    }
}
