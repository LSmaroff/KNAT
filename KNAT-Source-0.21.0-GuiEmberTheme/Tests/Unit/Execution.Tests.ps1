#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
Describe 'KNAT execution-plan foundation' {
    BeforeAll {
        Import-Module $moduleManifest -Force
        $script:ExecutionRoot = Join-Path ([IO.Path]::GetTempPath()) ('KNAT-Pester-Execution-' + [guid]::NewGuid().ToString('N'))
    }
    AfterAll {
        Remove-Module KNAT -Force -ErrorAction SilentlyContinue
        if (Test-Path $script:ExecutionRoot) { Remove-Item $script:ExecutionRoot -Recurse -Force }
    }
    It 'creates batches and stores a checkpoint' {
        $module = Get-Module KNAT
        $targets = @(Resolve-KNATTarget @('TEST-A', 'TEST-B', 'test-a'))
        $state = & $module {
            param($Targets, $Root)
            $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets $Targets -BatchSize 1
            $write = Save-KNATExecutionCheckpoint -ExecutionPlan $plan -OperationRoot $Root
            $loaded = Read-KNATExecutionCheckpoint -Path $write.CheckpointPath
            [pscustomobject]@{ Plan = $plan; Loaded = $loaded }
        } $targets $script:ExecutionRoot
        $state.Plan.EligibleCount | Should Be 2
        $state.Plan.Batches.Count | Should Be 2
        $state.Loaded.TargetStates.Count | Should Be 3
    }
}
