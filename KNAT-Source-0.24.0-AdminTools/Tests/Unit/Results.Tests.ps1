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

    Context 'Operation times' {
        It 'accepts an EndTime in the hour that repeats when daylight saving time ends' {
            # Find a UTC instant just before local clocks go back an hour.
            $fallBack = $null
            $scanStart = New-Object -TypeName DateTime -ArgumentList @(2026, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
            for ($step = 0; $step -lt (366 * 48); $step++) {
                $candidate = $scanStart.AddMinutes(30 * $step)
                if ($candidate.AddMinutes(30).ToLocalTime() -lt $candidate.ToLocalTime()) {
                    $fallBack = $candidate
                    break
                }
            }
            if ($null -eq $fallBack) {
                Set-TestInconclusive -Message 'The local time zone has no daylight-saving fall-back in 2026.'
                return
            }
            # The run ends 30 real minutes after it starts, but its local wall-clock end is earlier.
            $start = $fallBack.ToLocalTime()
            $end = $fallBack.AddMinutes(30).ToLocalTime()
            ($end -lt $start) | Should Be $true

            $operation = & $script:Module {
                param($Start, $End)
                New-KNATOperation -FunctionName 'Get-TestData' -Category 'Test' -ReadOnly -TargetCount 1 -StartTime $Start -EndTime $End
            } $start $end

            $operation.Duration.TotalMinutes | Should Be 30
            $operation.EndTime.ToUniversalTime() | Should Be $fallBack.AddMinutes(30)
        }

        It 'measures Duration on the UTC timeline when StartTime and EndTime differ in kind' {
            $start = New-Object -TypeName DateTime -ArgumentList @(2026, 6, 1, 12, 0, 0, [DateTimeKind]::Utc)
            $end = $start.AddSeconds(90).ToLocalTime()
            $operation = & $script:Module {
                param($Start, $End)
                New-KNATOperation -FunctionName 'Get-TestData' -Category 'Test' -ReadOnly -TargetCount 1 -StartTime $Start -EndTime $End
            } $start $end

            $operation.Duration.TotalSeconds | Should Be 90
        }

        It 'records the Duration of an ordinary run' {
            $start = [datetime]::Now
            $operation = & $script:Module {
                param($Start)
                New-KNATOperation -FunctionName 'Get-TestData' -Category 'Test' -ReadOnly -TargetCount 1 -StartTime $Start -EndTime $Start.AddSeconds(45)
            } $start

            $operation.Duration.TotalSeconds | Should Be 45
        }

        It 'still rejects an EndTime that is earlier than StartTime' {
            $start = [datetime]::Now
            {
                & $script:Module {
                    param($Start)
                    New-KNATOperation -FunctionName 'Get-TestData' -Category 'Test' -ReadOnly -TargetCount 1 -StartTime $Start -EndTime $Start.AddMinutes(-5)
                } $start
            } | Should Throw 'EndTime cannot be earlier than StartTime.'
        }
    }
}
