function Get-KNATGuiOperationDetail {
    <#
    .SYNOPSIS
        Returns one local operation-history detail record for the GUI.

    .DESCRIPTION
        Reads the selected operation through Get-KNATOperation and adds the
        availability of its local progress, progress-history, result, and
        cancellation-request files. Error information is the latest sample of
        failure rows found in at most FailedTargetScanLimit unsuccessful target
        results read through Get-KNATOperationResult. A failure row has an error
        record or a failure status (Failed, TimedOut, VerificationFailed, or any
        status naming a failure, timeout, error, or unknown outcome). Unsuccessful
        rows such as Cancelled, Skipped*, Declined, or WhatIf without an error are
        not failures. FailedTargetSummary repeats the sample as flat text for the
        Table view. A failure to read results is reported on the detail record
        instead of hiding it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Request,
        [ValidateRange(1, 100)][int]$MaximumFailedTargets = 10,
        [ValidateRange(1, 9999)][int]$FailedTargetScanLimit = 1000
    )

    if ($null -eq $Request.OperationId) {
        throw 'Select an operation in the list or enter an operation ID first.'
    }
    $operationId = [guid]$Request.OperationId
    $root = [string]$Request.OperationRoot

    $operation = Get-KNATOperation -OperationRoot $root -OperationId $operationId
    if ($null -eq $operation) {
        throw ("No operation record was found for {0} in {1}." -f $operationId.ToString('D'), $root)
    }

    $operationDirectory = Join-Path -Path $root -ChildPath $operationId.ToString('D')
    $progressAvailable = Test-Path -LiteralPath (Join-Path -Path $operationDirectory -ChildPath 'progress.json') -PathType Leaf
    $progressHistoryAvailable = Test-Path -LiteralPath (Join-Path -Path $operationDirectory -ChildPath 'progress.jsonl') -PathType Leaf
    $resultsAvailable = Test-Path -LiteralPath (Join-Path -Path $operationDirectory -ChildPath 'results.jsonl') -PathType Leaf
    $cancellationRequested = Test-Path -LiteralPath (Get-KNATCancellationRequestPath -OperationId $operationId -OperationRoot $root) -PathType Leaf

    $warnings = New-Object 'System.Collections.Generic.List[string]'
    $failedTargets = New-Object 'System.Collections.Generic.List[object]'
    $failedTargetTotal = 0
    $scanTruncated = $false
    $resultReadError = $null
    $reportedFailures = [int]$operation.FailedCount + [int]$operation.TimedOutCount
    if ($resultsAvailable) {
        try {
            # Unsuccessful rows also include Cancelled, Skipped*, Declined, and
            # similar outcomes that carry no error and can be written after real
            # failures. Scan a bounded window of unsuccessful rows (one extra row
            # shows whether older rows exist), keep only failure rows, then show
            # the latest sample of those.
            # A skipped incomplete final line is reported as a warning; show it in the GUI
            # notice instead of the host.
            $readerWarnings = $null
            $unsuccessful = @(Get-KNATOperationResult -OperationRoot $root -OperationId $operationId -Succeeded $false -Tail ($FailedTargetScanLimit + 1) `
                -WarningVariable readerWarnings -WarningAction SilentlyContinue |
                Where-Object { $null -ne $_ })
            foreach ($readerWarning in @($readerWarnings)) {
                if ($null -ne $readerWarning) { $warnings.Add([string]$readerWarning.Message) }
            }
            if ($unsuccessful.Count -gt $FailedTargetScanLimit) {
                $scanTruncated = $true
                $unsuccessful = @($unsuccessful | Select-Object -Last $FailedTargetScanLimit)
            }
            $errorRows = New-Object 'System.Collections.Generic.List[object]'
            foreach ($result in $unsuccessful) {
                $targetError = ConvertTo-KNATGuiTargetError -TargetResult $result
                $status = [string]$result.Status
                $isFailureStatus = $status -match '(?i)fail|timedout|timeout|error|unknown'
                if (-not $targetError.HasError -and -not $isFailureStatus) { continue }
                $errorRows.Add([pscustomobject]@{
                    Target        = [string]$result.Target
                    Status        = $status
                    Timestamp     = $result.Timestamp
                    ErrorCategory = $targetError.ErrorCategory
                    ErrorCode     = $targetError.ErrorCode
                    ErrorSummary  = $targetError.ErrorSummary
                })
            }
            $failedTargetTotal = $errorRows.Count
            $first = [Math]::Max(0, $errorRows.Count - $MaximumFailedTargets)
            for ($index = $first; $index -lt $errorRows.Count; $index++) {
                $failedTargets.Add($errorRows[$index])
            }
            if ($scanTruncated) {
                $warnings.Add(("Only the latest {0} unsuccessful target results were scanned for errors. Use Target Results for older rows." -f $FailedTargetScanLimit))
            }
        }
        catch {
            $resultReadError = $_.Exception.Message
            $warnings.Add("Target results could not be read for error information. $resultReadError")
        }
    }
    if ($null -eq $resultReadError) {
        $knownFailures = [Math]::Max($failedTargetTotal, $reportedFailures)
        if ($failedTargets.Count -gt 0 -and $knownFailures -gt $failedTargets.Count) {
            $warnings.Add(("Showing the latest {0} failed or timed-out target(s) of {1}. Use Target Results for more rows." -f $failedTargets.Count, $knownFailures))
        }
        elseif ($failedTargets.Count -eq 0 -and $reportedFailures -gt 0) {
            $location = if (-not $resultsAvailable) {
                'results.jsonl was not found'
            }
            elseif ($scanTruncated) {
                ('none of the latest {0} unsuccessful target results has an error' -f $FailedTargetScanLimit)
            }
            else {
                'results.jsonl has no matching error rows'
            }
            $warnings.Add(("The operation record reports {0} failed or timed-out target(s), but {1}. Use Target Results to review stored rows." -f $reportedFailures, $location))
        }
    }
    $failedTargetSummary = @($failedTargets | ForEach-Object {
        $parts = @($_.ErrorCategory, $_.ErrorCode) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        $label = if (@($parts).Count -gt 0) { '{0} {1} ({2})' -f $_.Target, $_.Status, (@($parts) -join '/') } else { '{0} {1}' -f $_.Target, $_.Status }
        if ([string]::IsNullOrWhiteSpace($_.ErrorSummary)) { $label } else { '{0}: {1}' -f $label, $_.ErrorSummary }
    }) -join '; '

    $row = ConvertTo-KNATGuiOperationRow -Operation $operation
    $detail = [pscustomobject]@{
        OperationId              = $row.OperationId
        ParentOperationId        = if ($null -ne $operation.ParentOperationId) { ([guid]$operation.ParentOperationId).ToString('D') } else { $null }
        Function                 = $row.Function
        Category                 = $row.Category
        Status                   = $row.Status
        ReadOnly                 = [bool]$operation.ReadOnly
        StateChanging            = [bool]$operation.StateChanging
        StartTime                = $operation.StartTime
        EndTime                  = $operation.EndTime
        Duration                 = $row.Duration
        TargetCount              = $row.TargetCount
        CompletedCount           = $row.CompletedCount
        SucceededCount           = $row.SucceededCount
        FailedCount              = $row.FailedCount
        SkippedCount             = $row.SkippedCount
        CancelledCount           = $row.CancelledCount
        TimedOutCount            = $row.TimedOutCount
        RestartRequiredCount     = [int]$operation.RestartRequiredCount
        Operator                 = $row.Operator
        AdministrativeIdentity   = [string]$operation.AdministrativeIdentity
        SourceComputer           = $row.SourceComputer
        SourceSessionId          = $operation.SourceSessionId
        PowerShell               = $row.PowerShell
        ReportPath               = $operation.ReportPath
        CheckpointPath           = $operation.CheckpointPath
        OperationFolder          = $operationDirectory
        ProgressAvailable        = [bool]$progressAvailable
        ProgressHistoryAvailable = [bool]$progressHistoryAvailable
        ResultsAvailable         = [bool]$resultsAvailable
        CancellationRequested    = [bool]$cancellationRequested
        FailedTargetTotal        = $failedTargetTotal
        FailedTargetSampleCount  = $failedTargets.Count
        FailedTargetSummary      = $failedTargetSummary
        FailedTargets            = @($failedTargets.ToArray())
        ResultReadError          = $resultReadError
        Warnings                 = @($warnings.ToArray())
    }
    $detail.PSObject.TypeNames.Insert(0, 'KNAT.GuiOperationDetail')
    return $detail
}
