#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
Describe 'KNAT target services' {
    BeforeAll { Import-Module $moduleManifest -Force }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }
    It 'retains invalid and duplicate inputs' {
        $targets = @(Resolve-KNATTarget @('TEST-A', 'test-a', 'bad/name'))
        $targets.Count | Should Be 3
        $targets[1].IsDuplicate | Should Be $true
        $targets[1].EligibleForExecution | Should Be $false
        $targets[2].ValidationStatus | Should Be 'Invalid'
    }
    It 'does no network work at ProbeLevel None' {
        $result = @(Test-KNATTarget 'TEST-A' -ProbeLevel None)[0]
        $result.State | Should Be 'NotTested'
        @($result.Capabilities | Where-Object State -ne 'NotTested').Count | Should Be 0
    }
}
