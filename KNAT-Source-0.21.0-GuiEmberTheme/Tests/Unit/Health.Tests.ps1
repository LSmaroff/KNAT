#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
Describe 'KNAT endpoint health assessment and reporting' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $expectedHealthModuleVersion = [version](Import-PowerShellDataFile -LiteralPath $moduleManifest).ModuleVersion
        $script:HealthModule = Import-Module -Name $moduleManifest -Force -PassThru -ErrorAction Stop
        if ([version]$script:HealthModule.Version -ne $expectedHealthModuleVersion) {
            throw "The health unit suite imported KNAT $($script:HealthModule.Version) instead of $expectedHealthModuleVersion from the manifest."
        }
    }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    It 'classifies critically low system-drive space' {
        $result = & $script:HealthModule {
            $os = [pscustomobject]@{ SystemDrive='C:' }
            $hardware = [pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=4.5 }) }
            $restart = [pscustomobject]@{ State='NotPending'; IsPending=$false }
            New-KNATEndpointHealthData -ComputerName 'PC01' -OperatingSystemData $os -HardwareData $hardware -PendingRestartData $restart
        }
        $result.PSObject.TypeNames[0] | Should Be 'KNAT.EndpointHealth'
        $result.State | Should Be 'Critical'
    }

    It 'classifies complete evidence without findings as healthy' {
        $result = & $script:HealthModule {
            New-KNATEndpointHealthData -ComputerName 'PC01' `
                -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=60 }) }) `
                -PendingRestartData ([pscustomobject]@{ State='NotPending'; IsPending=$false })
        }
        $result.State | Should Be 'Healthy'
        $result.CollectionCoverage | Should Be 'Complete'
    }

    It 'reports an absent ConfigMgr client without treating it as a collection failure' {
        $result = & $script:HealthModule { New-KNATConfigMgrClientHealthData -ComputerName 'PC01' }
        $result.PSObject.TypeNames[0] | Should Be 'KNAT.ConfigMgrClientHealth'
        $result.State | Should Be 'NotInstalled'
        $unknown = & $script:HealthModule {
            New-KNATConfigMgrClientHealthData -ComputerName 'PC01' -CollectionWarnings @('Collection failed.')
        }
        $unknown.State | Should Be 'Unknown'
    }

    It 'flags a stopped ConfigMgr client service' {
        $result = & $script:HealthModule {
            New-KNATConfigMgrClientHealthData -ComputerName 'PC01' `
                -Service ([pscustomobject]@{ State='Stopped'; StartMode='Auto' }) -ClientVersion '5.00.0000.0000'
        }
        $result.State | Should Be 'Warning'
        @($result.Findings | Where-Object Code -eq 'ServiceNotRunning').Count | Should Be 1
    }

    It 'omits Tanium server names by default' {
        $result = & $script:HealthModule {
            New-KNATTaniumClientHealthData -ComputerName 'PC01' `
                -Service ([pscustomobject]@{ State='Running'; StartMode='Auto' }) `
                -ClientVersion '7.5.0' -ServerNames @('tanium.example.mil')
        }
        $result.State | Should Be 'Healthy'
        @($result.ServerNames).Count | Should Be 0
    }

    It 'includes Tanium server names only when explicitly selected' {
        $result = & $script:HealthModule {
            New-KNATTaniumClientHealthData -ComputerName 'PC01' `
                -Service ([pscustomobject]@{ State='Running'; StartMode='Auto' }) `
                -ClientVersion '7.5.0' -ServerNames @('tanium.example.mil') -IncludeServerNames $true
        }
        $result.ServerNamesIncluded | Should Be $true
        @($result.ServerNames).Count | Should Be 1
    }

    It 'does not claim Windows Update applicability or compliance' {
        $result = & $script:HealthModule {
            New-KNATWindowsUpdateStatusData -ComputerName 'PC01' `
                -Service ([pscustomobject]@{ State='Running'; StartMode='Manual' }) `
                -UpdateServer 'https://wsus.example.mil' -NoAutoUpdate 0 `
                -PendingRestartData ([pscustomobject]@{ IsPending=$false })
        }
        $result.PSObject.TypeNames[0] | Should Be 'KNAT.WindowsUpdateStatus'
        $result.UpdateSource | Should Be 'ManagedWSUS'
        $result.ApplicableUpdatesEvaluated | Should Be $false
        $result.ComplianceEvaluated | Should Be $false
        $result.ScanInitiated | Should Be $false
        ($null -eq $result.LatestInstalledHotFix) | Should Be $true
        @($result.InstalledHotFixes).Count | Should Be 0
    }


    It 'classifies running endpoint-security agent evidence as healthy without exposing management servers' {
        $result = & $script:HealthModule {
            New-KNATEndpointSecurityHealthData -ComputerName 'PC01' `
                -Service ([pscustomobject]@{ State='Running'; StartMode='Auto' }) `
                -AgentVersion '5.7.0' -EndpointAvVersion '10.7.0' `
                -ManagementServerNames @('epo.example.mil')
        }
        $result.PSObject.TypeNames[0] | Should Be 'KNAT.EndpointSecurityHealth'
        $result.State | Should Be 'Healthy'
        @($result.ManagementServerNames).Count | Should Be 0
        $result.ComplianceEvaluated | Should Be $false
        $result.ScanInitiated | Should Be $false
    }

    It 'includes endpoint-security management servers only when explicitly selected' {
        $result = & $script:HealthModule {
            New-KNATEndpointSecurityHealthData -ComputerName 'PC01' `
                -Service ([pscustomobject]@{ State='Running'; StartMode='Auto' }) `
                -AgentVersion '5.7.0' -ManagementServerNames @('epo.example.mil') `
                -IncludeManagementServerNames $true
        }
        $result.ManagementServerNamesIncluded | Should Be $true
        @($result.ManagementServerNames).Count | Should Be 1
    }

    It 'returns typed Windows baseline evidence without claiming compliance' {
        $result = & $script:HealthModule {
            New-KNATWindowsBaselineData -ComputerName 'PC01' `
                -OperatingSystemData ([pscustomobject]@{ ProductName='Windows 11'; DisplayVersion='24H2'; FullBuild='26100.1000'; Architecture='64-bit'; LastBoot=[datetime]::Now }) `
                -HardwareData ([pscustomobject]@{ Manufacturer='Contoso'; Model='Model X'; SerialNumber='ABC'; BIOSVersion='1.2.3' }) `
                -OemModel 'SDC 26-01' -OemManufacturer 'Enterprise'
        }
        $result.PSObject.TypeNames[0] | Should Be 'KNAT.WindowsBaseline'
        $result.EvidenceStatus | Should Be 'Complete'
        $result.StandardDesktopConfigurationVersion | Should Be 'SDC 26-01'
        $result.ComplianceEvaluated | Should Be $false
    }

    It 'aggregates component findings into a critical health assessment' {
        $result = & $script:HealthModule {
            $endpoint = New-KNATEndpointHealthData -ComputerName 'PC01' `
                -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=4 }) }) `
                -PendingRestartData ([pscustomobject]@{ State='Pending'; IsPending=$true })
            $configMgr = New-KNATConfigMgrClientHealthData -ComputerName 'PC01'
            $tanium = New-KNATTaniumClientHealthData -ComputerName 'PC01'
            $update = New-KNATWindowsUpdateStatusData -ComputerName 'PC01' `
                -Service ([pscustomobject]@{ State='Running'; StartMode='Manual' })
            $security = New-KNATEndpointSecurityHealthData -ComputerName 'PC01'
            $baseline = New-KNATWindowsBaselineData -ComputerName 'PC01' `
                -OperatingSystemData ([pscustomobject]@{ ProductName='Windows' }) `
                -HardwareData ([pscustomobject]@{ Manufacturer='Contoso' }) -OemModel 'SDC'
            New-KNATHealthAssessmentData -ComputerName 'PC01' -EndpointHealth $endpoint `
                -ConfigMgrHealth $configMgr -TaniumHealth $tanium -WindowsUpdateStatus $update `
                -EndpointSecurityHealth $security -WindowsBaseline $baseline
        }
        $result.PSObject.TypeNames[0] | Should Be 'KNAT.HealthAssessment'
        $result.OverallState | Should Be 'Critical'
        $result.AvailableComponentCount | Should Be 6
        @($result.Findings | Where-Object Component -eq 'EndpointHealth').Count | Should BeGreaterThan 0
        $result.ComplianceEvaluated | Should Be $false
        $result.RemediationAttempted | Should Be $false
    }

    It 'exports a flattened local CSV health report' {
        $assessment = & $script:HealthModule {
            New-KNATHealthAssessmentData -ComputerName 'PC01' `
                -WindowsBaseline (New-KNATWindowsBaselineData -ComputerName 'PC01' -OemModel 'SDC 26-01')
        }
        $path = Join-Path -Path $TestDrive -ChildPath 'health.csv'
        $csvWarnings = @()
        $artifact = $assessment | Export-KNATHealthReport -Path $path -Format Csv -WarningVariable csvWarnings
        @($csvWarnings).Count | Should Be 0
        $artifact.PSObject.TypeNames[0] | Should Be 'KNAT.HealthReportArtifact'
        $artifact.RecordCount | Should Be 1
        Test-Path -LiteralPath $path | Should Be $true
        (Get-Content -LiteralPath $path -Raw) -match 'StandardDesktopConfiguration' | Should Be $true
    }

    It 'rejects network health-report output paths' {
        $assessment = & $script:HealthModule { New-KNATHealthAssessmentData -ComputerName 'PC01' }
        $uncPath = '\\server\share\health.json'
        ([int][char]$uncPath[0]) | Should Be 92
        ([int][char]$uncPath[1]) | Should Be 92

        $prohibitedPaths = @(
            $uncPath
            '//server/share/health.json'
            'https://server.example/health.json'
            'FileSystem::C:\Temp\health.json'
        )
        foreach ($prohibitedPath in $prohibitedPaths) {
            $rejected = $false
            $exceptionMessage = $null
            try {
                $null = & $script:HealthModule {
                    param($InputAssessment, $OutputPath)
                    $InputAssessment | Export-KNATHealthReport -Path $OutputPath -Format Json -ErrorAction Stop
                } $assessment $prohibitedPath
            }
            catch {
                $rejected = $true
                $exceptionMessage = $_.Exception.Message
            }
            $rejected | Should Be $true
            $exceptionMessage | Should Match 'local file-system path'
        }
    }

    It 'exports only the eight approved health commands through Blocks 45 through 52' {
        $names = @(Get-Command -Module KNAT | Select-Object -ExpandProperty Name)
        $names -contains 'Get-KNATEndpointHealth' | Should Be $true
        $names -contains 'Get-KNATConfigMgrClientHealth' | Should Be $true
        $names -contains 'Get-KNATTaniumClientHealth' | Should Be $true
        $names -contains 'Get-KNATWindowsUpdateStatus' | Should Be $true
        $names -contains 'Get-KNATEndpointSecurityHealth' | Should Be $true
        $names -contains 'Get-KNATWindowsBaseline' | Should Be $true
        $names -contains 'Get-KNATHealthAssessment' | Should Be $true
        $names -contains 'Export-KNATHealthReport' | Should Be $true
        $names -contains 'New-KNATEndpointHealthData' | Should Be $false
        $names -contains 'ConvertTo-KNATHealthReportRow' | Should Be $false
    }
}
