function Invoke-KNATDRAGroupMove {
    <#
    .SYNOPSIS
        Executes an online-validated DRA group-move plan with confirmation and audit records.
    .DESCRIPTION
        Requires DRA.enabled and DRA.allowGroupMove to be the Boolean value true. Moves are
        sequential, never retried, and verified with bounded read-only DRA polling. KNAT never
        uses the vendor IgnoreCertificateErrors option and does not attempt automatic rollback.

        Stop-KNATOperation stops the batch between rows. The row being submitted or verified
        finishes and keeps its recorded outcome; every later row is recorded as Cancelled and is
        not submitted. After a SubmissionFailedOrUnknown row, KNAT submits no further rows and
        records each remaining row as NotSubmitted. If the batch is interrupted (Ctrl+C) or ends
        on an error, the row in progress is recorded for review and the operation is closed as
        Interrupted.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ValueFromPipeline)][ValidateNotNull()][object]$Plan,
        [string]$DRARestServer,
        [ValidateRange(0, 65535)][int]$DRARestPort = 0,
        [string]$DRAHostServer,
        [ValidateRange(0, 65535)][int]$DRAHostPort = 0,
        [ValidateRange(1, 300)][int]$TimeoutSeconds = 100,
        [ValidateRange(1, 300)][int]$VerificationTimeoutSeconds = 30,
        [ValidateRange(1, 30)][int]$VerificationPollSeconds = 2,
        [string]$OperationRoot,
        [AllowNull()][object]$Configuration
    )

    process {
        if ($Plan.PSObject.TypeNames -notcontains 'KNAT.DRA.GroupMovePlan') { throw 'Plan must be created by Test-KNATDRAGroupMovePlan.' }
        # Gates accept only the Boolean value true: a string such as 'false' must never open them.
        $planReady = $Plan.ReadyForExecution
        if ([string]$Plan.ValidationMode -ne 'Online' -or -not ($planReady -is [bool] -and $planReady)) { throw 'Plan must pass online validation before execution.' }
        if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
        $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration } else { $Configuration }
        $draEnabled = $effective.DRA.enabled
        $groupMoveAllowed = $effective.DRA.allowGroupMove
        if (-not ($draEnabled -is [bool] -and $draEnabled)) { throw 'DRA integration is disabled in effective configuration.' }
        if (-not ($groupMoveAllowed -is [bool] -and $groupMoveAllowed)) { throw 'DRA group moves are disabled by DRA.allowGroupMove.' }
        if ([string]::IsNullOrWhiteSpace($DRARestServer)) { $DRARestServer = [string]$effective.DRA.restServer }
        if ($DRARestPort -eq 0) { $DRARestPort = [int]$effective.DRA.restPort }
        if ([string]::IsNullOrWhiteSpace($DRAHostServer)) { $DRAHostServer = [string]$effective.DRA.hostServer }
        if ($DRAHostPort -eq 0) { $DRAHostPort = [int]$effective.DRA.hostPort }
        if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) { $TimeoutSeconds = [int]$effective.DRA.timeoutSeconds }

        # Re-run the read-only online preflight immediately before execution so a stale
        # or modified in-memory plan is not trusted as the sole authorization boundary.
        $preflightParameters = @{
            Plan=$Plan; Online=$true; DRARestServer=$DRARestServer; DRARestPort=$DRARestPort
            DRAHostServer=$DRAHostServer; DRAHostPort=$DRAHostPort
            TimeoutSeconds=$TimeoutSeconds; Configuration=$Configuration
        }
        $Plan = Test-KNATDRAGroupMovePlan @preflightParameters
        if (-not $Plan.ReadyForExecution) {
            $details = @($Plan.ValidationErrors) -join ' '
            if ([string]::IsNullOrWhiteSpace($details)) {
                # Row errors are not plan-level errors: name the first few so the message says why.
                $rowErrors = New-Object System.Collections.Generic.List[string]
                foreach ($planItem in @($Plan.Items)) {
                    foreach ($message in @($planItem.ValidationErrors)) { $rowErrors.Add("Row $($planItem.RowNumber): $message") }
                }
                $details = @($rowErrors | Select-Object -First 3) -join ' '
                if ($rowErrors.Count -gt 3) { $details = "$details ($($rowErrors.Count - 3) more row error(s).)" }
            }
            throw "DRA group-move preflight failed. $details"
        }
        $provider = Get-KNATDRAProvider -Import
        if (-not $provider.Ready) { throw "DRA provider is not ready. $($provider.Reason)" }
        $null = Get-KNATDRACommand -Name 'Move-DRAGroup' -RequiredParameter @('Identifier','TargetContainer','Domain','Timeout')

        $items = @($Plan.Items | Where-Object EligibleForExecution)
        if ($items.Count -eq 0) { throw 'The validated plan contains no eligible group moves.' }
        $operationId = [guid]::NewGuid()
        $results = New-Object System.Collections.Generic.List[object]
        # Only the Boolean value true replaces the per-row prompts with one batch prompt.
        $confirmOnceSetting = $effective.Safety.confirmOncePerBatch
        $confirmOnce = ($confirmOnceSetting -is [bool] -and $confirmOnceSetting)
        $batchApprovalRequired = ($confirmOnce -or [bool]$WhatIfPreference)
        $batchApproved = $true
        if ($batchApprovalRequired) {
            $batchApproved = $PSCmdlet.ShouldProcess(
                "$($items.Count) group move(s) from plan $($Plan.PlanId)",
                'Submit sequential Move-DRAGroup operations and verify each result'
            )
        }
        if ($batchApprovalRequired -and -not $batchApproved) {
            foreach ($item in $items) {
                $status = if ([bool]$WhatIfPreference) { 'WhatIf' } else { 'Declined' }
                $result = New-KNATTargetResult -OperationId $operationId -FunctionName 'Invoke-KNATDRAGroupMove' `
                    -Target ([string]$item.DistinguishedName) -OriginalTarget ([string]$item.DistinguishedName) `
                    -TargetType Unknown -RowNumber $item.RowNumber -StateChanging -Succeeded $false -Changed $false `
                    -Status $status -Provider 'DRA' -Data ([pscustomobject]@{
                        TargetContainer=$item.TargetContainer; ExpectedDistinguishedName=$item.ExpectedDistinguishedName
                        Ticket=$item.Ticket; Reason=$item.Reason; Submitted=$false; Verified=$false
                    })
                $results.Add($result)
            }
            return $results.ToArray()
        }

        $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists
        $startTime = [datetime]::Now
        $succeeded = 0; $failed = 0; $skipped = 0; $cancelled = 0; $completed = 0; $lastResultsPath = $null
        # Set once for the rest of the batch: 'Cancelled' after a Stop-KNATOperation request,
        # 'NotSubmitted' after a SubmissionFailedOrUnknown row. Later rows are recorded, never submitted.
        $haltStatus = $null
        # The row whose submission or verification is in progress, and its result until it is saved.
        $inFlightItem = $null; $inFlightStopwatch = $null; $submission = $null
        $targetResult = $null; $rowOutcome = $null
        $finalized = $false
        try {
            $initialOperation = New-KNATOperation -FunctionName 'Invoke-KNATDRAGroupMove' -Category 'DRA' -StateChanging `
                -OperationId $operationId -StartTime $startTime -TargetCount $items.Count -Status Running
            $null = Save-KNATOperationRecord -Operation $initialOperation -OperationRoot $root
            $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                -FunctionName 'Invoke-KNATDRAGroupMove' -Status Running -TotalCount $items.Count `
                -Message 'DRA group-move operation started.') -OperationRoot $root

            foreach ($item in $items) {
                $targetResult = $null; $rowOutcome = $null
                # A stop request is read only here, between rows. It never interrupts a submission
                # or its verification, so every submitted move keeps its recorded outcome.
                if ($null -eq $haltStatus -and (Test-KNATCancellationRequested -OperationId $operationId -OperationRoot $root)) {
                    $haltStatus = 'Cancelled'
                }
                $approved = $false
                if ($null -eq $haltStatus) {
                    $approved = if ($confirmOnce) { $true } else {
                        $PSCmdlet.ShouldProcess(
                            "$($item.DistinguishedName) -> $($item.TargetContainer)",
                            'Submit Move-DRAGroup and verify the expected distinguished name'
                        )
                    }
                    # A per-row prompt can stay open for a long time: honour a stop requested meanwhile.
                    if ($approved -and -not $confirmOnce -and (Test-KNATCancellationRequested -OperationId $operationId -OperationRoot $root)) {
                        $haltStatus = 'Cancelled'
                    }
                }
                if ($null -ne $haltStatus) {
                    $notSubmittedReason = if ($haltStatus -eq 'Cancelled') {
                        'Stop-KNATOperation requested a stop before this row was submitted.'
                    }
                    else {
                        'Not submitted because an earlier row ended SubmissionFailedOrUnknown. Review that row in DRA and Active Directory first.'
                    }
                    $targetResult = New-KNATTargetResult -OperationId $operationId -FunctionName 'Invoke-KNATDRAGroupMove' `
                        -Target ([string]$item.DistinguishedName) -OriginalTarget ([string]$item.DistinguishedName) `
                        -TargetType Unknown -RowNumber $item.RowNumber -StateChanging -Succeeded $false -Changed $false `
                        -Status $haltStatus -Provider 'DRA' -Data ([pscustomobject]@{
                            TargetContainer=$item.TargetContainer; ExpectedDistinguishedName=$item.ExpectedDistinguishedName
                            Ticket=$item.Ticket; Reason=$item.Reason; Submitted=$false; Verified=$false
                            NotSubmittedReason=$notSubmittedReason
                        })
                    $rowOutcome = $haltStatus
                }
                elseif (-not $approved) {
                    $status = if ([bool]$WhatIfPreference) { 'WhatIf' } else { 'Declined' }
                    $targetResult = New-KNATTargetResult -OperationId $operationId -FunctionName 'Invoke-KNATDRAGroupMove' `
                        -Target ([string]$item.DistinguishedName) -OriginalTarget ([string]$item.DistinguishedName) `
                        -TargetType Unknown -RowNumber $item.RowNumber -StateChanging -Succeeded $false -Changed $false `
                        -Status $status -Provider 'DRA' -Data ([pscustomobject]@{
                            TargetContainer=$item.TargetContainer; ExpectedDistinguishedName=$item.ExpectedDistinguishedName
                            Ticket=$item.Ticket; Reason=$item.Reason; Submitted=$false; Verified=$false
                        })
                    $rowOutcome = 'Skipped'
                }
                else {
                    $submission = $null
                    # Written before the vendor call. If the process is killed during the call, this
                    # progress record is the only local evidence that the row was being submitted.
                    $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                        -FunctionName 'Invoke-KNATDRAGroupMove' -Status Running -TotalCount $items.Count `
                        -CompletedCount $completed -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
                        -CancelledCount $cancelled -CurrentTarget $item.DistinguishedName -Message 'Submitting Move-DRAGroup.') -OperationRoot $root
                    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
                    $inFlightStopwatch = $stopwatch
                    $inFlightItem = $item
                    try {
                        $submission = Invoke-KNATDRAGroupMoveCommand -Identifier $item.DistinguishedName `
                            -TargetContainer $item.TargetContainer -Domain $item.Domain `
                            -DRARestServer $DRARestServer -DRARestPort $DRARestPort `
                            -DRAHostServer $DRAHostServer -DRAHostPort $DRAHostPort -TimeoutSeconds $TimeoutSeconds
                        $verification = Wait-KNATDRAGroupMoveVerification -ExpectedDistinguishedName $item.ExpectedDistinguishedName `
                            -Domain $item.Domain -DRARestServer $DRARestServer -DRARestPort $DRARestPort `
                            -DRAHostServer $DRAHostServer -DRAHostPort $DRAHostPort -QueryTimeoutSeconds $TimeoutSeconds `
                            -VerificationTimeoutSeconds $VerificationTimeoutSeconds -PollSeconds $VerificationPollSeconds `
                            -Configuration $Configuration
                        if ($verification.Verified) {
                            $targetResult = New-KNATTargetResult -OperationId $operationId -FunctionName 'Invoke-KNATDRAGroupMove' `
                                -Target ([string]$item.DistinguishedName) -OriginalTarget ([string]$item.DistinguishedName) `
                                -TargetType Unknown -RowNumber $item.RowNumber -StateChanging -Succeeded $true -Changed $true `
                                -Status 'MovedAndVerified' -DurationMs ([long]$stopwatch.ElapsedMilliseconds) -Provider 'DRA' `
                                -Data ([pscustomobject]@{
                                    TargetContainer=$item.TargetContainer; ExpectedDistinguishedName=$item.ExpectedDistinguishedName
                                    ObservedDistinguishedName=$verification.ObservedDistinguishedName; Ticket=$item.Ticket; Reason=$item.Reason
                                    Submitted=$submission.Submitted; Verified=$verification.Verified; VerificationAttempts=$verification.Attempts
                                    VendorResults=$submission.VendorResults
                                })
                            $rowOutcome = 'Succeeded'
                        }
                        else {
                            $errorRecord = New-KNATErrorRecord -Category VerificationFailed -Code 'KNAT_DRA_MOVE_NOT_VERIFIED' `
                                -Summary "DRA accepted the group move, but KNAT did not verify '$($item.ExpectedDistinguishedName)' within $VerificationTimeoutSeconds seconds." `
                                -TechnicalMessage $verification.LastError -Target $item.DistinguishedName -Provider 'DRA'
                            $targetResult = New-KNATTargetResult -OperationId $operationId -FunctionName 'Invoke-KNATDRAGroupMove' `
                                -Target ([string]$item.DistinguishedName) -OriginalTarget ([string]$item.DistinguishedName) `
                                -TargetType Unknown -RowNumber $item.RowNumber -StateChanging -Succeeded $false -Changed $true `
                                -Status 'MovedVerificationFailed' -DurationMs ([long]$stopwatch.ElapsedMilliseconds) -Provider 'DRA' `
                                -Error $errorRecord -Data ([pscustomobject]@{
                                    TargetContainer=$item.TargetContainer; ExpectedDistinguishedName=$item.ExpectedDistinguishedName
                                    ObservedDistinguishedName=$verification.ObservedDistinguishedName; Ticket=$item.Ticket; Reason=$item.Reason
                                    Submitted=$submission.Submitted; Verified=$false; VerificationAttempts=$verification.Attempts
                                })
                            $rowOutcome = 'Failed'
                        }
                    }
                    catch {
                        $errorRecord = New-KNATErrorRecord -InputErrorRecord $_ -Category OperationFailed `
                            -Code 'KNAT_DRA_MOVE_SUBMISSION_FAILED' -Target $item.DistinguishedName -Provider 'DRA'
                        $targetResult = New-KNATTargetResult -OperationId $operationId -FunctionName 'Invoke-KNATDRAGroupMove' `
                            -Target ([string]$item.DistinguishedName) -OriginalTarget ([string]$item.DistinguishedName) `
                            -TargetType Unknown -RowNumber $item.RowNumber -StateChanging -Succeeded $false -Changed $false `
                            -Status 'SubmissionFailedOrUnknown' -DurationMs ([long]$stopwatch.ElapsedMilliseconds) -Provider 'DRA' `
                            -Error $errorRecord -Data ([pscustomobject]@{
                                TargetContainer=$item.TargetContainer; ExpectedDistinguishedName=$item.ExpectedDistinguishedName
                                Ticket=$item.Ticket; Reason=$item.Reason; Submitted='Unknown'; Verified=$false
                            })
                        $rowOutcome = 'Failed'
                        # The move may or may not have been applied, and DRA may be unavailable: submit
                        # nothing more until an operator has reviewed this row.
                        $haltStatus = 'NotSubmitted'
                    }
                    finally { $stopwatch.Stop() }
                }
                $results.Add($targetResult)
                $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
                $inFlightItem = $null
                $lastResultsPath = $write.ResultsPath
                if ($rowOutcome -eq 'Succeeded') { $succeeded++ }
                elseif ($rowOutcome -eq 'Failed') { $failed++ }
                elseif ($rowOutcome -eq 'Cancelled') { $cancelled++ }
                else { $skipped++ }
                $completed++
                $progressStatus = if ($haltStatus -eq 'Cancelled') { 'CancellationRequested' } else { 'Running' }
                $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                    -FunctionName 'Invoke-KNATDRAGroupMove' -Status $progressStatus -TotalCount $items.Count `
                    -CompletedCount $completed -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
                    -CancelledCount $cancelled -CurrentTarget $item.DistinguishedName -Message $targetResult.Status) -OperationRoot $root
            }

            # A stop request is reported first, as for other KNAT operations; FailedCount still shows failed rows.
            $finalStatus = if ($haltStatus -eq 'Cancelled') { 'Cancelled' } elseif ($failed -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
            $finalMessage = if ($finalStatus -eq 'Cancelled') { 'DRA group-move operation stopped after a cancellation request.' } else { 'DRA group-move operation completed.' }
            $endTime = [datetime]::Now
            if ($endTime.ToUniversalTime() -lt $startTime.ToUniversalTime()) { $endTime = $startTime }
            $finalOperation = New-KNATOperation -FunctionName 'Invoke-KNATDRAGroupMove' -Category 'DRA' -StateChanging `
                -OperationId $operationId -StartTime $startTime -EndTime $endTime -TargetCount $items.Count `
                -CompletedCount $completed -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
                -CancelledCount $cancelled -Status $finalStatus -ReportPath $lastResultsPath
            $null = Save-KNATOperationRecord -Operation $finalOperation -OperationRoot $root
            $finalized = $true
            try {
                $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                    -FunctionName 'Invoke-KNATDRAGroupMove' -Status $finalStatus -TotalCount $items.Count `
                    -CompletedCount $completed -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
                    -CancelledCount $cancelled -Message $finalMessage) -OperationRoot $root
            }
            catch {
                Write-Warning ("The final DRA group-move progress record could not be written. {0}" -f $_.Exception.Message)
            }
        }
        finally {
            if (-not $finalized) {
                # Ctrl+C (a pipeline stop) or an error ended the batch early. A pipeline stop skips
                # catch blocks but runs this block. Record the row that was in progress, then close
                # the operation as Interrupted so it never stays Running. Every result is assigned
                # or discarded, because nothing may be written to a stopping pipeline, and each step
                # is best effort so the original stop or error still reaches the caller.
                try {
                    if ($null -ne $inFlightItem) {
                        $interruptedResult = $targetResult
                        $interruptedOutcome = $rowOutcome
                        if ($null -eq $interruptedResult) {
                            # The vendor call or the verification was cut short. A returned submission
                            # means DRA accepted the move; otherwise the outcome is unknown.
                            $wasSubmitted = ($null -ne $submission)
                            $interruptedStatus = if ($wasSubmitted) { 'MovedVerificationFailed' } else { 'SubmissionFailedOrUnknown' }
                            $interruptedSubmitted = if ($wasSubmitted) { $true } else { 'Unknown' }
                            $interruptedDurationMs = if ($null -ne $inFlightStopwatch) { [long]$inFlightStopwatch.ElapsedMilliseconds } else { [long]0 }
                            $interruptedError = New-KNATErrorRecord -Category OperationFailed -Code 'KNAT_DRA_MOVE_INTERRUPTED' `
                                -Summary "The group-move batch was interrupted while '$($inFlightItem.DistinguishedName)' was in progress. Review it in DRA and Active Directory before any follow-on action." `
                                -Target $inFlightItem.DistinguishedName -Provider 'DRA'
                            $interruptedResult = New-KNATTargetResult -OperationId $operationId -FunctionName 'Invoke-KNATDRAGroupMove' `
                                -Target ([string]$inFlightItem.DistinguishedName) -OriginalTarget ([string]$inFlightItem.DistinguishedName) `
                                -TargetType Unknown -RowNumber $inFlightItem.RowNumber -StateChanging -Succeeded $false -Changed $wasSubmitted `
                                -Status $interruptedStatus -DurationMs $interruptedDurationMs -Provider 'DRA' `
                                -Error $interruptedError -Data ([pscustomobject]@{
                                    TargetContainer=$inFlightItem.TargetContainer; ExpectedDistinguishedName=$inFlightItem.ExpectedDistinguishedName
                                    Ticket=$inFlightItem.Ticket; Reason=$inFlightItem.Reason; Submitted=$interruptedSubmitted; Verified=$false
                                    Interrupted=$true
                                })
                            $interruptedOutcome = 'Failed'
                        }
                        $interruptedWrite = Save-KNATTargetResult -TargetResult $interruptedResult -OperationRoot $root
                        $inFlightItem = $null
                        $lastResultsPath = $interruptedWrite.ResultsPath
                        if ($interruptedOutcome -eq 'Succeeded') { $succeeded++ } else { $failed++ }
                        $completed++
                    }
                }
                catch { $null = $_ }
                $outcomeCount = $succeeded + $failed + $skipped + $cancelled
                $recordedCompleted = [int][math]::Min($items.Count, [math]::Max($completed, $outcomeCount))
                try {
                    $interruptedEndTime = [datetime]::Now
                    if ($interruptedEndTime.ToUniversalTime() -lt $startTime.ToUniversalTime()) { $interruptedEndTime = $startTime }
                    $interruptedOperation = New-KNATOperation -FunctionName 'Invoke-KNATDRAGroupMove' -Category 'DRA' -StateChanging `
                        -OperationId $operationId -StartTime $startTime -EndTime $interruptedEndTime -TargetCount $items.Count `
                        -CompletedCount $recordedCompleted -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
                        -CancelledCount $cancelled -Status Interrupted -ReportPath $lastResultsPath
                    $null = Save-KNATOperationRecord -Operation $interruptedOperation -OperationRoot $root
                }
                catch { $null = $_ }
                try {
                    # Progress records have no Interrupted status: Failed with this message marks the early end.
                    $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                        -FunctionName 'Invoke-KNATDRAGroupMove' -Status Failed -TotalCount $items.Count `
                        -CompletedCount $recordedCompleted -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
                        -CancelledCount $cancelled -Message 'DRA group-move operation was interrupted before completion.') -OperationRoot $root
                }
                catch { $null = $_ }
            }
        }
        return $results.ToArray()
    }
}
