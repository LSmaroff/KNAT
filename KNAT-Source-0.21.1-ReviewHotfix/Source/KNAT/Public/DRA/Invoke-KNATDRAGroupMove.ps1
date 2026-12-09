function Invoke-KNATDRAGroupMove {
    <#
    .SYNOPSIS
        Executes an online-validated DRA group-move plan with confirmation and audit records.
    .DESCRIPTION
        Requires DRA.enabled and DRA.allowGroupMove. Moves are sequential, never retried,
        and verified with bounded read-only DRA polling. KNAT never uses the vendor
        IgnoreCertificateErrors option and does not attempt automatic rollback.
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
        if ([string]$Plan.ValidationMode -ne 'Online' -or -not [bool]$Plan.ReadyForExecution) { throw 'Plan must pass online validation before execution.' }
        if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
        $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration } else { $Configuration }
        if (-not [bool]$effective.DRA.enabled) { throw 'DRA integration is disabled in effective configuration.' }
        if (-not [bool]$effective.DRA.allowGroupMove) { throw 'DRA group moves are disabled by DRA.allowGroupMove.' }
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
            throw "DRA group-move preflight failed. $details"
        }
        $provider = Get-KNATDRAProvider -Import
        if (-not $provider.Ready) { throw "DRA provider is not ready. $($provider.Reason)" }
        $null = Get-KNATDRACommand -Name 'Move-DRAGroup' -RequiredParameter @('Identifier','TargetContainer','Domain','Timeout')

        $items = @($Plan.Items | Where-Object EligibleForExecution)
        if ($items.Count -eq 0) { throw 'The validated plan contains no eligible group moves.' }
        $operationId = [guid]::NewGuid()
        $results = New-Object System.Collections.Generic.List[object]
        $confirmOnce = [bool]$effective.Safety.confirmOncePerBatch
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
        $initialOperation = New-KNATOperation -FunctionName 'Invoke-KNATDRAGroupMove' -Category 'DRA' -StateChanging `
            -OperationId $operationId -StartTime $startTime -TargetCount $items.Count -Status Running
        $null = Save-KNATOperationRecord -Operation $initialOperation -OperationRoot $root
        $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
            -FunctionName 'Invoke-KNATDRAGroupMove' -Status Running -TotalCount $items.Count `
            -Message 'DRA group-move operation started.') -OperationRoot $root

        $succeeded = 0; $failed = 0; $skipped = 0; $completed = 0; $lastResultsPath = $null
        foreach ($item in $items) {
            $approved = if ($confirmOnce) { $true } else {
                $PSCmdlet.ShouldProcess(
                    "$($item.DistinguishedName) -> $($item.TargetContainer)",
                    'Submit Move-DRAGroup and verify the expected distinguished name'
                )
            }
            if (-not $approved) {
                $status = if ([bool]$WhatIfPreference) { 'WhatIf' } else { 'Declined' }
                $targetResult = New-KNATTargetResult -OperationId $operationId -FunctionName 'Invoke-KNATDRAGroupMove' `
                    -Target ([string]$item.DistinguishedName) -OriginalTarget ([string]$item.DistinguishedName) `
                    -TargetType Unknown -RowNumber $item.RowNumber -StateChanging -Succeeded $false -Changed $false `
                    -Status $status -Provider 'DRA' -Data ([pscustomobject]@{
                        TargetContainer=$item.TargetContainer; ExpectedDistinguishedName=$item.ExpectedDistinguishedName
                        Ticket=$item.Ticket; Reason=$item.Reason; Submitted=$false; Verified=$false
                    })
                $skipped++
            }
            else {
                $stopwatch = [Diagnostics.Stopwatch]::StartNew()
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
                        $succeeded++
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
                        $failed++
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
                    $failed++
                }
                finally { $stopwatch.Stop() }
            }
            $results.Add($targetResult)
            $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
            $lastResultsPath = $write.ResultsPath
            $completed++
            $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                -FunctionName 'Invoke-KNATDRAGroupMove' -Status Running -TotalCount $items.Count `
                -CompletedCount $completed -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
                -CurrentTarget $item.DistinguishedName -Message $targetResult.Status) -OperationRoot $root
        }

        $finalStatus = if ($failed -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
        $finalOperation = New-KNATOperation -FunctionName 'Invoke-KNATDRAGroupMove' -Category 'DRA' -StateChanging `
            -OperationId $operationId -StartTime $startTime -EndTime ([datetime]::Now) -TargetCount $items.Count `
            -CompletedCount $completed -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
            -Status $finalStatus -ReportPath $lastResultsPath
        $null = Save-KNATOperationRecord -Operation $finalOperation -OperationRoot $root
        $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
            -FunctionName 'Invoke-KNATDRAGroupMove' -Status $finalStatus -TotalCount $items.Count `
            -CompletedCount $completed -SucceededCount $succeeded -FailedCount $failed -SkippedCount $skipped `
            -Message 'DRA group-move operation completed.') -OperationRoot $root
        return $results.ToArray()
    }
}
