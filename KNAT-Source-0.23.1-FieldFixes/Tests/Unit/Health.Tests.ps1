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
        (Import-Csv -LiteralPath $path).StandardDesktopConfiguration | Should Be 'SDC 26-01'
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

    Context 'health report rows for single-component results' {
        It 'fills the own columns of each single-component result in a CSV report' {
            $results = & $script:HealthModule {
                $operationId = [guid]::NewGuid()
                $newResult = {
                    param([string]$FunctionName, [object]$Data)
                    New-KNATTargetResult -OperationId $operationId -FunctionName $FunctionName -Target 'PC01' `
                        -ReadOnly -Succeeded $true -Status 'Succeeded' -Data $Data
                }
                $restartPending = [pscustomobject]@{ State='Pending'; IsPending=$true }
                $endpoint = New-KNATEndpointHealthData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                    -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=4 }) }) `
                    -PendingRestartData $restartPending
                $configMgr = New-KNATConfigMgrClientHealthData -ComputerName 'PC01' `
                    -Service ([pscustomobject]@{ State='Stopped'; StartMode='Auto' }) -ClientVersion '5.00.9128.1000'
                $tanium = New-KNATTaniumClientHealthData -ComputerName 'PC01' `
                    -Service ([pscustomobject]@{ State='Running'; StartMode='Auto' }) -ClientVersion '7.5.0' `
                    -ServerNames @('tanium.example.mil') -IncludeServerNames $true
                $update = New-KNATWindowsUpdateStatusData -ComputerName 'PC01' `
                    -Service ([pscustomobject]@{ State='Running'; StartMode='Manual' }) `
                    -HotFixes @([pscustomobject]@{ HotFixId='KB5000001'; InstalledOn=[datetime]'2026-11-10' }) `
                    -PendingRestartData $restartPending
                $security = New-KNATEndpointSecurityHealthData -ComputerName 'PC01' `
                    -Service ([pscustomobject]@{ State='Running'; StartMode='Auto' }) -AgentVersion '5.7.0' `
                    -EndpointAvVersion '10.7.0' -ManagementServerNames @('epo.example.mil') -IncludeManagementServerNames $true
                $baseline = New-KNATWindowsBaselineData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ ProductName='Windows 11 Enterprise'; DisplayVersion='24H2'; FullBuild='26100.1000' }) `
                    -HardwareData ([pscustomobject]@{ Manufacturer='Contoso'; Model='Model X' }) -OemModel 'SDC 26-01'
                @(
                    (& $newResult 'Get-KNATEndpointHealth' $endpoint)
                    (& $newResult 'Get-KNATConfigMgrClientHealth' $configMgr)
                    (& $newResult 'Get-KNATTaniumClientHealth' $tanium)
                    (& $newResult 'Get-KNATWindowsUpdateStatus' $update)
                    (& $newResult 'Get-KNATEndpointSecurityHealth' $security)
                    (& $newResult 'Get-KNATWindowsBaseline' $baseline)
                )
            }
            $path = Join-Path -Path $TestDrive -ChildPath 'components.csv'
            $null = $results | Export-KNATHealthReport -Path $path -Format Csv
            $rows = @(Import-Csv -LiteralPath $path)
            $rows.Count | Should Be 6
            $rows[0].ComputerName | Should Be 'PC01'
            $rows[0].EndpointState | Should Be 'Critical'
            $rows[0].SystemDriveFreePercent | Should Be '4'
            $rows[0].PendingRestartState | Should Be 'Pending'
            $rows[0].FindingCount | Should Be '2'
            $rows[0].OverallState | Should Be ''
            $rows[0].ConfigMgrState | Should Be ''
            $rows[1].ConfigMgrState | Should Be 'Warning'
            $rows[1].ConfigMgrVersion | Should Be '5.00.9128.1000'
            $rows[2].TaniumState | Should Be 'Healthy'
            $rows[2].TaniumVersion | Should Be '7.5.0'
            $rows[3].WindowsUpdateState | Should Be 'AttentionRequired'
            $rows[3].LatestHotFixId | Should Be 'KB5000001'
            $rows[3].AssessedAt | Should Not BeNullOrEmpty
            $rows[4].EndpointSecurityState | Should Be 'Healthy'
            $rows[4].EndpointSecurityAgentVersion | Should Be '5.7.0'
            $rows[4].EndpointAvVersion | Should Be '10.7.0'
            $rows[5].WindowsProductName | Should Be 'Windows 11 Enterprise'
            $rows[5].WindowsFullBuild | Should Be '26100.1000'
            $rows[5].StandardDesktopConfiguration | Should Be 'SDC 26-01'
            $rows[5].Model | Should Be 'Model X'
            $rows[5].FindingCount | Should Be '0'
            $rows[5].AssessedAt | Should Not BeNullOrEmpty
            $rows[5].EndpointState | Should Be ''
            (Get-Content -LiteralPath $path -Raw) -match 'example\.mil' | Should Be $false
        }

        It 'maps component results read back from storage or a serializer, and raw component data' {
            $rows = & $script:HealthModule {
                $endpoint = New-KNATEndpointHealthData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                    -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=4 }) }) `
                    -PendingRestartData ([pscustomobject]@{ State='NotPending'; IsPending=$false })
                $result = New-KNATTargetResult -OperationId ([guid]::NewGuid()) -FunctionName 'Get-KNATEndpointHealth' `
                    -Target 'PC01' -ReadOnly -Succeeded $true -Status 'Succeeded' -Data $endpoint
                $stored = $result | ConvertTo-Json -Depth 8 | ConvertFrom-Json
                $serialized = [System.Management.Automation.PSSerializer]::Deserialize(
                    [System.Management.Automation.PSSerializer]::Serialize($endpoint))
                @(
                    (ConvertTo-KNATHealthReportRow -InputObject $stored)
                    (ConvertTo-KNATHealthReportRow -InputObject $serialized)
                    (ConvertTo-KNATHealthReportRow -InputObject $endpoint)
                )
            }
            foreach ($row in $rows) {
                $row.ComputerName | Should Be 'PC01'
                $row.EndpointState | Should Be 'Critical'
                $row.FindingCount | Should Be 1
                ($null -eq $row.OverallState) | Should Be $true
            }
        }

        It 'counts missing findings and warnings as zero for skipped, cancelled, and baseline rows' {
            $rows = & $script:HealthModule {
                $operationId = [guid]::NewGuid()
                $skipped = New-KNATTargetResult -OperationId $operationId -FunctionName 'Get-KNATHealthAssessment' `
                    -Target 'bad*one' -ReadOnly -Status 'SkippedInvalidTarget' `
                    -Data ([pscustomobject]@{ ValidationMessage='Target contains an unsupported character.'; DuplicateOfIndex=$null })
                $cancelled = New-KNATTargetResult -OperationId $operationId -FunctionName 'Get-KNATHealthAssessment' `
                    -Target 'PC02' -ReadOnly -Status 'Cancelled' -Data ([pscustomobject]@{ AttemptCount=0 })
                $baseline = New-KNATTargetResult -OperationId $operationId -FunctionName 'Get-KNATWindowsBaseline' `
                    -Target 'PC03' -ReadOnly -Succeeded $true -Status 'Succeeded' `
                    -Data (New-KNATWindowsBaselineData -ComputerName 'PC03' -OemModel 'SDC 26-01')
                @($skipped, $cancelled, $baseline) | ForEach-Object { ConvertTo-KNATHealthReportRow -InputObject $_ }
            }
            $rows[0].ComputerName | Should Be 'bad*one'
            $rows[0].FindingCount | Should Be 0
            $rows[0].CollectionWarningCount | Should Be 0
            $rows[1].ComputerName | Should Be 'PC02'
            $rows[1].FindingCount | Should Be 0
            $rows[1].CollectionWarningCount | Should Be 0
            $rows[2].ComputerName | Should Be 'PC03'
            $rows[2].FindingCount | Should Be 0
            $rows[2].StandardDesktopConfiguration | Should Be 'SDC 26-01'
        }

        It 'keeps the target name of skipped results and accepts raw component data in JSON reports' {
            $items = & $script:HealthModule {
                $skipped = New-KNATTargetResult -OperationId ([guid]::NewGuid()) -FunctionName 'Get-KNATHealthAssessment' `
                    -Target 'bad*one' -ReadOnly -Status 'SkippedInvalidTarget' `
                    -Data ([pscustomobject]@{ ValidationMessage='Target contains an unsupported character.'; DuplicateOfIndex=$null })
                $raw = New-KNATWindowsUpdateStatusData -ComputerName 'PC02' `
                    -Service ([pscustomobject]@{ State='Running'; StartMode='Manual' }) `
                    -PendingRestartData ([pscustomobject]@{ State='NotPending'; IsPending=$false })
                @($skipped, $raw)
            }
            $path = Join-Path -Path $TestDrive -ChildPath 'records.json'
            $null = $items | Export-KNATHealthReport -Path $path -Format Json
            $document = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
            $document.RecordCount | Should Be 2
            $document.Records[0].ComputerName | Should Be 'bad*one'
            $document.Records[0].Status | Should Be 'SkippedInvalidTarget'
            $document.Records[1].ComputerName | Should Be 'PC02'
            $document.Records[1].Assessment.OperationalState | Should Be 'Available'
        }
    }

    Context 'CSV formula neutralisation' {
        It 'prefixes endpoint text that a spreadsheet would evaluate and leaves other values unchanged' {
            $assessment = & $script:HealthModule {
                $running = [pscustomobject]@{ State='Running'; StartMode='Auto' }
                $endpoint = New-KNATEndpointHealthData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                    -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=60 }) }) `
                    -PendingRestartData ([pscustomobject]@{ State='NotPending'; IsPending=$false })
                $configMgr = New-KNATConfigMgrClientHealthData -ComputerName 'PC01' -Service $running -ClientVersion '-2+3'
                $tanium = New-KNATTaniumClientHealthData -ComputerName 'PC01' -Service $running -ClientVersion '@SUM(A1)'
                $baseline = New-KNATWindowsBaselineData -ComputerName 'PC01' -OemModel '=1+1'
                New-KNATHealthAssessmentData -ComputerName 'PC01' -EndpointHealth $endpoint `
                    -ConfigMgrHealth $configMgr -TaniumHealth $tanium -WindowsBaseline $baseline
            }
            $csvPath = Join-Path -Path $TestDrive -ChildPath 'formula.csv'
            $null = $assessment | Export-KNATHealthReport -Path $csvPath -Format Csv
            $row = @(Import-Csv -LiteralPath $csvPath)[0]
            $row.StandardDesktopConfiguration | Should BeExactly "'=1+1"
            $row.ConfigMgrVersion | Should BeExactly "'-2+3"
            $row.TaniumVersion | Should BeExactly "'@SUM(A1)"
            $row.ComputerName | Should BeExactly 'PC01'
            $row.EndpointState | Should BeExactly 'Healthy'
            $row.SystemDriveFreePercent | Should BeExactly '60'
            $row.FindingCount | Should BeExactly '0'

            $jsonPath = Join-Path -Path $TestDrive -ChildPath 'formula.json'
            $null = $assessment | Export-KNATHealthReport -Path $jsonPath -Format Json
            $document = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json
            $document.Records[0].Assessment.WindowsBaseline.StandardDesktopConfigurationVersion | Should BeExactly '=1+1'
        }
    }

    Context 'local health report paths' {
        $getFreeDriveLetter = {
            foreach ($candidate in @('Q','R','S','T','U','V','W','X','Y','Z','P','O','N','M','L','K','J')) {
                $driveInfo = New-Object -TypeName IO.DriveInfo -ArgumentList ('{0}:\' -f $candidate)
                if ($driveInfo.DriveType -eq [IO.DriveType]::NoRootDirectory -and
                    $null -eq (Get-PSDrive -Name $candidate -ErrorAction SilentlyContinue)) {
                    return $candidate
                }
            }
            return $null
        }

        It 'writes through a session-only drive to the local folder it maps to' {
            $letter = & $getFreeDriveLetter
            $letter | Should Not BeNullOrEmpty
            $mappedRoot = Join-Path -Path $TestDrive -ChildPath 'mapped-root'
            $null = New-Item -Path $mappedRoot -ItemType Directory -Force
            $assessment = & $script:HealthModule { New-KNATHealthAssessmentData -ComputerName 'PC01' }
            $null = New-PSDrive -Name $letter -PSProvider FileSystem -Root $mappedRoot -Scope Global
            try {
                $artifact = $assessment | Export-KNATHealthReport -Path ('{0}:\created\health.json' -f $letter) -CreateDirectory
            }
            finally {
                Remove-PSDrive -Name $letter -Scope Global -Force -ErrorAction SilentlyContinue
            }
            $expectedPath = Join-Path -Path $mappedRoot -ChildPath 'created\health.json'
            $artifact.Path | Should Be $expectedPath
            Test-Path -LiteralPath $expectedPath -PathType Leaf | Should Be $true
        }

        It 'rejects a drive letter that neither Windows nor PowerShell knows' {
            $letter = & $getFreeDriveLetter
            $letter | Should Not BeNullOrEmpty
            $assessment = & $script:HealthModule { New-KNATHealthAssessmentData -ComputerName 'PC01' }
            $message = $null
            try {
                $null = $assessment | Export-KNATHealthReport -Path ('{0}:\created\health.json' -f $letter) -CreateDirectory -ErrorAction Stop
            }
            catch { $message = $_.Exception.Message }
            $message | Should Match 'could not be validated as local'
        }

        It 'keeps the missing-folder, existing-report, and read-only replacement rules' {
            $assessment = & $script:HealthModule { New-KNATHealthAssessmentData -ComputerName 'PC01' }
            $folder = Join-Path -Path $TestDrive -ChildPath 'report-rules'
            $path = Join-Path -Path $folder -ChildPath 'health.json'
            $message = $null
            try { $null = $assessment | Export-KNATHealthReport -Path $path -ErrorAction Stop }
            catch { $message = $_.Exception.Message }
            $message | Should Match 'report directory does not exist'
            Test-Path -LiteralPath $folder | Should Be $false

            $null = $assessment | Export-KNATHealthReport -Path $path -CreateDirectory
            [IO.File]::SetAttributes($path, [IO.FileAttributes]::ReadOnly)
            $message = $null
            try { $null = $assessment | Export-KNATHealthReport -Path $path -ErrorAction Stop }
            catch { $message = $_.Exception.Message }
            $message | Should Match 'already exists'

            $artifact = $assessment | Export-KNATHealthReport -Path $path -Force
            $artifact.Path | Should Be $path
            (Get-Item -LiteralPath $path).IsReadOnly | Should Be $false
            @(Get-ChildItem -LiteralPath $folder -Force).Count | Should Be 1
        }
    }

    Context 'JSON report dates' {
        It 'writes every date as ISO 8601 text with its offset in every PowerShell edition' {
            $collected = New-Object -TypeName DateTime -ArgumentList @(2026, 12, 9, 8, 30, 15, [DateTimeKind]::Utc)
            $checked = New-Object -TypeName DateTimeOffset -ArgumentList @(2026, 12, 9, 9, 45, 0, ([TimeSpan]::FromHours(-7)))
            $assessment = [pscustomobject]@{
                ComputerName = 'PC01'
                OverallState = 'Healthy'
                CollectedAt  = $collected
                Evidence     = [pscustomobject]@{ CheckedAt = $checked; Restarts = @($collected); Score = 7; Flag = $true }
                Table        = @{ LastSeen = $checked }
                Single       = @('only')
            }
            $path = Join-Path -Path $TestDrive -ChildPath 'dates.json'
            $null = Export-KNATHealthReport -InputObject $assessment -Path $path -Format Json
            $json = [IO.File]::ReadAllText($path)
            $json | Should Not Match 'Date\('
            $json | Should Match '"GeneratedAt":\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{7}(Z|[+-]\d{2}:\d{2})"'
            $json | Should Match '"CollectedAt":\s*"2026-12-09T08:30:15\.0000000Z"'
            $json | Should Match '"CheckedAt":\s*"2026-12-09T09:45:00\.0000000-07:00"'
            $json | Should Match '"LastSeen":\s*"2026-12-09T09:45:00\.0000000-07:00"'
            $document = ConvertFrom-Json -InputObject $json
            $document.RecordCount | Should Be 1
            $record = $document.Records[0]
            $record.ComputerName | Should Be 'PC01'
            @($record.Assessment.Evidence.Restarts).Count | Should Be 1
            $record.Assessment.Evidence.Score | Should Be 7
            $record.Assessment.Evidence.Flag | Should Be $true
            @($record.Assessment.Single).Count | Should Be 1
            $record.Assessment.Single[0] | Should Be 'only'
        }
    }

    Context 'endpoint health coverage' {
        It 'reports Unknown with partial coverage when the system-drive check never ran' {
            $result = & $script:HealthModule {
                New-KNATEndpointHealthData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                    -HardwareData ([pscustomobject]@{ FixedDisks=@() }) `
                    -PendingRestartData ([pscustomobject]@{ State='NotPending'; IsPending=$false }) `
                    -CollectionWarnings @('Hardware: Logical-disk data was unavailable. Timed out')
            }
            $result.State | Should Be 'Unknown'
            $result.CollectionCoverage | Should Be 'Partial'
            ($null -eq $result.SystemDriveFreePercent) | Should Be $true
        }

        It 'reports Unknown with partial coverage when every restart check failed' {
            $result = & $script:HealthModule {
                New-KNATEndpointHealthData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                    -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=60 }) }) `
                    -PendingRestartData ([pscustomobject]@{ State='Unknown'; IsPending=$false })
            }
            $result.State | Should Be 'Unknown'
            $result.CollectionCoverage | Should Be 'Partial'
        }

        It 'keeps healthy complete coverage when restart evidence is Partial' {
            $result = & $script:HealthModule {
                New-KNATEndpointHealthData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                    -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=60 }) }) `
                    -PendingRestartData ([pscustomobject]@{ State='Partial'; IsPending=$false })
            }
            $result.State | Should Be 'Healthy'
            $result.CollectionCoverage | Should Be 'Complete'
        }

        It 'reports a consolidated assessment with unevaluated endpoint evidence as Incomplete' {
            $states = & $script:HealthModule {
                $newAssessment = {
                    param([object[]]$FixedDisks)
                    $restart = [pscustomobject]@{ State='NotPending'; IsPending=$false }
                    $running = [pscustomobject]@{ State='Running'; StartMode='Auto' }
                    $endpoint = New-KNATEndpointHealthData -ComputerName 'PC01' `
                        -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                        -HardwareData ([pscustomobject]@{ FixedDisks=$FixedDisks }) -PendingRestartData $restart
                    $configMgr = New-KNATConfigMgrClientHealthData -ComputerName 'PC01' -Service $running -ClientVersion '5.00.9128.1000'
                    $tanium = New-KNATTaniumClientHealthData -ComputerName 'PC01' -Service $running -ClientVersion '7.5.0'
                    $update = New-KNATWindowsUpdateStatusData -ComputerName 'PC01' `
                        -Service ([pscustomobject]@{ State='Running'; StartMode='Manual' }) -PendingRestartData $restart
                    $security = New-KNATEndpointSecurityHealthData -ComputerName 'PC01' -Service $running -AgentVersion '5.7.0'
                    $baseline = New-KNATWindowsBaselineData -ComputerName 'PC01' `
                        -OperatingSystemData ([pscustomobject]@{ ProductName='Windows 11' }) `
                        -HardwareData ([pscustomobject]@{ Manufacturer='Contoso' }) -OemModel 'SDC 26-01'
                    New-KNATHealthAssessmentData -ComputerName 'PC01' -EndpointHealth $endpoint `
                        -ConfigMgrHealth $configMgr -TaniumHealth $tanium -WindowsUpdateStatus $update `
                        -EndpointSecurityHealth $security -WindowsBaseline $baseline
                }
                [pscustomobject]@{
                    Unevaluated = (& $newAssessment -FixedDisks @()).OverallState
                    Evaluated   = (& $newAssessment -FixedDisks @([pscustomobject]@{ DeviceId='C:'; FreePercent=60 })).OverallState
                }
            }
            $states.Unevaluated | Should Be 'Incomplete'
            $states.Evaluated | Should Be 'Available'
        }
    }

    Context 'Windows Update status evidence' {
        It 'does not report Windows Update as Available when every restart check failed' {
            $states = & $script:HealthModule {
                $service = [pscustomobject]@{ State='Running'; StartMode='Manual' }
                [pscustomobject]@{
                    Unknown    = (New-KNATWindowsUpdateStatusData -ComputerName 'PC01' -Service $service `
                        -PendingRestartData ([pscustomobject]@{ State='Unknown'; IsPending=$false })).OperationalState
                    NotPending = (New-KNATWindowsUpdateStatusData -ComputerName 'PC01' -Service $service `
                        -PendingRestartData ([pscustomobject]@{ State='NotPending'; IsPending=$false })).OperationalState
                }
            }
            $states.Unknown | Should Be 'Unknown'
            $states.NotPending | Should Be 'Available'
        }

        It 'records the total hot-fix count and whether the returned list was limited' {
            $result = & $script:HealthModule {
                $hotFixes = @(1..3 | ForEach-Object { [pscustomobject]@{ HotFixId = "KB500000$_"; InstalledOn = (New-Object DateTime 2026, 11, $_) } })
                [pscustomobject]@{
                    Limited  = New-KNATWindowsUpdateStatusData -ComputerName 'PC01' -HotFixes $hotFixes -TotalHotFixCount 40 -MaximumHotFixes 3
                    Complete = New-KNATWindowsUpdateStatusData -ComputerName 'PC01' -HotFixes $hotFixes
                }
            }
            $result.Limited.InstalledHotFixCount | Should Be 3
            $result.Limited.TotalInstalledHotFixCount | Should Be 40
            $result.Limited.MaximumHotFixes | Should Be 3
            $result.Limited.Truncated | Should Be $true
            $result.Complete.InstalledHotFixCount | Should Be 3
            $result.Complete.TotalInstalledHotFixCount | Should Be 3
            $result.Complete.Truncated | Should Be $false
            ($null -eq $result.Complete.MaximumHotFixes) | Should Be $true
        }
    }

    Context 'Windows Update hot-fix limit in the collector' {
        Mock -ModuleName KNAT New-KNATCimQueryContext { [pscustomobject]@{ Transport = 'CimWSMan'; CimSession = $null } }
        Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
        Mock -ModuleName KNAT Invoke-KNATCimQuery {
            [pscustomobject]@{ Name='wuauserv'; State='Running'; StartMode='Manual'; Status='OK'; ProcessId=0 }
        } -ParameterFilter { $ClassName -eq 'Win32_Service' }
        Mock -ModuleName KNAT Invoke-KNATCimQuery {
            foreach ($day in 1..12) {
                [pscustomobject]@{
                    HotFixID = ('KB50000{0:00}' -f $day); Description = 'Update'; InstalledBy = ''
                    InstalledOn = (New-Object DateTime 2026, 11, $day); Caption = ''
                }
            }
        } -ParameterFilter { $ClassName -eq 'Win32_QuickFixEngineering' }
        Mock -ModuleName KNAT Get-KNATCimRegistryValue { $null }
        Mock -ModuleName KNAT Get-KNATPendingRestartTarget {
            [pscustomobject]@{ Data = [pscustomobject]@{ State='NotPending'; IsPending=$false }; QueryCount = 1; Warnings = @() }
        }

        It 'keeps the full hot-fix count and marks the limited list as truncated' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $result = & $script:HealthModule { param($RequestedTarget) Get-KNATWindowsUpdateStatusTarget -Target $RequestedTarget -TimeoutSeconds 60 -MaximumHotFixes 5 } $target
            $result.Data.InstalledHotFixCount | Should Be 5
            $result.Data.TotalInstalledHotFixCount | Should Be 12
            $result.Data.MaximumHotFixes | Should Be 5
            $result.Data.Truncated | Should Be $true
            $result.Data.LatestInstalledHotFix.HotFixId | Should Be 'KB5000012'
            $result.Data.OperationalState | Should Be 'Available'
        }

        It 'reports no truncation when every hot fix fits the limit' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $result = & $script:HealthModule { param($RequestedTarget) Get-KNATWindowsUpdateStatusTarget -Target $RequestedTarget -TimeoutSeconds 60 -MaximumHotFixes 20 } $target
            $result.Data.InstalledHotFixCount | Should Be 12
            $result.Data.TotalInstalledHotFixCount | Should Be 12
            $result.Data.Truncated | Should Be $false
        }
    }

    Context 'agent service evidence that could not be collected' {
        It 'reports each agent as Unknown, not as a missing service, when the service query failed' {
            $states = & $script:HealthModule {
                $warning = @('Service state was unavailable. The operation has timed out.')
                $running = [pscustomobject]@{ State='Running'; StartMode='Auto' }
                $restart = [pscustomobject]@{ State='NotPending'; IsPending=$false }
                $configMgr = New-KNATConfigMgrClientHealthData -ComputerName 'PC01' -ClientVersion '5.00.9128.1007' `
                    -ServiceQuerySucceeded $false -CollectionWarnings $warning
                $tanium = New-KNATTaniumClientHealthData -ComputerName 'PC01' -ClientVersion '7.5.0' `
                    -ServiceQuerySucceeded $false -CollectionWarnings $warning
                $security = New-KNATEndpointSecurityHealthData -ComputerName 'PC01' -AgentVersion '5.7.0' `
                    -ServiceQuerySucceeded $false -CollectionWarnings $warning
                $endpoint = New-KNATEndpointHealthData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                    -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=60 }) }) `
                    -PendingRestartData $restart
                $update = New-KNATWindowsUpdateStatusData -ComputerName 'PC01' `
                    -Service ([pscustomobject]@{ State='Running'; StartMode='Manual' }) -PendingRestartData $restart
                $baseline = New-KNATWindowsBaselineData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ ProductName='Windows 11' }) `
                    -HardwareData ([pscustomobject]@{ Manufacturer='Contoso' }) -OemModel 'SDC 26-01'
                $assessment = New-KNATHealthAssessmentData -ComputerName 'PC01' -EndpointHealth $endpoint `
                    -ConfigMgrHealth $configMgr -TaniumHealth $tanium -WindowsUpdateStatus $update `
                    -EndpointSecurityHealth $security -WindowsBaseline $baseline
                [pscustomobject]@{ Components = @($configMgr, $tanium, $security); Assessment = $assessment }
            }
            foreach ($component in $states.Components) {
                $component.State | Should Be 'Unknown'
                @($component.Findings | Where-Object Code -eq 'ServiceMissing').Count | Should Be 0
            }
            $states.Assessment.OverallState | Should Be 'Incomplete'
        }

        It 'still reports a missing agent service when the service query succeeded without a result' {
            $states = & $script:HealthModule {
                @(
                    (New-KNATConfigMgrClientHealthData -ComputerName 'PC01' -ClientVersion '5.00.9128.1007')
                    (New-KNATTaniumClientHealthData -ComputerName 'PC01' -ClientVersion '7.5.0')
                    (New-KNATEndpointSecurityHealthData -ComputerName 'PC01' -AgentVersion '5.7.0' -ServiceQuerySucceeded $true)
                )
            }
            foreach ($component in $states) {
                $component.State | Should Be 'Warning'
                @($component.Findings | Where-Object Code -eq 'ServiceMissing').Count | Should Be 1
            }
        }
    }

    Context 'agent collectors whose service query fails' {
        Mock -ModuleName KNAT New-KNATCimQueryContext { [pscustomobject]@{ Transport = 'CimWSMan'; CimSession = $null } }
        Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
        Mock -ModuleName KNAT Invoke-KNATCimQuery {
            throw 'The WS-Management service cannot complete the operation within the time specified in OperationTimeout.'
        } -ParameterFilter { $ClassName -eq 'Win32_Service' -and $Filter -eq "Name='CcmExec'" }
        Mock -ModuleName KNAT Invoke-KNATCimQuery { } -ParameterFilter { $ClassName -eq 'Win32_Service' -and $Filter -eq "Name='Tanium Client'" }
        Mock -ModuleName KNAT Get-KNATCimRegistryValue { '5.00.9128.1007' }

        It 'passes a failed service query to the data as Unknown' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $result = & $script:HealthModule { param($RequestedTarget) Get-KNATConfigMgrClientHealthTarget -Target $RequestedTarget -TimeoutSeconds 60 } $target
            $result.Data.State | Should Be 'Unknown'
            @($result.Data.Findings | Where-Object Code -eq 'ServiceMissing').Count | Should Be 0
            @($result.Warnings | Where-Object { $_ -like 'CcmExec service state was unavailable.*' }).Count | Should Be 1
        }

        It 'reports a service that the query did not find as missing' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $result = & $script:HealthModule { param($RequestedTarget) Get-KNATTaniumClientHealthTarget -Target $RequestedTarget -TimeoutSeconds 60 } $target
            $result.Data.State | Should Be 'Warning'
            @($result.Data.Findings | Where-Object Code -eq 'ServiceMissing').Count | Should Be 1
        }
    }

    Context 'collection failure causes when no session can be opened' {
        Mock -ModuleName KNAT New-KNATCimQueryContext { throw [System.UnauthorizedAccessException]'Access is denied.' }

        It 'keeps the access-denied cause when no assessment component can be collected' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $message = $null
            try { $null = & $script:HealthModule { param($RequestedTarget) Get-KNATHealthAssessmentTarget -Target $RequestedTarget -TimeoutSeconds 60 } $target }
            catch { $message = $_.Exception.Message }
            $message | Should BeExactly 'No health-assessment evidence could be collected. Access is denied.'
            ($message -match 'Access is denied|access denied|unauthorized|privilege') | Should Be $true
            Assert-MockCalled New-KNATCimQueryContext -ModuleName KNAT -Times 6 -Exactly -Scope It
        }
    }

    Context 'collection failure causes when every query is denied' {
        Mock -ModuleName KNAT New-KNATCimQueryContext { [pscustomobject]@{ Transport = 'CimWSMan'; CimSession = $null } }
        Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
        Mock -ModuleName KNAT Get-KNATOperatingSystemInventoryTarget { throw 'Access is denied. ' }
        Mock -ModuleName KNAT Get-KNATHardwareInventoryTarget { throw 'Access is denied. ' }
        Mock -ModuleName KNAT Get-KNATPendingRestartTarget { throw 'Access is denied. ' }
        Mock -ModuleName KNAT Get-KNATCimRegistryValue { throw 'Access is denied. ' }

        It 'keeps the cause when no Windows baseline evidence can be collected' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $message = $null
            try { $null = & $script:HealthModule { param($RequestedTarget) Get-KNATWindowsBaselineTarget -Target $RequestedTarget -TimeoutSeconds 60 } $target }
            catch { $message = $_.Exception.Message }
            $message | Should BeExactly 'No Windows baseline evidence could be collected. Access is denied.'
        }

        It 'keeps the cause when no endpoint-health evidence can be collected' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $message = $null
            try { $null = & $script:HealthModule { param($RequestedTarget) Get-KNATEndpointHealthTarget -Target $RequestedTarget -TimeoutSeconds 60 } $target }
            catch { $message = $_.Exception.Message }
            $message | Should BeExactly 'No endpoint-health evidence could be collected. Access is denied.'
        }
    }

    Context 'partial collection keeps the evidence that was collected' {
        Mock -ModuleName KNAT New-KNATCimQueryContext { [pscustomobject]@{ Transport = 'CimWSMan'; CimSession = $null } }
        Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
        Mock -ModuleName KNAT Get-KNATOperatingSystemInventoryTarget { throw 'Access is denied. ' }
        Mock -ModuleName KNAT Get-KNATHardwareInventoryTarget { throw 'Access is denied. ' }
        Mock -ModuleName KNAT Get-KNATCimRegistryValue { 'SDC 26-01' }

        It 'returns partial Windows baseline evidence with the failures as warnings' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $result = & $script:HealthModule { param($RequestedTarget) Get-KNATWindowsBaselineTarget -Target $RequestedTarget -TimeoutSeconds 60 } $target
            $result.Data.EvidenceStatus | Should Be 'Partial'
            $result.Data.StandardDesktopConfigurationVersion | Should Be 'SDC 26-01'
            @($result.Warnings).Count | Should Be 2
        }
    }

    Context 'consolidated assessment time budget' {
        Mock -ModuleName KNAT New-KNATCimQueryContext { throw 'This unit test must not open a CIM session.' }
        Mock -ModuleName KNAT Get-KNATEndpointHealthTarget {
            [pscustomobject]@{
                Data = (New-KNATEndpointHealthData -ComputerName 'PC01' `
                    -OperatingSystemData ([pscustomobject]@{ SystemDrive='C:' }) `
                    -HardwareData ([pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=60 }) }) `
                    -PendingRestartData ([pscustomobject]@{ State='NotPending'; IsPending=$false }))
                QueryCount = 1; Transport = 'CimWSMan'; Warnings = @()
            }
        }
        Mock -ModuleName KNAT Get-KNATConfigMgrClientHealthTarget { throw (New-Object System.TimeoutException 'The operation has timed out.') }
        Mock -ModuleName KNAT Get-KNATTaniumClientHealthTarget {
            [pscustomobject]@{ Data = (New-KNATTaniumClientHealthData -ComputerName 'PC01'); QueryCount = 1; Transport = 'CimWSMan'; Warnings = @() }
        }
        Mock -ModuleName KNAT Get-KNATWindowsUpdateStatusTarget {
            [pscustomobject]@{
                Data = (New-KNATWindowsUpdateStatusData -ComputerName 'PC01' -Service ([pscustomobject]@{ State='Running'; StartMode='Manual' }) `
                    -PendingRestartData ([pscustomobject]@{ State='NotPending'; IsPending=$false }))
                QueryCount = 1; Transport = 'CimWSMan'; Warnings = @()
            }
        }
        Mock -ModuleName KNAT Get-KNATEndpointSecurityHealthTarget {
            [pscustomobject]@{ Data = (New-KNATEndpointSecurityHealthData -ComputerName 'PC01'); QueryCount = 1; Transport = 'CimWSMan'; Warnings = @() }
        }
        Mock -ModuleName KNAT Get-KNATWindowsBaselineTarget {
            [pscustomobject]@{ Data = (New-KNATWindowsBaselineData -ComputerName 'PC01' -OemModel 'SDC 26-01'); QueryCount = 1; Transport = 'CimWSMan'; Warnings = @() }
        }

        It 'gives each component a share of the worker deadline instead of the whole deadline' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $null = & $script:HealthModule { param($RequestedTarget) Get-KNATHealthAssessmentTarget -Target $RequestedTarget -TimeoutSeconds 300 } $target
            Assert-MockCalled Get-KNATEndpointHealthTarget -ModuleName KNAT -Times 1 -Exactly -Scope It -ParameterFilter { $TimeoutSeconds -ge 1 -and $TimeoutSeconds -le 45 }
            foreach ($collectorName in @('Get-KNATConfigMgrClientHealthTarget', 'Get-KNATTaniumClientHealthTarget', 'Get-KNATWindowsUpdateStatusTarget',
                    'Get-KNATEndpointSecurityHealthTarget', 'Get-KNATWindowsBaselineTarget')) {
                Assert-MockCalled $collectorName -ModuleName KNAT -Times 1 -Exactly -Scope It -ParameterFilter { $TimeoutSeconds -ge 1 -and $TimeoutSeconds -le 270 }
            }
        }

        It 'keeps the other components when one component times out' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $result = & $script:HealthModule { param($RequestedTarget) Get-KNATHealthAssessmentTarget -Target $RequestedTarget -TimeoutSeconds 300 } $target
            $result.Data.AvailableComponentCount | Should Be 5
            $result.Data.ComponentStates.ConfigMgr | Should Be 'Unavailable'
            $result.Data.ComponentStates.EndpointHealth | Should Be 'Healthy'
            @($result.Warnings | Where-Object { $_ -like 'ConfigMgr client health was unavailable.*timed out*' }).Count | Should Be 1
        }

        It 'never gives a component less than one second' {
            $target = @(Resolve-KNATTarget -InputObject 'PC01')[0]
            $null = & $script:HealthModule { param($RequestedTarget) Get-KNATHealthAssessmentTarget -Target $RequestedTarget -TimeoutSeconds 1 } $target
            Assert-MockCalled Get-KNATEndpointHealthTarget -ModuleName KNAT -Times 1 -Exactly -Scope It -ParameterFilter { $TimeoutSeconds -eq 1 }
            Assert-MockCalled Get-KNATWindowsBaselineTarget -ModuleName KNAT -Times 1 -Exactly -Scope It -ParameterFilter { $TimeoutSeconds -eq 1 }
        }
    }

    It 'parses the compact Trellix agent LastUpdateCheck timestamp' {
        $result = & $script:HealthModule {
            [pscustomobject]@{
                Compact = (New-KNATEndpointSecurityHealthData -ComputerName 'PC01' -LastUpdateCheckText '20241208093012').LastUpdateCheck
                General = (New-KNATEndpointSecurityHealthData -ComputerName 'PC01' -LastUpdateCheckText '2024-12-08 09:30:12').LastUpdateCheck
                Invalid = (New-KNATEndpointSecurityHealthData -ComputerName 'PC01' -LastUpdateCheckText 'not a date').LastUpdateCheck
            }
        }
        $expected = New-Object DateTime 2024, 12, 8, 9, 30, 12
        $result.Compact | Should Be $expected
        $result.Compact.Kind | Should Be ([DateTimeKind]::Unspecified)
        $result.General | Should Be $expected
        ($null -eq $result.Invalid) | Should Be $true
    }
}
