#Requires -Version 5.1
[CmdletBinding()]
param ()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$testRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-ExecutionRuntimeTest-' + [guid]::NewGuid().ToString('N'))
$module = $null
try {
    $null = New-Item -Path $testRoot -ItemType Directory -Force
    $module = Import-Module -Name $moduleManifest -Force -PassThru -ErrorAction Stop
    $expectedVersion = [string](Import-PowerShellDataFile -LiteralPath $moduleManifest).ModuleVersion
    if ([string](Get-KNATVersion).Version -ne $expectedVersion) {
        throw "Unexpected KNAT version. Expected $expectedVersion."
    }

    $targets = @(Resolve-KNATTarget @('TEST-A', 'TEST-B', 'TEST-C', 'test-a'))
    $operationId = [guid]::NewGuid()
    $plan = & $module {
        param($Items, $Id)
        New-KNATExecutionPlan -FunctionName 'Test-KNATSyntheticWorker' -Category 'Test' -ReadOnly -Targets $Items -OperationId $Id -ThrottleLimit 2 -BatchSize 2 -TimeoutSeconds 10
    } $targets $operationId

    $worker = {
        param($Target, $Context)
        if ($Target.ComputerName -eq 'TEST-B' -and $Context.Attempt -eq 1) {
            return [pscustomobject]@{
                Succeeded = $false; Status = 'TransientFailure'; Retryable = $true
                Submitted = $false; ErrorCategory = 'Connectivity'; ErrorCode = 'TEST_TRANSIENT'
                ErrorSummary = 'Synthetic transient failure.'; Data = [pscustomobject]@{ Attempt = $Context.Attempt }
            }
        }
        if ($Target.ComputerName -eq 'TEST-C') {
            return [pscustomobject]@{
                Succeeded = $false; Status = 'Failed'; Retryable = $false
                Submitted = $false; ErrorCategory = 'OperationFailed'; ErrorCode = 'TEST_FAILURE'
                ErrorSummary = 'Synthetic permanent failure.'; Data = [pscustomobject]@{ Attempt = $Context.Attempt }
            }
        }
        return [pscustomobject]@{
            Succeeded = $true; Status = 'Succeeded'; Changed = $false; RestartRequired = $false
            Transport = 'Local'; Provider = 'SyntheticWorker'
            Data = [pscustomobject]@{ ComputerName = $Target.ComputerName; Attempt = $Context.Attempt }
        }
    }

    $execution = & $module {
        param($Plan, $Worker, $Root)
        Invoke-KNATExecutionPlan -ExecutionPlan $Plan -WorkerScript $Worker -OperationRoot $Root -RetryCount 1 -RetryDelayMilliseconds 0 -PollMilliseconds 10
    } $plan $worker $testRoot

    if ($execution.PSObject.TypeNames[0] -ne 'KNAT.ExecutionResult') { throw 'Execution result type is invalid.' }
    if ($execution.Operation.Status -ne 'CompletedWithErrors' -or $execution.Operation.CompletedCount -ne 4) { throw 'Execution summary counts are invalid.' }
    if ($execution.Operation.SucceededCount -ne 2 -or $execution.Operation.FailedCount -ne 1 -or $execution.Operation.SkippedCount -ne 1) { throw 'Execution outcome counts are invalid.' }
    if ([int]$execution.AttemptCounts['2'] -ne 2) { throw 'Retryable target was not attempted twice.' }

    $persisted = @(Get-KNATOperationResult -OperationId $operationId -OperationRoot $testRoot)
    if ($persisted.Count -ne 4 -or @($persisted | Where-Object Succeeded).Count -ne 2) { throw 'Persisted target results are invalid.' }
    if ($persisted[0].PSObject.TypeNames[0] -ne 'KNAT.TargetResult') { throw 'Persisted target result type is invalid.' }

    $progress = Get-KNATOperationProgress -OperationId $operationId -OperationRoot $testRoot
    $progressHistory = @(Get-KNATOperationProgress -OperationId $operationId -OperationRoot $testRoot -History)
    if ($progress.PSObject.TypeNames[0] -ne 'KNAT.ProgressEvent' -or $progress.PercentComplete -ne 100) { throw 'Final progress record is invalid.' }
    if ($progressHistory.Count -lt 2) { throw 'Progress history did not contain multiple records.' }

    $retryState = & $module {
        [pscustomobject]@{
            ReadOnlyRetry = Get-KNATRetryDecision -Attempt 1 -MaximumRetries 1 -Retryable $true -StateChanging $false -Submitted $false -BaseDelayMilliseconds 0
            SubmittedChange = Get-KNATRetryDecision -Attempt 1 -MaximumRetries 1 -Retryable $true -StateChanging $true -Submitted $true -BaseDelayMilliseconds 0
        }
    }
    if (-not $retryState.ReadOnlyRetry.ShouldRetry -or $retryState.SubmittedChange.ShouldRetry) { throw 'Retry policy returned an unsafe decision.' }

    $cancelOperationId = [guid]::NewGuid()
    $cancelPlan = & $module {
        param($Items, $Id)
        New-KNATExecutionPlan -FunctionName 'Test-KNATCancellation' -Category Test -ReadOnly -Targets $Items -OperationId $Id -ThrottleLimit 1 -BatchSize 1
    } @(Resolve-KNATTarget @('CANCEL-A', 'CANCEL-B')) $cancelOperationId
    $null = & $module { param($Plan, $Root) Save-KNATExecutionCheckpoint -ExecutionPlan $Plan -OperationRoot $Root } $cancelPlan $testRoot
    $cancel = Stop-KNATOperation -OperationId $cancelOperationId -OperationRoot $testRoot -Confirm:$false
    if (-not $cancel.Requested -or -not (Test-Path -LiteralPath $cancel.CancellationPath)) { throw 'Cancellation request was not stored.' }
    $cancelExecution = & $module {
        param($Plan, $Worker, $Root)
        Invoke-KNATExecutionPlan -ExecutionPlan $Plan -WorkerScript $Worker -OperationRoot $Root -RetryDelayMilliseconds 0 -PollMilliseconds 10
    } $cancelPlan $worker $testRoot
    if ($cancelExecution.Operation.Status -ne 'Cancelled' -or $cancelExecution.Operation.CancelledCount -ne 2) { throw 'Cancellation did not stop pending targets.' }

    foreach ($privateName in @('Invoke-KNATExecutionPlan', 'Get-KNATRetryDecision', 'New-KNATProgressEvent', 'Save-KNATProgressEvent', 'Save-KNATTargetResult', 'Test-KNATCancellationRequested')) {
        if ($null -ne (Get-Command -Name $privateName -ErrorAction SilentlyContinue)) { throw "Private execution function was exported: $privateName" }
    }

    Write-Host '[PASS] Bounded worker scheduler returned KNAT.ExecutionResult.' -ForegroundColor Green
    Write-Host '[PASS] Worker scheduler completed all eligible and ineligible targets.' -ForegroundColor Green
    Write-Host '[PASS] Retryable read-only failure was retried once.' -ForegroundColor Green
    Write-Host '[PASS] Permanent failure was preserved without stopping other targets.' -ForegroundColor Green
    Write-Host '[PASS] Duplicate target was persisted as skipped.' -ForegroundColor Green
    Write-Host '[PASS] Per-target results were persisted and restored as KNAT.TargetResult.' -ForegroundColor Green
    Write-Host '[PASS] Final progress reached 100 percent.' -ForegroundColor Green
    Write-Host '[PASS] Progress history preserved multiple updates.' -ForegroundColor Green
    Write-Host '[PASS] Retry policy blocks submitted state-changing retries.' -ForegroundColor Green
    Write-Host '[PASS] Cancellation request was stored locally.' -ForegroundColor Green
    Write-Host '[PASS] Pre-requested cancellation prevented pending worker execution.' -ForegroundColor Green
    Write-Host '[PASS] Execution-runtime implementation functions remain private.' -ForegroundColor Green
}
finally {
    if ($null -ne $module) { Remove-Module -Name $module.Name -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue }
}
