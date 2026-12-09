#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
Describe 'KNAT core inventory' {
    BeforeAll {
        Import-Module $moduleManifest -Force
        $script:InventoryRoot = Join-Path ([IO.Path]::GetTempPath()) ('KNAT-Pester-Inventory-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:InventoryRoot -ItemType Directory -Force
    }
    AfterAll {
        Remove-Module KNAT -Force -ErrorAction SilentlyContinue
        if (Test-Path $script:InventoryRoot) { Remove-Item $script:InventoryRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'collects local operating-system inventory' {
        $result = @(Get-KNATOperatingSystemInventory '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.Caption | Should Not BeNullOrEmpty
        ($result.Data.Uptime -is [timespan]) | Should Be $true
        ($null -ne $result.Data.PSObject.Properties['RegisteredOrganization']) | Should Be $true
    }
    It 'collects local hardware inventory' {
        $result = @(Get-KNATHardwareInventory '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.Manufacturer | Should Not BeNullOrEmpty
        (@($result.Data.Processors).Count -ge 1) | Should Be $true
    }
    It 'creates a quick local computer summary' {
        $result = @(Get-KNATComputerSummary '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.ReadOnly | Should Be $true
        $result.Data.OperatingSystem | Should Not BeNullOrEmpty
    }

    It 'uses the valid Win32_OperatingSystem Organization property' {
        $collectorPath = Join-Path $sourceRoot 'Source\KNAT\Private\Inventory\Get-KNATOperatingSystemInventoryTarget.ps1'
        $collectorText = [IO.File]::ReadAllText($collectorPath)
        ($collectorText -match "'Organization'") | Should Be $true
        ($collectorText -match "'RegisteredOrganization'\s*\r?\n") | Should Be $false
    }

    It 'derives the execution-runtime self-test version from the module manifest' {
        $runtimeTestPath = Join-Path $sourceRoot 'Tests\Invoke-KNATExecutionRuntimeSelfTest.ps1'
        $runtimeTestText = [IO.File]::ReadAllText($runtimeTestPath)
        ($runtimeTestText -match 'Import-PowerShellDataFile') | Should Be $true
        ($runtimeTestText -match "Version -ne '0\.") | Should Be $false
    }

    It 'collects local network inventory' {
        $result = @(Get-KNATNetworkInventory '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.NetworkInventory'
        ($null -ne $result.Data.Adapters) | Should Be $true
    }

    It 'collects local Windows sessions' {
        $result = @(Get-KNATSession '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.SessionInventory'
        ($null -ne $result.Data.Sessions) | Should Be $true
    }

    It 'returns evidence-based pending restart state' {
        $result = @(Test-KNATPendingRestart '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.PendingRestart'
        (@('Pending', 'NotPending', 'Partial', 'Unknown') -contains $result.Data.State) | Should Be $true
    }

    It 'collects installed software without raw uninstall commands' {
        $result = @(Get-KNATInstalledSoftware '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.InstalledSoftwareInventory'
        ($null -ne $result.Data.Applications) | Should Be $true
        $exposed = @($result.Data.Applications | Where-Object {
            $null -ne $_.PSObject.Properties['UninstallString'] -or
            $null -ne $_.PSObject.Properties['QuietUninstallString']
        })
        $exposed.Count | Should Be 0
    }

    It 'collects local process inventory without opt-in sensitive fields' {
        $result = @(Get-KNATProcess '.' -ProcessId $PID -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.ProcessInventory'
        @($result.Data.Processes).Count | Should Be 1
        ($null -eq $result.Data.Processes[0].Owner) | Should Be $true
        ($null -eq $result.Data.Processes[0].CommandLine) | Should Be $true
    }

    It 'collects local service inventory' {
        $result = @(Get-KNATService '.' -Name 'Winmgmt' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.ServiceInventory'
        @($result.Data.Services | Where-Object Name -eq 'Winmgmt').Count | Should Be 1
    }

    It 'collects local printer and print-job inventory' {
        $printers = @(Get-KNATPrinter '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $jobs = @(Get-KNATPrintJob '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $printers.Succeeded | Should Be $true
        $jobs.Succeeded | Should Be $true
        $printers.Data.PSObject.TypeNames[0] | Should Be 'KNAT.PrinterInventory'
        $jobs.Data.PSObject.TypeNames[0] | Should Be 'KNAT.PrintJobInventory'
    }

    It 'collects BitLocker status without recovery information' {
        $result = @(Get-KNATBitLockerStatus '.' -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.BitLockerStatus'
        $json = ConvertTo-Json $result.Data -Depth 12 -Compress
        ($json -match '\b\d{6}-\d{6}-\d{6}-\d{6}-\d{6}-\d{6}-\d{6}-\d{6}\b') | Should Be $false
        ($json -match 'VolumeKeyProtectorID') | Should Be $false
    }



    It 'collects bounded local network connections' {
        $result = @(Get-KNATNetworkConnection '.' -Protocol Tcp -MaxRecords 20 -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.NetworkConnectionInventory'
        ($result.Data.ConnectionCount -le 20) | Should Be $true
    }

    It 'collects bounded local generic events' {
        $result = @(Get-KNATEvent '.' -LogName System -StartTime ([datetime]::Now.AddDays(-7)) -MaxEvents 1 -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.EventInventory'
        ($result.Data.EventCount -le 1) | Should Be $true
    }

    It 'handles local Security-log access explicitly' {
        $securityLogAccessible = $true
        try {
            $null = Get-WinEvent -FilterHashtable @{
                LogName = 'Security'; Id = 4624
                StartTime = [datetime]::Now.AddMinutes(-5)
                EndTime = [datetime]::Now
            } -MaxEvents 1 -ErrorAction Stop
        }
        catch {
            if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*' -or
                $_.Exception.Message -match 'No events were found') {
                $securityLogAccessible = $true
            }
            elseif ($_.Exception -is [System.UnauthorizedAccessException] -or
                $_.Exception.Message -match 'Access is denied|access denied|unauthorized|privilege') {
                $securityLogAccessible = $false
            }
            else { throw }
        }

        $result = @(Get-KNATLogonEvent '.' -EventType SuccessfulLogon -StartTime ([datetime]::Now.AddMinutes(-5)) -MaxEvents 5 -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        if ($securityLogAccessible) {
            $result.Succeeded | Should Be $true
            $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.LogonEventInventory'
            ($result.Data.EventCount -le 5) | Should Be $true
        }
        else {
            $result.Succeeded | Should Be $false
            $result.Status | Should Be 'AccessDenied'
            $result.Error.Category | Should Be 'Authorization'
        }
    }

    It 'transforms synthetic logon event data' {
        $module = Get-Module KNAT
        $record = & $module {
            $event = [pscustomobject]@{
                ComputerName = 'TEST-PC'; TimeCreated = [datetime]::UtcNow
                RecordId = [long]42; Id = [int]4624
                EventData = [ordered]@{
                    TargetUserName = 'Test.User'; TargetDomainName = 'TEST'
                    LogonType = '2'; IpAddress = '127.0.0.1'
                    AuthenticationPackageName = 'Kerberos'
                }
                Message = 'Synthetic logon event.'
            }
            ConvertTo-KNATLogonEventRecord -Event $event -EventTypeMap ([ordered]@{ SuccessfulLogon = 4624 })
        }
        $record.PSObject.TypeNames[0] | Should Be 'KNAT.LogonEventRecord'
        $record.EventType | Should Be 'SuccessfulLogon'
        $record.TargetUserName | Should Be 'Test.User'
        $record.LogonType | Should Be 2
    }

    It 'collects bounded local Windows Update events' {
        $result = @(Get-KNATWindowsUpdateEvent '.' -StartTime ([datetime]::Now.AddDays(-365)) -MaxEvents 1 -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.WindowsUpdateEventInventory'
        ($result.Data.EventCount -le 1) | Should Be $true
    }
}
