function Invoke-KNATExecutionPlan {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$ExecutionPlan,
        [Parameter(Mandatory)][scriptblock]$WorkerScript,
        [string]$OperationRoot,
        [ValidateRange(0, 10)][int]$RetryCount = 1,
        [ValidateRange(0, 60000)][int]$RetryDelayMilliseconds = 2000,
        [ValidateRange(10, 1000)][int]$PollMilliseconds = 50,
        [AllowNull()][System.Collections.IDictionary]$WorkerContextData,
        [ValidateRange(1, 1000)][int]$CheckpointInterval = 25
    )

    if ($ExecutionPlan.PSObject.TypeNames -notcontains 'KNAT.ExecutionPlan') {
        throw 'ExecutionPlan must be a KNAT.ExecutionPlan object.'
    }

    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists
    $operationId = [guid]$ExecutionPlan.OperationId
    $targetStates = [ordered]@{}
    $results = New-Object System.Collections.Generic.List[object]
    $attemptCounts = @{}
    $succeededCount = 0
    $failedCount = 0
    $skippedCount = 0
    $cancelledCount = 0
    $timedOutCount = 0
    $restartRequiredCount = 0
    $completedCount = 0
    $startTime = [datetime]::Now
    $lastResultsPath = $null
    $lastProgressPath = $null
    $checkpointPath = $null
    $operation = $null
    $cancelWasRequested = $false
    $finishedNormally = $false
    $completionsSinceCheckpoint = 0
    $checkpointWarningWritten = $false
    $progressWarningWritten = $false
    # How long the cleanup waits for workers it stops before it abandons them.
    $stopWaitMilliseconds = 3000

    foreach ($target in $ExecutionPlan.Targets) {
        $targetStates[[string]$target.InputIndex] = if ($target.EligibleForExecution) { 'Pending' } else { 'Skipped' }
    }
    $batchByIndex = @{}
    foreach ($batch in @($ExecutionPlan.Batches)) {
        foreach ($batchTarget in @($batch.Targets)) {
            $batchByIndex[[string]$batchTarget.InputIndex] = [int]$batch.BatchNumber
        }
    }

    $pending = New-Object System.Collections.Queue
    $pool = $null
    $active = New-Object System.Collections.ArrayList
    # Workers asked to stop after a timeout. They are disposed once their pipeline has ended, so a
    # worker blocked in a .NET or native call never blocks the scheduler.
    $stopping = New-Object System.Collections.ArrayList
    # A worker taken off the active list and not yet disposed or moved to the stopping list.
    $currentJob = $null
    $wrapperScript = @'
