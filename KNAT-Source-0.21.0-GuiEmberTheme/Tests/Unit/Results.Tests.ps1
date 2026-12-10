#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT result factories' {
    BeforeAll {
        $script:Module = Import-Module -Name $moduleManifest -Force -PassThru
    }

    AfterAll {
        Remove-Module -Name $script:Module.Name -Force -ErrorAction SilentlyContinue
    }

    It 'creates a typed read-only operation record' {
        $operation = & $script:Module {
            New-KNATOperation `
                -FunctionName 'Get-TestData' `
                -Category 'Test' `
                -ReadOnly `
                -TargetCount 1
        }

        $operation.PSObject.TypeNames[0] | Should Be 'KNAT.Operation'
        $operation.OperationId | Should Not Be ([guid]::Empty)
        $operation.ReadOnly | Should Be $true
        $operation.StateChanging | Should Be $false
    }

    It 'rejects inconsistent operation counts' {
        $rejected = $false
        try {
            $null = & $script:Module {
                New-KNATOperation `
                    -FunctionName 'Get-TestData' `
                    -Category 'Test' `
                    -ReadOnly `
                    -TargetCount 1 `
                    -CompletedCount 2
            }
        }
        catch {
            $rejected = $true
        }
        $rejected | Should Be $true
    }

    It 'preserves native target-result data' {
        $operationId = [guid]::NewGuid()
        $date = [datetime]::UtcNow
        $data = [pscustomobject]@{
            Count  = [int]5
            When   = $date
            Values = [int[]]@(2, 4, 6)
        }

        $result = & $script:Module {
            param($Id, $InputData)
            New-KNATTargetResult `
                -OperationId $Id `
                -FunctionName 'Get-TestData' `
                -Target 'TEST-PC' `
                -ReadOnly `
                -Succeeded $true `
                -Status 'Succeeded' `
                -Data $InputData
        } $operationId $data

        $result.PSObject.TypeNames[0] | Should Be 'KNAT.TargetResult'
        $result.Data.Count | Should BeOfType [int]
        $result.Data.When | Should BeOfType [datetime]
        ($result.Data.Values -is [int[]]) | Should Be $true
    }

    It 'normalizes a PowerShell error record' {
        $errorRecord = $null
        try {
            throw 'Synthetic test error.'
        }
        catch {
            $errorRecord = $_
        }

        $normalized = & $script:Module {
            param($Record)
            New-KNATErrorRecord `
                -InputErrorRecord $Record `
                -Category 'InternalError'
        } $errorRecord

        $normalized.PSObject.TypeNames[0] | Should Be 'KNAT.ErrorRecord'
        $normalized.Category | Should Be 'InternalError'
        $normalized.ExceptionType | Should Not BeNullOrEmpty
        $normalized.FullyQualifiedErrorId | Should Not BeNullOrEmpty
    }

    It 'does not export private factories' {
        Get-Command -Name New-KNATOperation -ErrorAction SilentlyContinue |
            Should BeNullOrEmpty
    }
}
