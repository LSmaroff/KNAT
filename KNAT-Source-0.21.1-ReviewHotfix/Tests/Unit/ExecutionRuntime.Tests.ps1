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
        if (Test-Path $script:RuntimeRoot) { Remove-Item $script:RuntimeRoot -Recurse -Force }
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
        @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:RuntimeRoot).Count | Should Be 2
        (Get-KNATOperationProgress -OperationId $id -OperationRoot $script:RuntimeRoot).PercentComplete | Should Be 100
    }
    It 'stores a cancellation request' {
        $module = Get-Module KNAT
        $targets = @(Resolve-KNATTarget 'CANCEL-TEST')
        $id = [guid]::NewGuid()
        & $module { param($Targets,$Id,$Root) $plan=New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -OperationId $Id; $null=Save-KNATExecutionCheckpoint -ExecutionPlan $plan -OperationRoot $Root } $targets $id $script:RuntimeRoot
        (Stop-KNATOperation -OperationId $id -OperationRoot $script:RuntimeRoot -Confirm:$false).Requested | Should Be $true
    }
}