param($Target, $WorkerContext, $WorkerText)
$worker = [scriptblock]::Create($WorkerText)
& $worker $Target $WorkerContext
'@

    try {
        $checkpointWrite = Save-KNATExecutionCheckpoint -ExecutionPlan $ExecutionPlan -TargetStates $targetStates -OperationRoot $root
        $checkpointPath = $checkpointWrite.CheckpointPath

        foreach ($target in $ExecutionPlan.IneligibleTargets) {
            $status = if ($target.IsDuplicate) { 'SkippedDuplicate' } else { 'SkippedInvalidTarget' }
            $resultParameters = @{
                OperationId     = $operationId
                FunctionName    = $ExecutionPlan.Function
                Target          = if (-not [string]::IsNullOrWhiteSpace([string]$target.ComputerName)) { [string]$target.ComputerName } elseif (-not [string]::IsNullOrWhiteSpace([string]$target.InputValue)) { [string]$target.InputValue } else { '<empty>' }
                OriginalTarget  = [string]$target.InputValue
                TargetType      = [string]$target.TargetType
                RowNumber       = $target.RowNumber
                Succeeded       = $false
                Changed         = $false
                Status          = $status
                DurationMs      = 0
                Transport       = $null
                Provider        = 'KNAT.Execution'
                Data            = [pscustomobject]@{ ValidationMessage = $target.ValidationMessage; DuplicateOfIndex = $target.DuplicateOfIndex }
            }
            if ($ExecutionPlan.ReadOnly) { $resultParameters.ReadOnly = $true } else { $resultParameters.StateChanging = $true }
            $targetResult = New-KNATTargetResult @resultParameters
            $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
            $lastResultsPath = $write.ResultsPath
            $results.Add($targetResult)
            $skippedCount++
            $completedCount++
        }

        $operationParameters = @{
            FunctionName        = $ExecutionPlan.Function
            Category            = $ExecutionPlan.Category
            OperationId         = $operationId
            StartTime           = $startTime
            TargetCount         = $ExecutionPlan.TargetCount
            CompletedCount      = $completedCount
            SucceededCount      = $succeededCount
            FailedCount         = $failedCount
            SkippedCount        = $skippedCount
            CancelledCount      = $cancelledCount
            TimedOutCount       = $timedOutCount
            RestartRequiredCount = $restartRequiredCount
            Status              = 'Running'
            CheckpointPath      = $checkpointPath
        }
        if ($ExecutionPlan.ReadOnly) { $operationParameters.ReadOnly = $true } else { $operationParameters.StateChanging = $true }
        $operation = New-KNATOperation @operationParameters
        $null = Save-KNATOperationRecord -Operation $operation -OperationRoot $root

        $initialProgress = New-KNATProgressEvent `
            -OperationId $operationId `
            -FunctionName $ExecutionPlan.Function `
            -Status 'Running' `
            -TotalCount $ExecutionPlan.TargetCount `
            -CompletedCount $completedCount `
            -SkippedCount $skippedCount `
            -BatchCount $ExecutionPlan.Batches.Count `
            -Message 'Execution plan started.'
        $progressWrite = Save-KNATProgressEvent -ProgressEvent $initialProgress -OperationRoot $root
        $lastProgressPath = $progressWrite.CurrentPath

        foreach ($target in $ExecutionPlan.EligibleTargets) {
            $pending.Enqueue([pscustomobject]@{ Target = $target; Attempt = 1; NotBefore = [datetime]::MinValue })
            $attemptCounts[[string]$target.InputIndex] = 0
        }

        $pool = [runspacefactory]::CreateRunspacePool(1, $ExecutionPlan.ThrottleLimit)
        $pool.Open()

        while ($pending.Count -gt 0 -or $active.Count -gt 0) {
            for ($index = $stopping.Count - 1; $index -ge 0; $index--) {
                $stoppedJob = $stopping[$index]
                if ($stoppedJob.AsyncResult.IsCompleted) {
                    $stopping.RemoveAt($index)
                    $stoppedJob.PowerShell.Dispose()
                }
            }

            $cancellationRequested = Test-KNATCancellationRequested -OperationId $operationId -OperationRoot $root

            if ($cancellationRequested -and $pending.Count -gt 0) {
                while ($pending.Count -gt 0) {
                    $entry = $pending.Dequeue()
                    $target = $entry.Target
                    $targetStates[[string]$target.InputIndex] = 'Cancelled'
                    $parameters = @{
                        OperationId = $operationId; FunctionName = $ExecutionPlan.Function
                        Target = $target.ComputerName; OriginalTarget = $target.InputValue
                        TargetType = $target.TargetType; RowNumber = $target.RowNumber
                        Succeeded = $false; Changed = $false; Status = 'Cancelled'
                        Provider = 'KNAT.Execution'; Data = [pscustomobject]@{ AttemptCount = $attemptCounts[[string]$target.InputIndex] }
                    }
                    if ($ExecutionPlan.ReadOnly) { $parameters.ReadOnly = $true } else { $parameters.StateChanging = $true }
                    $targetResult = New-KNATTargetResult @parameters
                    $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
                    $lastResultsPath = $write.ResultsPath
                    $results.Add($targetResult)
                    $cancelledCount++
                    $completedCount++
                }
            }

            # A worker that is still stopping keeps its runspace, so it counts against the throttle
            # limit. A retry that is not due yet goes back to the end of the queue.
            $dispatchChecks = $pending.Count
            while (-not $cancellationRequested -and $dispatchChecks -gt 0 -and $pending.Count -gt 0 -and
                ($active.Count + $stopping.Count) -lt $ExecutionPlan.ThrottleLimit) {
                $dispatchChecks--
                $entry = $pending.Dequeue()
                if ($entry.NotBefore -gt [datetime]::UtcNow) {
                    $pending.Enqueue($entry)
                    continue
                }
                $target = $entry.Target
                $attempt = [int]$entry.Attempt
                $attemptCounts[[string]$target.InputIndex] = $attempt
                $targetStates[[string]$target.InputIndex] = 'InProgress'

                $contextData = [ordered]@{
                    OperationId      = $operationId
                    Attempt          = $attempt
                    MaximumRetries   = $RetryCount
                    CancellationPath = Get-KNATCancellationRequestPath -OperationId $operationId -OperationRoot $root
                }
                if ($null -ne $WorkerContextData) {
                    foreach ($key in $WorkerContextData.Keys) {
                        $name = [string]$key
                        if ($contextData.Contains($name)) {
                            throw "WorkerContextData cannot replace reserved property '$name'."
                        }
                        $contextData[$name] = $WorkerContextData[$key]
                    }
                }
                $context = [pscustomobject]$contextData

                $powerShell = [powershell]::Create()
                $powerShell.RunspacePool = $pool
                $null = $powerShell.AddScript($wrapperScript).AddArgument($target).AddArgument($context).AddArgument($WorkerScript.ToString())
                $asyncResult = $powerShell.BeginInvoke()
                $stopwatch = [Diagnostics.Stopwatch]::StartNew()
                $null = $active.Add([pscustomobject]@{
                    Target = $target; Attempt = $attempt; PowerShell = $powerShell
                    AsyncResult = $asyncResult; Stopwatch = $stopwatch
                })
            }

            for ($index = $active.Count - 1; $index -ge 0; $index--) {
                $job = $active[$index]
                $isTimedOut = (-not $job.AsyncResult.IsCompleted -and $job.Stopwatch.Elapsed.TotalSeconds -ge $ExecutionPlan.TimeoutSeconds)
                if (-not $job.AsyncResult.IsCompleted -and -not $isTimedOut) { continue }

                $active.RemoveAt($index)
                $currentJob = $job
                $job.Stopwatch.Stop()
                $workerOutput = @()
                $workerFailure = $null
                $retryable = $false
                $submitted = $false
                $failureState = $null

                if ($isTimedOut) {
                    # PowerShell.Stop() would wait until a worker blocked in a .NET or native call
                    # returns. BeginStop does not wait; the worker is disposed once it has stopped.
                    try { $null = $job.PowerShell.BeginStop($null, $null) } catch { }
                    $null = $stopping.Add($job)
                    $currentJob = $null
                    $failureState = 'TimedOut'
                    $retryable = [bool]$ExecutionPlan.ReadOnly
                    $workerFailure = New-KNATErrorRecord `
                        -Category 'Timeout' `
                        -Code 'KNAT_WORKER_TIMEOUT' `
                        -Summary "Worker timed out after $($ExecutionPlan.TimeoutSeconds) seconds." `
                        -Target $job.Target.ComputerName `
                        -Provider 'KNAT.Execution' `
                        -Retryable $retryable `
                        -Attempt $job.Attempt
                }
                else {
                    try {
                        $workerOutput = @($job.PowerShell.EndInvoke($job.AsyncResult))
                        if ($job.PowerShell.HadErrors) {
                            throw [string]$job.PowerShell.Streams.Error[0]
                        }
                    }
                    catch {
                        $failureState = 'Failed'
                        $workerFailure = New-KNATErrorRecord `
                            -InputErrorRecord $_ `
                            -Category 'InternalError' `
                            -Target $job.Target.ComputerName `
                            -Provider 'KNAT.Execution' `
                            -Attempt $job.Attempt
                    }
                }

                $workerResult = if ($workerOutput.Count -eq 1) { $workerOutput[0] } else { $null }
                if ($null -eq $workerFailure -and $null -ne $workerResult -and
                    $null -ne $workerResult.PSObject.Properties['Succeeded'] -and
                    -not [bool]$workerResult.Succeeded) {
                    $failureState = if ($workerResult.PSObject.Properties['Status']) { [string]$workerResult.Status } else { 'Failed' }
                    $retryable = if ($workerResult.PSObject.Properties['Retryable']) { [bool]$workerResult.Retryable } else { $false }
                    $submitted = if ($workerResult.PSObject.Properties['Submitted']) { [bool]$workerResult.Submitted } else { $false }
                    $category = if ($workerResult.PSObject.Properties['ErrorCategory']) { [string]$workerResult.ErrorCategory } else { 'OperationFailed' }
                    $summary = if ($workerResult.PSObject.Properties['ErrorSummary']) { [string]$workerResult.ErrorSummary } else { 'The worker reported failure.' }
                    $code = if ($workerResult.PSObject.Properties['ErrorCode']) { [string]$workerResult.ErrorCode } else { $null }
                    $technical = if ($workerResult.PSObject.Properties['TechnicalMessage']) { [string]$workerResult.TechnicalMessage } else { $null }
                    $workerFailure = New-KNATErrorRecord -Category $category -Code $code -Summary $summary -TechnicalMessage $technical -Target $job.Target.ComputerName -Provider 'KNAT.Execution' -Retryable $retryable -Attempt $job.Attempt
                }

                if ($null -ne $workerFailure) {
                    $decision = Get-KNATRetryDecision `
                        -Attempt $job.Attempt `
                        -MaximumRetries $RetryCount `
                        -Retryable $workerFailure.Retryable `
                        -StateChanging $ExecutionPlan.StateChanging `
                        -Submitted $submitted `
                        -BaseDelayMilliseconds $RetryDelayMilliseconds `
                        -FailureState $failureState
                    if ($decision.ShouldRetry -and -not (Test-KNATCancellationRequested -OperationId $operationId -OperationRoot $root)) {
                        # The retry waits in the queue, so the delay does not hold up other targets.
                        $targetStates[[string]$job.Target.InputIndex] = 'Pending'
                        $pending.Enqueue([pscustomobject]@{
                            Target = $job.Target; Attempt = $decision.NextAttempt
                            NotBefore = [datetime]::UtcNow.AddMilliseconds($decision.DelayMilliseconds)
                        })
                        if (-not $isTimedOut) { $job.PowerShell.Dispose() }
                        $currentJob = $null
                        continue
                    }
                }

                $isSuccess = ($null -eq $workerFailure)
                $status = if ($isSuccess) {
                    if ($null -ne $workerResult -and $workerResult.PSObject.Properties['Status']) { [string]$workerResult.Status } else { 'Succeeded' }
                }
                else { $failureState }
                $data = if ($isSuccess) {
                    if ($null -ne $workerResult -and $workerResult.PSObject.Properties['Data']) { $workerResult.Data } else { $workerOutput }
                }
                elseif ($null -ne $workerResult -and $workerResult.PSObject.Properties['Data']) { $workerResult.Data }
                else { $null }
                $changed = if ($isSuccess -and $null -ne $workerResult -and $workerResult.PSObject.Properties['Changed']) { [bool]$workerResult.Changed } else { $false }
                $restartRequired = if ($isSuccess -and $null -ne $workerResult -and $workerResult.PSObject.Properties['RestartRequired']) { [bool]$workerResult.RestartRequired } else { $false }
                $transport = if ($null -ne $workerResult -and $workerResult.PSObject.Properties['Transport']) { [string]$workerResult.Transport } else { 'Local' }
                $provider = if ($null -ne $workerResult -and $workerResult.PSObject.Properties['Provider']) { [string]$workerResult.Provider } else { 'KNAT.Execution' }

                $parameters = @{
                    OperationId = $operationId; FunctionName = $ExecutionPlan.Function
                    Target = $job.Target.ComputerName; OriginalTarget = $job.Target.InputValue
                    TargetType = $job.Target.TargetType; RowNumber = $job.Target.RowNumber
                    Succeeded = $isSuccess; Changed = $changed; Status = $status
                    RestartRequired = $restartRequired; DurationMs = [long]$job.Stopwatch.ElapsedMilliseconds
                    Transport = $transport; Provider = $provider; Data = $data; Error = $workerFailure
                }
                if ($ExecutionPlan.ReadOnly) { $parameters.ReadOnly = $true } else { $parameters.StateChanging = $true }
                $targetResult = New-KNATTargetResult @parameters
                $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
                $lastResultsPath = $write.ResultsPath
                $results.Add($targetResult)

                if ($isSuccess) {
                    $targetStates[[string]$job.Target.InputIndex] = 'Succeeded'
                    $succeededCount++
                    if ($restartRequired) { $restartRequiredCount++ }
                }
                elseif ($status -eq 'TimedOut') {
                    $targetStates[[string]$job.Target.InputIndex] = 'TimedOut'
                    $timedOutCount++
                }
                else {
                    $targetStates[[string]$job.Target.InputIndex] = 'Failed'
                    $failedCount++
                }
                $completedCount++
                if (-not $isTimedOut) { $job.PowerShell.Dispose() }
                $currentJob = $null

                # The checkpoint and progress files are advisory and results.jsonl is authoritative,
                # so a failed update is reported once and does not stop the run. The checkpoint is
                # rewritten every CheckpointInterval completions and again when the run ends.
                $completionsSinceCheckpoint++
                if ($completionsSinceCheckpoint -ge $CheckpointInterval) {
                    try {
                        $checkpointWrite = Save-KNATExecutionCheckpoint -ExecutionPlan $ExecutionPlan -TargetStates $targetStates -OperationRoot $root
                        $checkpointPath = $checkpointWrite.CheckpointPath
                        $completionsSinceCheckpoint = 0
                    }
                    catch {
                        if (-not $checkpointWarningWritten) {
                            $checkpointWarningWritten = $true
                            Write-Warning ("The execution checkpoint could not be updated; the run continues. {0}" -f $_.Exception.Message)
                        }
                    }
                }
                $progressStatus = if (Test-KNATCancellationRequested -OperationId $operationId -OperationRoot $root) { 'CancellationRequested' } else { 'Running' }
                $progress = New-KNATProgressEvent `
                    -OperationId $operationId -FunctionName $ExecutionPlan.Function -Status $progressStatus `
                    -TotalCount $ExecutionPlan.TargetCount -CompletedCount $completedCount `
                    -SucceededCount $succeededCount -FailedCount $failedCount -SkippedCount $skippedCount `
                    -CancelledCount $cancelledCount -TimedOutCount $timedOutCount `
                    -CurrentBatch ([int]$batchByIndex[[string]$job.Target.InputIndex]) `
                    -BatchCount $ExecutionPlan.Batches.Count -CurrentTarget $job.Target.ComputerName
                try {
                    $progressWrite = Save-KNATProgressEvent -ProgressEvent $progress -OperationRoot $root
                    $lastProgressPath = $progressWrite.CurrentPath
                }
                catch {
                    if (-not $progressWarningWritten) {
                        $progressWarningWritten = $true
                        Write-Warning ("The operation progress could not be updated; the run continues. {0}" -f $_.Exception.Message)
                    }
                }
            }

            if ($active.Count -gt 0 -or $pending.Count -gt 0) { Start-Sleep -Milliseconds $PollMilliseconds }
        }

        try {
            $checkpointWrite = Save-KNATExecutionCheckpoint -ExecutionPlan $ExecutionPlan -TargetStates $targetStates -OperationRoot $root
            $checkpointPath = $checkpointWrite.CheckpointPath
        }
        catch {
            Write-Warning ("The final execution checkpoint could not be written. {0}" -f $_.Exception.Message)
        }
        $cancelWasRequested = Test-KNATCancellationRequested -OperationId $operationId -OperationRoot $root
        # A run that has no outcome for every target did not finish, so it is never reported as
        # Completed or Cancelled.
        $finalStatus = if ($completedCount -lt [int]$ExecutionPlan.TargetCount) { 'Interrupted' }
        elseif ($cancelWasRequested -and $cancelledCount -gt 0) { 'Cancelled' }
        elseif (($failedCount + $timedOutCount) -gt 0) { 'CompletedWithErrors' }
        else { 'Completed' }
        $endTime = [datetime]::Now
        if ($endTime.ToUniversalTime() -lt $startTime.ToUniversalTime()) { $endTime = $startTime }

        $finalOperationParameters = @{
            FunctionName = $ExecutionPlan.Function; Category = $ExecutionPlan.Category
            OperationId = $operationId; StartTime = $startTime; EndTime = $endTime
            TargetCount = $ExecutionPlan.TargetCount; CompletedCount = $completedCount
            SucceededCount = $succeededCount; FailedCount = $failedCount; SkippedCount = $skippedCount
            CancelledCount = $cancelledCount; TimedOutCount = $timedOutCount
            RestartRequiredCount = $restartRequiredCount; Status = $finalStatus
            CheckpointPath = $checkpointPath; ReportPath = $lastResultsPath
        }
        if ($ExecutionPlan.ReadOnly) { $finalOperationParameters.ReadOnly = $true } else { $finalOperationParameters.StateChanging = $true }
        $operation = New-KNATOperation @finalOperationParameters
        $null = Save-KNATOperationRecord -Operation $operation -OperationRoot $root
        # The operation record holds the end state; once it is written the run has finished.
        $finishedNormally = $true

        # Progress records have no Interrupted status: Failed with this message marks the early end.
        $finalProgressStatus = if ($finalStatus -eq 'Interrupted') { 'Failed' } else { $finalStatus }
        $finalProgressMessage = if ($finalStatus -eq 'Interrupted') { 'Execution was interrupted before completion.' } else { 'Execution plan completed.' }
        $finalProgress = New-KNATProgressEvent `
            -OperationId $operationId -FunctionName $ExecutionPlan.Function -Status $finalProgressStatus `
            -TotalCount $ExecutionPlan.TargetCount -CompletedCount $completedCount `
            -SucceededCount $succeededCount -FailedCount $failedCount -SkippedCount $skippedCount `
            -CancelledCount $cancelledCount -TimedOutCount $timedOutCount `
            -CurrentBatch $ExecutionPlan.Batches.Count -BatchCount $ExecutionPlan.Batches.Count `
            -Message $finalProgressMessage
        try {
            $progressWrite = Save-KNATProgressEvent -ProgressEvent $finalProgress -OperationRoot $root
            $lastProgressPath = $progressWrite.CurrentPath
        }
        catch {
            Write-Warning ("The final operation progress could not be written. {0}" -f $_.Exception.Message)
        }
    }
    finally {
        if (-not $finishedNormally) {
            # A stop request (GUI Cancel, closing the window, Ctrl+C) or an error ended the run early.
            # Record a terminal state first, so the operation never stays 'Running', and only then
            # stop the workers. Every result is discarded: the pipeline may be stopping.
            foreach ($stateKey in @($targetStates.Keys)) {
                if (@('Pending', 'InProgress') -contains [string]$targetStates[$stateKey]) {
                    $targetStates[$stateKey] = 'Unknown'
                }
            }
            $outcomeCount = $succeededCount + $failedCount + $skippedCount + $cancelledCount + $timedOutCount
            $recordedCompletedCount = [math]::Min([int]$ExecutionPlan.TargetCount, [math]::Max($completedCount, $outcomeCount))
            try {
                $interruptedCheckpoint = Save-KNATExecutionCheckpoint -ExecutionPlan $ExecutionPlan -TargetStates $targetStates -OperationRoot $root
                $checkpointPath = $interruptedCheckpoint.CheckpointPath
            }
            catch { }
            try {
                $interruptedEndTime = [datetime]::Now
                if ($interruptedEndTime.ToUniversalTime() -lt $startTime.ToUniversalTime()) { $interruptedEndTime = $startTime }
                $interruptedParameters = @{
                    FunctionName = $ExecutionPlan.Function; Category = $ExecutionPlan.Category
                    OperationId = $operationId; StartTime = $startTime; EndTime = $interruptedEndTime
                    TargetCount = $ExecutionPlan.TargetCount; CompletedCount = $recordedCompletedCount
                    SucceededCount = $succeededCount; FailedCount = $failedCount; SkippedCount = $skippedCount
                    CancelledCount = $cancelledCount; TimedOutCount = $timedOutCount
                    RestartRequiredCount = $restartRequiredCount; Status = 'Interrupted'
                    CheckpointPath = $checkpointPath; ReportPath = $lastResultsPath
                }
                if ($ExecutionPlan.ReadOnly) { $interruptedParameters.ReadOnly = $true } else { $interruptedParameters.StateChanging = $true }
                $interruptedOperation = New-KNATOperation @interruptedParameters
                $null = Save-KNATOperationRecord -Operation $interruptedOperation -OperationRoot $root
                $operation = $interruptedOperation
            }
            catch { }
            try {
                $interruptedProgress = New-KNATProgressEvent `
                    -OperationId $operationId -FunctionName $ExecutionPlan.Function -Status 'Failed' `
                    -TotalCount $ExecutionPlan.TargetCount -CompletedCount $recordedCompletedCount `
                    -SucceededCount $succeededCount -FailedCount $failedCount -SkippedCount $skippedCount `
                    -CancelledCount $cancelledCount -TimedOutCount $timedOutCount `
                    -BatchCount $ExecutionPlan.Batches.Count -Message 'Execution was interrupted before completion.'
                $progressWrite = Save-KNATProgressEvent -ProgressEvent $interruptedProgress -OperationRoot $root
                $lastProgressPath = $progressWrite.CurrentPath
            }
            catch { }
        }

        # Stop the remaining workers without waiting on any of them, then wait a bounded time, only
        # with .NET wait handles, for the ones stopped here. PowerShell.Dispose and RunspacePool
        # Close or Dispose would wait for a worker blocked in a .NET or native call, so such a
        # worker is abandoned and the pool is closed asynchronously.
        $jobsToStop = New-Object System.Collections.ArrayList
        foreach ($job in @($active.ToArray())) { $null = $jobsToStop.Add($job) }
        if ($null -ne $currentJob) { $null = $jobsToStop.Add($currentJob) }
        $active.Clear()
        foreach ($job in $jobsToStop) {
            if (-not $job.AsyncResult.IsCompleted) {
                try { $null = $job.PowerShell.BeginStop($null, $null) } catch { }
            }
            $null = $stopping.Add($job)
        }
        $stopClock = [Diagnostics.Stopwatch]::StartNew()
        foreach ($job in $jobsToStop) {
            $remainingMilliseconds = $stopWaitMilliseconds - $stopClock.ElapsedMilliseconds
            if ($remainingMilliseconds -le 0) { break }
            if (-not $job.AsyncResult.IsCompleted) {
                try { $null = $job.AsyncResult.AsyncWaitHandle.WaitOne([int]$remainingMilliseconds) } catch { }
            }
        }
        $workerAbandoned = $false
        foreach ($job in $stopping) {
            if ($job.AsyncResult.IsCompleted) {
                try { $job.PowerShell.Dispose() } catch { }
            }
            else {
                $workerAbandoned = $true
            }
        }
        $stopping.Clear()
        if ($null -ne $pool) {
            if ($workerAbandoned) {
                try { $null = $pool.BeginClose($null, $null) } catch { }
            }
            else {
                try { $pool.Close() } catch { }
                try { $pool.Dispose() } catch { }
            }
        }
    }

    # After an early end, execution only gets here when an error stopped the run in a session with
    # no enclosing try/catch. The operation is then the 'Interrupted' record written above, returned
    # with the targets collected so far, never a 'Completed' status for a cut-short run.
    $executionResult = [pscustomobject]@{
        SchemaVersion = '1.0'
        Operation     = $operation
        Results       = $results.ToArray()
        AttemptCounts = $attemptCounts
        ResultsPath   = $lastResultsPath
        ProgressPath  = $lastProgressPath
        CheckpointPath = $checkpointPath
        CancellationRequested = $cancelWasRequested
    }
    $executionResult.PSObject.TypeNames.Insert(0, 'KNAT.ExecutionResult')
    return $executionResult
}
