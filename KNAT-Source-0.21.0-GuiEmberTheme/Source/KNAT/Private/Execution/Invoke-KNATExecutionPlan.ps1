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
        [AllowNull()][System.Collections.IDictionary]$WorkerContextData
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

    foreach ($target in $ExecutionPlan.Targets) {
        $targetStates[[string]$target.InputIndex] = if ($target.EligibleForExecution) { 'Pending' } else { 'Skipped' }
    }

    $checkpointWrite = Save-KNATExecutionCheckpoint -ExecutionPlan $ExecutionPlan -TargetStates $targetStates -OperationRoot $root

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
        $results.Add($targetResult)
        $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
        $lastResultsPath = $write.ResultsPath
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
        CheckpointPath      = $checkpointWrite.CheckpointPath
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

    $pending = New-Object System.Collections.Queue
    foreach ($target in $ExecutionPlan.EligibleTargets) {
        $pending.Enqueue([pscustomobject]@{ Target = $target; Attempt = 1 })
        $attemptCounts[[string]$target.InputIndex] = 0
    }

    $pool = $null
    $active = New-Object System.Collections.ArrayList
    $wrapperScript = @'
param($Target, $WorkerContext, $WorkerText)
$worker = [scriptblock]::Create($WorkerText)
& $worker $Target $WorkerContext
'@

    try {
        $pool = [runspacefactory]::CreateRunspacePool(1, $ExecutionPlan.ThrottleLimit)
        $pool.Open()

        while ($pending.Count -gt 0 -or $active.Count -gt 0) {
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
                    $results.Add($targetResult)
                    $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
                    $lastResultsPath = $write.ResultsPath
                    $cancelledCount++
                    $completedCount++
                }
            }

            while (-not $cancellationRequested -and $pending.Count -gt 0 -and $active.Count -lt $ExecutionPlan.ThrottleLimit) {
                $entry = $pending.Dequeue()
                $target = $entry.Target
                $attempt = [int]$entry.Attempt
                $attemptCounts[[string]$target.InputIndex] = $attempt
                $targetStates[[string]$target.InputIndex] = 'InProgress'

                $powerShell = [powershell]::Create()
                $powerShell.RunspacePool = $pool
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
                $job.Stopwatch.Stop()
                $workerOutput = @()
                $workerFailure = $null
                $retryable = $false
                $submitted = $false
                $failureState = $null

                if ($isTimedOut) {
                    try { $job.PowerShell.Stop() } catch { }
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
                        if ($decision.DelayMilliseconds -gt 0) { Start-Sleep -Milliseconds $decision.DelayMilliseconds }
                        $targetStates[[string]$job.Target.InputIndex] = 'Pending'
                        $pending.Enqueue([pscustomobject]@{ Target = $job.Target; Attempt = $decision.NextAttempt })
                        $job.PowerShell.Dispose()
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
                $results.Add($targetResult)
                $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
                $lastResultsPath = $write.ResultsPath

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
                $job.PowerShell.Dispose()

                $checkpointWrite = Save-KNATExecutionCheckpoint -ExecutionPlan $ExecutionPlan -TargetStates $targetStates -OperationRoot $root
                $progressStatus = if (Test-KNATCancellationRequested -OperationId $operationId -OperationRoot $root) { 'CancellationRequested' } else { 'Running' }
                $progress = New-KNATProgressEvent `
                    -OperationId $operationId -FunctionName $ExecutionPlan.Function -Status $progressStatus `
                    -TotalCount $ExecutionPlan.TargetCount -CompletedCount $completedCount `
                    -SucceededCount $succeededCount -FailedCount $failedCount -SkippedCount $skippedCount `
                    -CancelledCount $cancelledCount -TimedOutCount $timedOutCount `
                    -BatchCount $ExecutionPlan.Batches.Count -CurrentTarget $job.Target.ComputerName
                $progressWrite = Save-KNATProgressEvent -ProgressEvent $progress -OperationRoot $root
                $lastProgressPath = $progressWrite.CurrentPath
            }

            if ($active.Count -gt 0 -or $pending.Count -gt 0) { Start-Sleep -Milliseconds $PollMilliseconds }
        }
    }
    finally {
        foreach ($job in @($active)) {
            try { $job.PowerShell.Stop() } catch { }
            $job.PowerShell.Dispose()
        }
        if ($null -ne $pool) {
            $pool.Close()
            $pool.Dispose()
        }
    }

    $checkpointWrite = Save-KNATExecutionCheckpoint -ExecutionPlan $ExecutionPlan -TargetStates $targetStates -OperationRoot $root
    $cancelWasRequested = Test-KNATCancellationRequested -OperationId $operationId -OperationRoot $root
    $finalStatus = if ($cancelWasRequested -and $cancelledCount -gt 0) { 'Cancelled' }
    elseif (($failedCount + $timedOutCount) -gt 0) { 'CompletedWithErrors' }
    else { 'Completed' }
    $endTime = [datetime]::Now

    $finalOperationParameters = @{
        FunctionName = $ExecutionPlan.Function; Category = $ExecutionPlan.Category
        OperationId = $operationId; StartTime = $startTime; EndTime = $endTime
        TargetCount = $ExecutionPlan.TargetCount; CompletedCount = $completedCount
        SucceededCount = $succeededCount; FailedCount = $failedCount; SkippedCount = $skippedCount
        CancelledCount = $cancelledCount; TimedOutCount = $timedOutCount
        RestartRequiredCount = $restartRequiredCount; Status = $finalStatus
        CheckpointPath = $checkpointWrite.CheckpointPath; ReportPath = $lastResultsPath
    }
    if ($ExecutionPlan.ReadOnly) { $finalOperationParameters.ReadOnly = $true } else { $finalOperationParameters.StateChanging = $true }
    $operation = New-KNATOperation @finalOperationParameters
    $null = Save-KNATOperationRecord -Operation $operation -OperationRoot $root

    $finalProgress = New-KNATProgressEvent `
        -OperationId $operationId -FunctionName $ExecutionPlan.Function -Status $finalStatus `
        -TotalCount $ExecutionPlan.TargetCount -CompletedCount $completedCount `
        -SucceededCount $succeededCount -FailedCount $failedCount -SkippedCount $skippedCount `
        -CancelledCount $cancelledCount -TimedOutCount $timedOutCount `
        -CurrentBatch $ExecutionPlan.Batches.Count -BatchCount $ExecutionPlan.Batches.Count `
        -Message 'Execution plan completed.'
    $progressWrite = Save-KNATProgressEvent -ProgressEvent $finalProgress -OperationRoot $root
    $lastProgressPath = $progressWrite.CurrentPath

    $executionResult = [pscustomobject]@{
        SchemaVersion = '1.0'
        Operation     = $operation
        Results       = $results.ToArray()
        AttemptCounts = $attemptCounts
        ResultsPath   = $lastResultsPath
        ProgressPath  = $lastProgressPath
        CheckpointPath = $checkpointWrite.CheckpointPath
        CancellationRequested = $cancelWasRequested
    }
    $executionResult.PSObject.TypeNames.Insert(0, 'KNAT.ExecutionResult')
    return $executionResult
}
