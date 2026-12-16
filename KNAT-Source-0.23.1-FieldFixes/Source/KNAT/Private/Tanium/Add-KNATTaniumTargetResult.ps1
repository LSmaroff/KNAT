function Add-KNATTaniumTargetResult {
    <#
    .SYNOPSIS
        Writes one target result of a Tanium operation and updates the operation counts.

    .DESCRIPTION
        Builds the KNAT.TargetResult (Provider Tanium, Transport TaniumGateway, never Changed),
        appends it to results.jsonl, counts the -Outcome (Succeeded, Failed, Skipped, Cancelled or
        TimedOut) in the context, and writes a progress event. -ErrorRecord accepts a
        KNAT.ErrorRecord or the ErrorRecord thrown by New-KNATTaniumFailure (its TargetObject is
        the KNAT.ErrorRecord). Returns the target result.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Context,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Target,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Status,

        [Parameter(Mandatory)]
        [ValidateSet('Succeeded', 'Failed', 'Skipped', 'Cancelled', 'TimedOut')]
        [string]$Outcome,

        [AllowNull()]
        [object]$Data,

        [AllowNull()]
        [object]$ErrorRecord,

        [ValidateRange(0, [long]::MaxValue)]
        [long]$DurationMs = 0,

        [switch]$CancellationRequested
    )

    $knatError = $null
    if ($null -ne $ErrorRecord) {
        if ($ErrorRecord -is [System.Management.Automation.ErrorRecord]) {
            $knatError = $ErrorRecord.TargetObject
            if ($null -eq $knatError -or $knatError.PSObject.TypeNames -notcontains 'KNAT.ErrorRecord') {
                $knatError = New-KNATErrorRecord -InputErrorRecord $ErrorRecord -Category OperationFailed -Target $Target `
                    -Provider 'Tanium' -Transport 'TaniumGateway'
            }
        }
        else {
            $knatError = $ErrorRecord
        }
    }

    $mode = if ($Context.StateChanging) { @{ StateChanging = $true } } else { @{ ReadOnly = $true } }
    $targetResult = New-KNATTargetResult @mode -OperationId $Context.OperationId -FunctionName $Context.FunctionName `
        -Target $Target -OriginalTarget $Target -TargetType Unknown -Succeeded ($Outcome -eq 'Succeeded') -Changed $false `
        -Status $Status -DurationMs $DurationMs -Transport 'TaniumGateway' -Provider 'Tanium' -Data $Data -Error $knatError
    $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $Context.OperationRoot
    $Context.ReportPath = $write.ResultsPath

    switch ($Outcome) {
        'Succeeded' { $Context.SucceededCount++ }
        'Failed' { $Context.FailedCount++ }
        'Skipped' { $Context.SkippedCount++ }
        'Cancelled' { $Context.CancelledCount++ }
        'TimedOut' { $Context.TimedOutCount++ }
    }
    $Context.CompletedCount++

    $progressStatus = if ($CancellationRequested) { 'CancellationRequested' } else { 'Running' }
    $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $Context.OperationId `
            -FunctionName $Context.FunctionName -Status $progressStatus -TotalCount $Context.TargetCount `
            -CompletedCount $Context.CompletedCount -SucceededCount $Context.SucceededCount -FailedCount $Context.FailedCount `
            -SkippedCount $Context.SkippedCount -CancelledCount $Context.CancelledCount -TimedOutCount $Context.TimedOutCount `
            -CurrentTarget $Target -Message $Status) -OperationRoot $Context.OperationRoot
    return $targetResult
}
