#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT execution runtime' {
    BeforeAll {
        Import-Module $moduleManifest -Force
        $script:RuntimeRoot = Join-Path ([IO.Path]::GetTempPath()) ('KNAT-Pester-Runtime-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:RuntimeRoot -ItemType Directory -Force
    }
    AfterAll {
        Remove-Module KNAT -Force -ErrorAction SilentlyContinue
        if (Test-Path $script:RuntimeRoot) { Remove-Item $script:RuntimeRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'persists progress and target results for a bounded worker run' {
        $module = Get-Module KNAT
        $targets = @(Resolve-KNATTarget @('PESTER-A', 'PESTER-B'))
        $id = [guid]::NewGuid()
        $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded=$true; Status='Succeeded'; Data=[pscustomobject]@{ Attempt=$Context.Attempt } } }
        $run = & $module {
            param($Targets, $Id, $Worker, $Root)
            $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 1
            Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $Worker -OperationRoot $Root -RetryDelayMilliseconds 0 -PollMilliseconds 10
        } $targets $id $worker $script:RuntimeRoot
        $run.Operation.SucceededCount | Should Be 2
        $run.Operation.Status | Should Be 'Completed'
        @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:RuntimeRoot).Count | Should Be 2
        (Get-KNATOperationProgress -OperationId $id -OperationRoot $script:RuntimeRoot).PercentComplete | Should Be 100
        (Get-KNATOperation -OperationId $id -OperationRoot $script:RuntimeRoot).Status | Should Be 'Completed'
    }
    It 'stores a cancellation request' {
        $module = Get-Module KNAT
        $targets = @(Resolve-KNATTarget 'CANCEL-TEST')
        $id = [guid]::NewGuid()
        & $module { param($Targets,$Id,$Root) $plan=New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id; $null=Save-KNATExecutionCheckpoint -ExecutionPlan $plan -OperationRoot $Root } $targets $id $script:RuntimeRoot
        (Stop-KNATOperation -OperationId $id -OperationRoot $script:RuntimeRoot -Confirm:$false).Requested | Should Be $true
    }

    Context 'Runs that end early' {
        It 'records an Interrupted operation when an error stops the run' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('HOSTA', 'HOSTB'))
            $id = [guid]::NewGuid()
            # A read-only worker that reports Changed=$true makes New-KNATTargetResult throw.
            $invoke = {
                & $module {
                    param($Targets, $Id, $Root)
                    $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 1
                    $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Changed = $true; Data = $null } }
                    Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10
                } $targets $id $script:RuntimeRoot
            }
            $invoke | Should Throw 'cannot report Changed'

            $operation = Get-KNATOperation -OperationId $id -OperationRoot $script:RuntimeRoot
            $operation.Status | Should Be 'Interrupted'
            $operation.EndTime | Should Not BeNullOrEmpty
            $checkpointPath = Join-Path -Path (Join-Path -Path $script:RuntimeRoot -ChildPath $id.ToString('D')) -ChildPath 'checkpoint.json'
            $checkpoint = & $module { param($Path) Read-KNATExecutionCheckpoint -Path $Path } $checkpointPath
            (@($checkpoint.TargetStates | ForEach-Object { [string]$_.State }) -join ',') | Should Be 'Unknown,Unknown'
            (Get-KNATOperationProgress -OperationId $id -OperationRoot $script:RuntimeRoot).Status | Should Be 'Failed'
        }

        It 'records Interrupted, not Completed, when the run ends without an outcome for every target' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('HOSTA', 'HOSTB'))
            $id = [guid]::NewGuid()
            $run = & $module {
                param($Targets, $Id, $Root)
                $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 1
                # The plan counts a third target that the run never reaches.
                $plan.TargetCount = 3
                $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null } }
                Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10
            } $targets $id $script:RuntimeRoot
            [string]$run.Operation.Status | Should Be 'Interrupted'
            $run.Operation.CompletedCount | Should Be 2
            $run.Operation.EndTime | Should Not BeNullOrEmpty
            $operation = Get-KNATOperation -OperationId $id -OperationRoot $script:RuntimeRoot
            $operation.Status | Should Be 'Interrupted'
            $operation.SucceededCount | Should Be 2
            $progress = Get-KNATOperationProgress -OperationId $id -OperationRoot $script:RuntimeRoot
            $progress.Status | Should Be 'Failed'
            $progress.Message | Should Be 'Execution was interrupted before completion.'
        }

        It 'records an Interrupted operation when a target result cannot be saved' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('HOSTA', 'HOSTB'))
            $id = [guid]::NewGuid()
            # results.jsonl is a directory, so saving the first target result fails.
            $null = New-Item -ItemType Directory -Path (Join-Path -Path (Join-Path -Path $script:RuntimeRoot -ChildPath $id.ToString('D')) -ChildPath 'results.jsonl') -Force
            # The failure is a .NET exception, which ends only the current statement. Depending on the
            # caller, it either reaches this catch or the scheduler returns its result; the run must be
            # recorded as Interrupted either way.
            $returned = $null
            $caught = $false
            try {
                $returned = & $module {
                    param($Targets, $Id, $Root)
                    $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 1
                    $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null } }
                    Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10
                } $targets $id $script:RuntimeRoot
            }
            catch {
                $caught = $true
            }
            if (-not $caught) {
                [string]$returned.Operation.Status | Should Be 'Interrupted'
            }

            $operation = Get-KNATOperation -OperationId $id -OperationRoot $script:RuntimeRoot
            $operation.Status | Should Be 'Interrupted'
            $operation.SucceededCount | Should Be 0
        }

        It 'returns Interrupted, not Completed, when an error cuts the run short outside a try block' {
            $id = [guid]::NewGuid()
            # The worker reports an error category that New-KNATErrorRecord rejects. That parameter
            # binding error ends only the current statement, so in a session with no enclosing try
            # PowerShell continues after the scheduler's try block and returns its result.
            $childScript = @'
param($Manifest, $Root, $Id)
$module = Import-Module $Manifest -Force -PassThru
$run = & $module {
    param($Id, $Root)
    $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets @(Resolve-KNATTarget @('HOSTA', 'HOSTB')) -OperationId $Id -ThrottleLimit 1
    $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $false; Status = 'Failed'; ErrorCategory = 'NotARealCategory'; ErrorSummary = 'Synthetic failure.' } }
    Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10
} $Id $Root
[string]$run.Operation.Status
'@
            $child = [powershell]::Create()
            try {
                $null = $child.AddScript($childScript).AddArgument($moduleManifest).AddArgument($script:RuntimeRoot).AddArgument($id)
                $output = @($child.Invoke())
                $hadErrors = $child.HadErrors
            }
            finally {
                $child.Dispose()
            }
            $hadErrors | Should Be $true
            $output.Count | Should Be 1
            [string]$output[0] | Should Be 'Interrupted'
            (Get-KNATOperation -OperationId $id -OperationRoot $script:RuntimeRoot).Status | Should Be 'Interrupted'
        }

        It 'records an Interrupted operation and does not wait long for a blocked worker when the run is stopped' {
            $id = [guid]::NewGuid()
            $operationDirectory = Join-Path -Path $script:RuntimeRoot -ChildPath $id.ToString('D')
            $markerPath = Join-Path -Path $script:RuntimeRoot -ChildPath ($id.ToString('N') + '.started')
            # HOSTB blocks in a .NET wait that a pipeline stop cannot interrupt. The test releases it
            # afterwards; the 30-second fallback only matters if the scheduler waits for it.
            $release = New-Object -TypeName System.Threading.ManualResetEvent -ArgumentList $false
            $childScript = @'
param($Manifest, $Root, $Id, $MarkerPath, $Release)
$module = Import-Module $Manifest -Force -PassThru
& $module {
    param($Id, $Root, $MarkerPath, $Release)
    $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets @(Resolve-KNATTarget @('HOSTA', 'HOSTB', 'HOSTC')) -OperationId $Id -ThrottleLimit 1 -TimeoutSeconds 60
    $worker = {
        param($Target, $Context)
        if ($Target.ComputerName -eq 'HOSTB') {
            [IO.File]::WriteAllText($Context.MarkerPath, 'started')
            $null = $Context.Release.WaitOne(30000)
        }
        [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null }
    }
    Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10 -WorkerContextData @{ MarkerPath = $MarkerPath; Release = $Release }
} $Id $Root $MarkerPath $Release
'@
            $child = [powershell]::Create()
            try {
                $null = $child.AddScript($childScript).AddArgument($moduleManifest).AddArgument($script:RuntimeRoot).AddArgument($id).AddArgument($markerPath).AddArgument($release)
                $null = $child.BeginInvoke()
                $deadline = [datetime]::UtcNow.AddSeconds(60)
                while ([datetime]::UtcNow -lt $deadline -and -not (Test-Path -LiteralPath $markerPath)) {
                    Start-Sleep -Milliseconds 50
                }
                $workerStarted = Test-Path -LiteralPath $markerPath
                $clock = [Diagnostics.Stopwatch]::StartNew()
                $child.Stop()
                $clock.Stop()
            }
            finally {
                $null = $release.Set()
                $child.Dispose()
            }

            $workerStarted | Should Be $true
            # The scheduler waits at most 3 seconds for the blocked worker, then abandons it.
            $clock.Elapsed.TotalSeconds | Should BeLessThan 15
            $operation = Get-KNATOperation -OperationId $id -OperationRoot $script:RuntimeRoot
            $operation.Status | Should Be 'Interrupted'
            $operation.SucceededCount | Should Be 1
            $operation.CompletedCount | Should Be 1
            $checkpoint = & (Get-Module KNAT) { param($Path) Read-KNATExecutionCheckpoint -Path $Path } (Join-Path -Path $operationDirectory -ChildPath 'checkpoint.json')
            (@($checkpoint.TargetStates | ForEach-Object { '{0}={1}' -f $_.ComputerName, $_.State }) -join ',') | Should Be 'HOSTA=Succeeded,HOSTB=Unknown,HOSTC=Unknown'
            (Get-KNATOperationProgress -OperationId $id -OperationRoot $script:RuntimeRoot).Status | Should Be 'Failed'
        }
    }

    Context 'Worker timeouts and retries' {
        It 'does not wait for a timed-out worker that is blocked in a .NET call' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('SLOW01', 'FAST01', 'FAST02', 'FAST03'))
            $id = [guid]::NewGuid()
            # SLOW01 blocks in a .NET wait that stopping the worker cannot interrupt. The test
            # releases it afterwards; the 20-second fallback only matters if the scheduler waits.
            $release = New-Object -TypeName System.Threading.ManualResetEvent -ArgumentList $false
            $clock = [Diagnostics.Stopwatch]::StartNew()
            try {
                $run = & $module {
                    param($Targets, $Id, $Root, $Release)
                    $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 2 -TimeoutSeconds 1
                    $worker = {
                        param($Target, $Context)
                        if ($Target.ComputerName -eq 'SLOW01') { $null = $Context.Release.WaitOne(20000) }
                        [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null }
                    }
                    Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10 -WorkerContextData @{ Release = $Release }
                } $targets $id $script:RuntimeRoot $release
                $clock.Stop()
            }
            finally {
                $null = $release.Set()
            }

            $clock.Elapsed.TotalSeconds | Should BeLessThan 10
            $run.Operation.Status | Should Be 'CompletedWithErrors'
            $run.Operation.TimedOutCount | Should Be 1
            $run.Operation.SucceededCount | Should Be 3
            @($run.Results | Where-Object { $_.Target -eq 'SLOW01' })[0].Status | Should Be 'TimedOut'
            @($run.Results | Where-Object { $_.Status -eq 'Succeeded' }).Count | Should Be 3
        }

        It 'retries a retryable failure without holding up other targets during the retry delay' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('RETRY01', 'WORK01'))
            $id = [guid]::NewGuid()
            $run = & $module {
                param($Targets, $Id, $Root)
                $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 2 -TimeoutSeconds 30
                $worker = {
                    param($Target, $Context)
                    if ($Target.ComputerName -eq 'RETRY01' -and $Context.Attempt -eq 1) {
                        return [pscustomobject]@{ Succeeded = $false; Status = 'Failed'; Retryable = $true; ErrorCategory = 'Connectivity'; ErrorSummary = 'Synthetic retryable failure.' }
                    }
                    if ($Target.ComputerName -eq 'WORK01') { Start-Sleep -Milliseconds 300 }
                    [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null }
                }
                Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 1 -RetryDelayMilliseconds 6000 -PollMilliseconds 10
            } $targets $id $script:RuntimeRoot

            $run.Operation.Status | Should Be 'Completed'
            $run.Operation.SucceededCount | Should Be 2
            $run.AttemptCounts['1'] | Should Be 2
            $run.AttemptCounts['2'] | Should Be 1
            # WORK01 finishes after about 300 ms. Before the fix, the scheduler slept through the
            # 6000 ms retry delay first, so WORK01's recorded duration included that delay.
            @($run.Results | Where-Object { $_.Target -eq 'WORK01' })[0].DurationMs | Should BeLessThan 4000
        }
    }

    Context 'Checkpoint interval' {
        Mock Save-KNATExecutionCheckpoint -ModuleName KNAT {
            [pscustomobject]@{ CheckpointPath = 'checkpoint.json' }
        }

        It 'rewrites the checkpoint every CheckpointInterval completions and at the end' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('CK01', 'CK02', 'CK03', 'CK04', 'CK05'))
            $run = & $module {
                param($Targets, $Root)
                $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -ThrottleLimit 1
                $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null } }
                Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10 -CheckpointInterval 2
            } $targets $script:RuntimeRoot
            $run.Operation.Status | Should Be 'Completed'
            # Initial write, after completions 2 and 4, and the final write.
            Assert-MockCalled Save-KNATExecutionCheckpoint -ModuleName KNAT -Exactly 4 -Scope It
        }

        It 'writes only the initial and final checkpoint for a run shorter than the default interval' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('CK11', 'CK12', 'CK13'))
            $run = & $module {
                param($Targets, $Root)
                $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -ThrottleLimit 1
                $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null } }
                Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10
            } $targets $script:RuntimeRoot
            $run.Operation.Status | Should Be 'Completed'
            Assert-MockCalled Save-KNATExecutionCheckpoint -ModuleName KNAT -Exactly 2 -Scope It
        }
    }

    Context 'Advisory progress writes' {
        Mock Save-KNATProgressEvent -ModuleName KNAT -ParameterFilter { -not [string]::IsNullOrEmpty([string]$ProgressEvent.CurrentTarget) } {
            throw 'Synthetic progress write failure.'
        }

        It 'finishes the run and warns once when per-target progress updates cannot be written' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('PR01', 'PR02', 'PR03'))
            $id = [guid]::NewGuid()
            $state = & $module {
                param($Targets, $Id, $Root)
                $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 1
                $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null } }
                $runWarnings = $null
                $run = Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10 -WarningVariable runWarnings -WarningAction SilentlyContinue
                [pscustomobject]@{ Run = $run; Warnings = @($runWarnings) }
            } $targets $id $script:RuntimeRoot
            $state.Run.Operation.Status | Should Be 'Completed'
            $state.Run.Operation.SucceededCount | Should Be 3
            @($state.Warnings).Count | Should Be 1
            @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:RuntimeRoot).Count | Should Be 3
            Assert-MockCalled Save-KNATProgressEvent -ModuleName KNAT -ParameterFilter { -not [string]::IsNullOrEmpty([string]$ProgressEvent.CurrentTarget) } -Exactly 3 -Scope It
        }
    }

    # Pester 3.4 keeps a mock for the rest of its Context, so the torn-write mock lives in its own.
    Context 'Progress history after a torn progress write' {
        Mock Save-KNATProgressEvent -ModuleName KNAT -ParameterFilter { [string]$ProgressEvent.CurrentTarget -eq 'TW02' } {
            # An append cut short: part of a record and no line break, then the write fails.
            $historyPath = Join-Path -Path (Join-Path -Path $OperationRoot -ChildPath $ProgressEvent.OperationId.ToString('D')) -ChildPath 'progress.jsonl'
            [IO.File]::AppendAllText($historyPath, '{"SchemaVersion":"1.0","OperationId":"', (New-Object -TypeName Text.UTF8Encoding -ArgumentList $false))
            throw 'Synthetic torn progress write.'
        }

        It 'still reads every later progress record of the run, with one warning for the damaged line' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('TW01', 'TW02', 'TW03'))
            $id = [guid]::NewGuid()
            $null = & $module {
                param($Targets, $Id, $Root)
                $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 1
                $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null } }
                Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10 -WarningAction SilentlyContinue
            } $targets $id $script:RuntimeRoot

            $historyWarnings = $null
            $history = @(Get-KNATOperationProgress -OperationId $id -OperationRoot $script:RuntimeRoot -History -WarningVariable historyWarnings -WarningAction SilentlyContinue)
            $perTarget = @($history | Where-Object { -not [string]::IsNullOrEmpty([string]$_.CurrentTarget) })
            (@($perTarget | ForEach-Object { $_.CurrentTarget }) -join ',') | Should Be 'TW01,TW03'
            $history[-1].Status | Should Be 'Completed'
            @($historyWarnings).Count | Should Be 1
            @($historyWarnings)[0].Message | Should Match 'Skipped 1 damaged progress record\(s\) .* first at line 3\.'
            Assert-MockCalled Save-KNATProgressEvent -ModuleName KNAT -ParameterFilter { [string]$ProgressEvent.CurrentTarget -eq 'TW02' } -Exactly 1 -Scope It
        }
    }

    Context 'Batch progress' {
        It 'reports the batch of each completed target while the run is in progress' {
            $module = Get-Module KNAT
            $targets = @(Resolve-KNATTarget @('BT01', 'BT02', 'BT03'))
            $id = [guid]::NewGuid()
            $null = & $module {
                param($Targets, $Id, $Root)
                $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id -ThrottleLimit 1 -BatchSize 1
                $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null } }
                Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10
            } $targets $id $script:RuntimeRoot
            $history = @(Get-KNATOperationProgress -OperationId $id -OperationRoot $script:RuntimeRoot -History)
            $perTarget = @($history | Where-Object { -not [string]::IsNullOrEmpty([string]$_.CurrentTarget) })
            (@($perTarget | ForEach-Object { '{0}:{1}/{2}' -f $_.CurrentTarget, $_.CurrentBatch, $_.BatchCount }) -join ',') | Should Be 'BT01:1/3,BT02:2/3,BT03:3/3'
            $history[0].CurrentBatch | Should Be 0
            $history[-1].Status | Should Be 'Completed'
        }
    }
}
