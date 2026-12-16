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
        # BitLocker's WMI namespace answers administrators only, so on a normal account (or an
        # admin account that is not elevated) the expected result is a clean access refusal.
        $principal = New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())
        if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
            ($result.Succeeded -or [string]$result.Status -eq 'AccessDenied') | Should Be $true
            if (-not $result.Succeeded) { return }
        }
        ('{0} {1}' -f $result.Succeeded, $result.Status) | Should Be 'True Succeeded'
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

    # Review-hotfix regression tests. They call the collectors in module scope with mocked CIM,
    # registry, event-log, PrintManagement and NetTCPIP commands, so no remote computer is contacted.
    function New-KNATInventoryTestTarget {
        param([bool]$IsLocal = $true)
        $target = [pscustomobject]@{
            ComputerName         = if ($IsLocal) { $env:COMPUTERNAME } else { 'knat-test-remote.invalid' }
            IsLocal              = $IsLocal
            ValidationStatus     = 'Valid'
            EligibleForExecution = $true
        }
        $target.PSObject.TypeNames.Insert(0, 'KNAT.Target')
        $target
    }

    Context 'Logon event source filtering' {
        Mock -ModuleName KNAT Get-WinEvent {
            # Four interactive logons exist; the collector asks for MaxEvents + 1 rows.
            $available = [Math]::Min([int]$MaxEvents, 4)
            for ($index = 1; $index -le $available; $index++) {
                $item = [pscustomobject]@{
                    MachineName = 'TEST-PC'; TimeCreated = [datetime]::Now.AddMinutes(-$index); RecordId = [long]$index
                    Id = 4624; Level = 0; LevelDisplayName = 'Information'
                    ProviderName = 'Microsoft-Windows-Security-Auditing'; LogName = 'Security'
                    ProcessId = 4; ThreadId = 8; TaskDisplayName = 'Logon'; OpcodeDisplayName = 'Info'
                    KeywordsDisplayNames = @('Audit Success'); Message = 'Synthetic logon.'; Properties = @()
                }
                $item | Add-Member -MemberType ScriptMethod -Name ToXml -Value {
                    "<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><EventData><Data Name='TargetUserName'>user$($this.RecordId)</Data><Data Name='TargetDomainName'>TEST</Data><Data Name='LogonType'>2</Data></EventData></Event>"
                }
                $item
            }
        }

        It 'filters interactive logon types in the event-log query, before MaxEvents' {
            $result = & (Get-Module KNAT) { param($Target) Get-KNATLogonEventTarget -Target $Target -EventType @('SuccessfulLogon') -MaxEvents 3 -InteractiveOnly $true } (New-KNATInventoryTestTarget)
            $result.Data.EventCount | Should Be 3
            $result.Data.Truncated | Should Be $true
            @($result.Warnings | Where-Object { $_ -like '*MaxEvents*' }).Count | Should Be 1
            Assert-MockCalled -ModuleName KNAT Get-WinEvent -Times 1 -Exactly -Scope It -ParameterFilter {
                # String.Contains, because -like treats the XPath brackets as wildcard ranges.
                $MaxEvents -eq 4 -and $null -eq $FilterHashtable -and -not [string]::IsNullOrEmpty($FilterXPath) -and
                $FilterXPath.Contains('EventID=4624') -and $FilterXPath.Contains("Data[@Name='LogonType']='10'")
            }
        }

        It 'keeps the hashtable query and reports a complete result without InteractiveOnly' {
            $result = & (Get-Module KNAT) { param($Target) Get-KNATLogonEventTarget -Target $Target -EventType @('SuccessfulLogon') -MaxEvents 10 } (New-KNATInventoryTestTarget)
            $result.Data.EventCount | Should Be 4
            $result.Data.Truncated | Should Be $false
            @($result.Warnings).Count | Should Be 0
            Assert-MockCalled -ModuleName KNAT Get-WinEvent -Times 1 -Exactly -Scope It -ParameterFilter {
                $MaxEvents -eq 11 -and $null -ne $FilterHashtable -and [string]::IsNullOrEmpty($FilterXPath)
            }
        }

        It 'treats a null EventType as every logon type' {
            $result = & (Get-Module KNAT) { param($Target) Get-KNATLogonEventTarget -Target $Target -EventType $null -MaxEvents 10 } (New-KNATInventoryTestTarget)
            (@($result.Data.EventTypes) -contains 'SuccessfulLogon') | Should Be $true
            (@($result.Data.EventTypes) -contains 'ExplicitCredential') | Should Be $true
            Assert-MockCalled -ModuleName KNAT Get-WinEvent -Times 1 -Exactly -Scope It -ParameterFilter {
                $ids = @($FilterHashtable | ForEach-Object { $_['Id'] } | ForEach-Object { $_ })
                ($ids -contains 4624) -and ($ids -contains 4648)
            }
        }

        It 'builds an InteractiveOnly query that the event-log service accepts' {
            Mock -ModuleName KNAT Get-WinEvent {
                # Run the generated query against the local Application log, which needs no special
                # rights: an invalid query throws, while no match is an empty result for the collector.
                $realGetWinEvent = Get-Command -Name 'Get-WinEvent' -CommandType Cmdlet
                $null = & $realGetWinEvent -LogName 'Application' -FilterXPath $FilterXPath -MaxEvents 1 -ErrorAction Stop
            } -ParameterFilter { -not [string]::IsNullOrEmpty($FilterXPath) }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATLogonEventTarget -Target $Target -EventType $null -MaxEvents 5 -InteractiveOnly $true } (New-KNATInventoryTestTarget)
            $result.Data.EventCount | Should Be 0
            Assert-MockCalled -ModuleName KNAT Get-WinEvent -Times 1 -Exactly -Scope It -ParameterFilter {
                -not [string]::IsNullOrEmpty($FilterXPath) -and $FilterXPath.Contains('EventID=4648') -and $FilterXPath.Contains("Data[@Name='LogonType']")
            }
        }
    }

    Context 'Event data conversion' {
        Mock -ModuleName KNAT Get-WinEvent {
            $item = [pscustomobject]@{
                MachineName = 'TEST-PC'; TimeCreated = [datetime]::Now; RecordId = [long]1
                Id = 1000; Level = 4; LevelDisplayName = 'Information'
                ProviderName = 'Classic Provider'; LogName = 'Application'
                ProcessId = 4; ThreadId = 8; TaskDisplayName = $null; OpcodeDisplayName = $null
                KeywordsDisplayNames = @('Classic'); Message = 'Synthetic classic event.'
                Properties = @(
                    [pscustomobject]@{ Value = 'first' },
                    [pscustomobject]@{ Value = [byte[]](1, 2, 3) },
                    [pscustomobject]@{ Value = 'third' }
                )
            }
            $item | Add-Member -MemberType ScriptMethod -Name ToXml -Value {
                "<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><EventData><Data>first</Data><Data>010203</Data><Data>third</Data></EventData></Event>"
            }
            $item
        }

        It 'keeps a binary event property as one positional value' {
            $result = & (Get-Module KNAT) { param($Target) Get-KNATEventInventoryTarget -Target $Target -LogName 'Application' -MaxEvents 5 } (New-KNATInventoryTestTarget)
            $record = @($result.Data.Events)[0]
            @($record.Properties).Count | Should Be 3
            ($record.Properties[1] -is [byte[]]) | Should Be $true
            $record.Properties[0] | Should BeExactly 'first'
            $record.Properties[2] | Should BeExactly 'third'
        }

        It 'reads unnamed EventData values by position' {
            $result = & (Get-Module KNAT) { param($Target) Get-KNATEventInventoryTarget -Target $Target -LogName 'Application' -MaxEvents 5 } (New-KNATInventoryTestTarget)
            $record = @($result.Data.Events)[0]
            $record.EventData['Value1'] | Should BeExactly 'first'
            $record.EventData['Value3'] | Should BeExactly 'third'
            @($result.Warnings).Count | Should Be 0
        }

        It 'reads named, mixed and UserData-only event XML' {
            $data = & (Get-Module KNAT) {
                $errors = New-Object System.Collections.Generic.List[string]
                $named = [pscustomobject]@{}
                $named | Add-Member -MemberType ScriptMethod -Name ToXml -Value { "<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><EventData><Data Name='TargetUserName'>Test.User</Data><Data>loose</Data><Data Name='LogonType'>2</Data></EventData></Event>" }
                $userData = [pscustomobject]@{}
                $userData | Add-Member -MemberType ScriptMethod -Name ToXml -Value { "<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><UserData><LogFileCleared xmlns='http://manifests.microsoft.com/win/2004/08/windows/eventlog'><SubjectUserName>Test.User</SubjectUserName></LogFileCleared></UserData></Event>" }
                [pscustomobject]@{
                    Named    = ConvertFrom-KNATEventXmlData -Event $named -ErrorList $errors
                    UserData = ConvertFrom-KNATEventXmlData -Event $userData -ErrorList $errors
                    Errors   = $errors.ToArray()
                }
            }
            $data.Named['TargetUserName'] | Should BeExactly 'Test.User'
            $data.Named['Value2'] | Should BeExactly 'loose'
            $data.Named['LogonType'] | Should BeExactly '2'
            @($data.UserData.Keys).Count | Should Be 0
            @($data.Errors).Count | Should Be 0
        }

        It 'reports events whose EventData cannot be read' {
            Mock -ModuleName KNAT Get-WinEvent {
                $item = [pscustomobject]@{
                    MachineName = 'TEST-PC'; TimeCreated = [datetime]::Now; RecordId = [long]2
                    Id = 1001; Level = 4; LevelDisplayName = 'Information'
                    ProviderName = 'Broken Provider'; LogName = 'Application'
                    ProcessId = 4; ThreadId = 8; TaskDisplayName = $null; OpcodeDisplayName = $null
                    KeywordsDisplayNames = @(); Message = 'Synthetic event.'; Properties = @()
                }
                $item | Add-Member -MemberType ScriptMethod -Name ToXml -Value { '<Event><EventData>' }
                $item
            }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATEventInventoryTarget -Target $Target -LogName 'Application' -MaxEvents 5 } (New-KNATInventoryTestTarget)
            $result.Data.EventCount | Should Be 1
            @($result.Warnings | Where-Object { $_ -like 'EventData could not be read for 1 of 1 events*' }).Count | Should Be 1
        }
    }

    Context 'Network inventory primary address' {
        Mock -ModuleName KNAT Invoke-KNATCimQuery { } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapter' }

        It 'skips adapters without a default gateway when choosing PrimaryIPAddress' {
            Mock -ModuleName KNAT Invoke-KNATCimQuery {
                [pscustomobject]@{ Index = 1; Description = 'Host-only adapter'; DHCPEnabled = $false; DHCPServer = $null; DNSDomain = $null; DNSHostName = 'TEST-PC'; DNSServerSearchOrder = $null; DefaultIPGateway = $null; IPAddress = @('192.168.56.1'); IPSubnet = @('255.255.255.0'); MACAddress = '00-00-00-00-00-01'; ServiceName = 'vnet'; SettingID = '{00000000-0000-0000-0000-000000000001}' }
                [pscustomobject]@{ Index = 2; Description = 'Wired adapter'; DHCPEnabled = $true; DHCPServer = '10.20.30.2'; DNSDomain = 'example.test'; DNSHostName = 'TEST-PC'; DNSServerSearchOrder = @('10.20.30.3'); DefaultIPGateway = @('10.20.30.1'); IPAddress = @('10.20.30.40', 'fe80::1'); IPSubnet = @('255.255.255.0', '64'); MACAddress = '00-00-00-00-00-02'; ServiceName = 'eth'; SettingID = '{00000000-0000-0000-0000-000000000002}' }
            } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapterConfiguration' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATNetworkInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $result.Data.PrimaryIPAddress | Should Be '10.20.30.40'
            @($result.Data.Adapters[0].DefaultGateways).Count | Should Be 0
            @($result.Data.Adapters[0].DnsServers).Count | Should Be 0
            @($result.Data.Adapters[1].DefaultGateways).Count | Should Be 1
        }

        It 'returns a null PrimaryIPAddress instead of failing when no IPv4 address exists' {
            Mock -ModuleName KNAT Invoke-KNATCimQuery {
                [pscustomobject]@{ Index = 3; Description = 'IPv6-only adapter'; DHCPEnabled = $false; DHCPServer = $null; DNSDomain = $null; DNSHostName = 'TEST-PC'; DNSServerSearchOrder = $null; DefaultIPGateway = @('fe80::fffe'); IPAddress = @('fe80::3'); IPSubnet = @('64'); MACAddress = '00-00-00-00-00-03'; ServiceName = 'eth'; SettingID = '{00000000-0000-0000-0000-000000000003}' }
            } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapterConfiguration' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATNetworkInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            ($null -eq $result.Data.PrimaryIPAddress) | Should Be $true
            $result.Data.AdapterCount | Should Be 1
        }

        It 'falls back to a gatewayless address when no adapter has a gateway' {
            Mock -ModuleName KNAT Invoke-KNATCimQuery {
                [pscustomobject]@{ Index = 1; Description = 'Host-only adapter'; DHCPEnabled = $false; DHCPServer = $null; DNSDomain = $null; DNSHostName = 'TEST-PC'; DNSServerSearchOrder = $null; DefaultIPGateway = $null; IPAddress = @('169.254.1.1', '192.168.56.1'); IPSubnet = @('255.255.0.0', '255.255.255.0'); MACAddress = '00-00-00-00-00-01'; ServiceName = 'vnet'; SettingID = '{00000000-0000-0000-0000-000000000001}' }
            } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapterConfiguration' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATNetworkInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $result.Data.PrimaryIPAddress | Should Be '192.168.56.1'
        }
    }

    Context 'Network connection filters' {
        Mock -ModuleName KNAT Get-NetUDPEndpoint { }

        It 'returns no rows instead of failing when a filter value has no match' {
            Mock -ModuleName KNAT Get-NetTCPConnection {
                $exception = New-Object System.Management.Automation.ItemNotFoundException 'No matching MSFT_NetTCPConnection objects found.'
                $record = New-Object System.Management.Automation.ErrorRecord($exception, 'CmdletizationQuery_NotFound_LocalPort,Get-NetTCPConnection', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null)
                Write-Error -ErrorRecord $record
            }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATNetworkConnectionInventoryTarget -Target $Target -Protocol Tcp -LocalPort 1 -IncludeProcessName $false } (New-KNATInventoryTestTarget)
            $result.Data.ConnectionCount | Should Be 0
        }

        It 'still fails the query for other errors' {
            Mock -ModuleName KNAT Get-NetTCPConnection {
                Write-Error -Exception (New-Object System.UnauthorizedAccessException 'Access is denied.') -ErrorId 'AccessDenied' -Category PermissionDenied
            }
            { & (Get-Module KNAT) { param($Target) Get-KNATNetworkConnectionInventoryTarget -Target $Target -Protocol Tcp -IncludeProcessName $false } (New-KNATInventoryTestTarget) } | Should Throw 'Access is denied'
        }

        It 'does not query UDP endpoints when a TCP-only filter is used' {
            Mock -ModuleName KNAT Get-NetTCPConnection { }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATNetworkConnectionInventoryTarget -Target $Target -Protocol Any -State @('Listen') -IncludeProcessName $false } (New-KNATInventoryTestTarget)
            $result.Data.ConnectionCount | Should Be 0
            Assert-MockCalled -ModuleName KNAT Get-NetTCPConnection -Times 1 -Exactly -Scope It
            Assert-MockCalled -ModuleName KNAT Get-NetUDPEndpoint -Times 0 -Exactly -Scope It
        }

        It 'queries UDP endpoints when no TCP-only filter is used' {
            Mock -ModuleName KNAT Get-NetTCPConnection { }
            $null = & (Get-Module KNAT) { param($Target) Get-KNATNetworkConnectionInventoryTarget -Target $Target -Protocol Any -LocalPort 53 -IncludeProcessName $false } (New-KNATInventoryTestTarget)
            Assert-MockCalled -ModuleName KNAT Get-NetUDPEndpoint -Times 1 -Exactly -Scope It
        }

        It 'documents that State, RemoteAddress and RemotePort are TCP-only filters' {
            $help = Get-Help Get-KNATNetworkConnection -Parameter State | Out-String
            ($help -match 'TCP only') | Should Be $true
        }
    }

    Context 'Remote installed-software registry reads' {
        Mock -ModuleName KNAT New-KNATCimQueryContext {
            $context = [pscustomobject]@{
                SchemaVersion = '1.0'; Target = $Target; ComputerName = [string]$Target.ComputerName
                CimSession = $null; OwnsSession = $false; Transport = 'CimWSMan'; TimeoutSeconds = 60
                CreatedAt = [datetimeoffset]::Now; IsDisposed = $false
            }
            $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
            $context
        }
        Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
        Mock -ModuleName KNAT Invoke-KNATCimRegistryMethod {
            if ($MethodName -eq 'EnumKey') {
                if ($SubKey -like '*WOW6432Node*') { return [pscustomobject]@{ ReturnValue = [uint32]2; sNames = $null } }
                return [pscustomobject]@{ ReturnValue = [uint32]0; sNames = @('AppA', 'AppB', 'AppC') }
            }
            $keyName = Split-Path -Path $SubKey -Leaf
            switch ('{0}|{1}' -f $keyName, $ValueName) {
                'AppA|DisplayName' { return [pscustomobject]@{ ReturnValue = [uint32]0; sValue = 'App A' } }
                'AppA|DisplayVersion' { return [pscustomobject]@{ ReturnValue = [uint32]0; sValue = '1.0' } }
                'AppA|EstimatedSize' { return [pscustomobject]@{ ReturnValue = [uint32]2147749893; uValue = $null } }
                'AppB|DisplayName' { return [pscustomobject]@{ ReturnValue = [uint32]0; sValue = 'App B' } }
                'AppC|DisplayName' { return [pscustomobject]@{ ReturnValue = [uint32]5; sValue = $null } }
            }
            return [pscustomobject]@{ ReturnValue = [uint32]1; sValue = $null; uValue = $null }
        }

        It 'keeps the rest of the view when values are missing, mistyped or unreadable' {
            $result = & (Get-Module KNAT) { param($Target) Get-KNATInstalledSoftwareTarget -Target $Target } (New-KNATInventoryTestTarget -IsLocal $false)
            $result.Data.ApplicationCount | Should Be 2
            (@($result.Data.Applications | ForEach-Object { $_.DisplayName }) -join ',') | Should Be 'App A,App B'
            @($result.Warnings | Where-Object { $_ -like '1 x64 uninstall entries could not be read*AppC*' }).Count | Should Be 1
            @($result.Warnings | Where-Object { $_ -like '*was unavailable*' }).Count | Should Be 0
        }

        It 'returns an empty view without warnings when the Uninstall key has no subkeys' {
            Mock -ModuleName KNAT Invoke-KNATCimRegistryMethod { [pscustomobject]@{ ReturnValue = [uint32]0; sNames = $null } } -ParameterFilter { $MethodName -eq 'EnumKey' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATInstalledSoftwareTarget -Target $Target } (New-KNATInventoryTestTarget -IsLocal $false)
            $result.Data.ApplicationCount | Should Be 0
            @($result.Warnings).Count | Should Be 0
        }

        It 'treats missing and mistyped single values as absent and fails on other codes' {
            $values = & (Get-Module KNAT) {
                $context = [pscustomobject]@{ IsDisposed = $false }
                [pscustomobject]@{
                    Name     = Get-KNATRemoteRegistryValue -Context $context -SubKey 'SOFTWARE\Test\AppA' -ValueName 'DisplayName'
                    Missing  = Get-KNATRemoteRegistryValue -Context $context -SubKey 'SOFTWARE\Test\AppA' -ValueName 'Publisher'
                    Mistyped = Get-KNATRemoteRegistryValue -Context $context -SubKey 'SOFTWARE\Test\AppA' -ValueName 'EstimatedSize' -ValueType DWord
                }
            }
            $values.Name | Should BeExactly 'App A'
            ($null -eq $values.Missing) | Should Be $true
            ($null -eq $values.Mistyped) | Should Be $true
            { & (Get-Module KNAT) { Get-KNATRemoteRegistryValue -Context ([pscustomobject]@{ IsDisposed = $false }) -SubKey 'SOFTWARE\Test\AppC' -ValueName 'DisplayName' } } |
                Should Throw 'Registry GetStringValue returned 5 for SOFTWARE\Test\AppC\DisplayName.'
        }

        It 'returns no items for missing or empty multi-string values' {
            Mock -ModuleName KNAT Invoke-KNATCimRegistryMethod {
                switch ($ValueName) {
                    'Missing' { [pscustomobject]@{ ReturnValue = [uint32]2; sValue = $null } }
                    'Empty' { [pscustomobject]@{ ReturnValue = [uint32]0; sValue = $null } }
                    'Two' { [pscustomobject]@{ ReturnValue = [uint32]0; sValue = @('a', 'b') } }
                    default { [pscustomobject]@{ ReturnValue = [uint32]2147749893; sValue = $null } }
                }
            } -ParameterFilter { $MethodName -eq 'GetMultiStringValue' }
            $counts = & (Get-Module KNAT) {
                $context = [pscustomobject]@{ IsDisposed = $false }
                foreach ($name in @('Missing', 'Empty', 'Two')) {
                    @(Get-KNATCimRegistryMultiStringValue -Context $context -SubKey 'SOFTWARE\Test' -ValueName $name).Count
                }
            }
            ($counts -join ',') | Should Be '0,0,2'
            { & (Get-Module KNAT) { Get-KNATCimRegistryMultiStringValue -Context ([pscustomobject]@{ IsDisposed = $false }) -SubKey 'SOFTWARE\Test' -ValueName 'Other' } } |
                Should Throw 'Registry GetMultiStringValue returned 2147749893 for SOFTWARE\Test\Other.'
        }
    }

    Context 'Session inventory quser fallback' {
        Mock -ModuleName KNAT Initialize-KNATWtsApi { throw 'Terminal Services API disabled for this test.' }

        It 'keeps quser rows as raw text and reports the session counts as unknown' {
            Set-Content -LiteralPath (Join-Path $TestDrive 'quser-rows.cmd') -Encoding Ascii -Value @(
                '@echo off'
                'echo  USERNAME              SESSIONNAME        ID  STATE   IDLE TIME  LOGON TIME'
                'echo ^>test.user             console             1  Active      none   12/9/2026 9:00 AM'
                'echo  other.user            rdp-tcp#1           2  Disc           5   12/9/2026 9:30 AM'
                'exit /b 0'
            )
            Mock -ModuleName KNAT Join-Path { (Get-PSDrive -Name TestDrive).Root + '\quser-rows.cmd' } -ParameterFilter { $ChildPath -eq 'System32\quser.exe' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATSessionInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $result.Provider | Should Be 'QUserFallback'
            @($result.Data.Sessions).Count | Should Be 2
            ($result.Data.Sessions[0].RawText -match 'test\.user') | Should Be $true
            ($null -eq $result.Data.SessionCount) | Should Be $true
            ($null -eq $result.Data.ActiveSessionCount) | Should Be $true
            @($result.Data.RawSessionText).Count | Should Be 3
            (@($result.Data.Warnings).Count -gt 0) | Should Be $true
        }

        It 'treats the quser no-user exit as an empty session list' {
            Set-Content -LiteralPath (Join-Path $TestDrive 'quser-none.cmd') -Encoding Ascii -Value @(
                '@echo off'
                'echo No User exists for * 1>&2'
                'exit /b 1'
            )
            Mock -ModuleName KNAT Join-Path { (Get-PSDrive -Name TestDrive).Root + '\quser-none.cmd' } -ParameterFilter { $ChildPath -eq 'System32\quser.exe' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATSessionInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            @($result.Data.Sessions).Count | Should Be 0
            (@($result.Warnings) -contains 'quser.exe reported no interactive user sessions.') | Should Be $true
        }

        It 'fails when quser reports another error' {
            Set-Content -LiteralPath (Join-Path $TestDrive 'quser-error.cmd') -Encoding Ascii -Value @(
                '@echo off'
                'echo Error 0x000006BA enumerating sessionnames 1>&2'
                'exit /b 5'
            )
            Mock -ModuleName KNAT Join-Path { (Get-PSDrive -Name TestDrive).Root + '\quser-error.cmd' } -ParameterFilter { $ChildPath -eq 'System32\quser.exe' }
            { & (Get-Module KNAT) { param($Target) Get-KNATSessionInventoryTarget -Target $Target } (New-KNATInventoryTestTarget) } | Should Throw 'quser.exe returned exit code 5'
        }
    }

    Context 'Computer summary system drive' {
        Mock -ModuleName KNAT New-KNATCimQueryContext {
            $context = [pscustomobject]@{ Transport = 'LocalCim'; CimSession = $null; IsDisposed = $false }
            $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
            $context
        }
        Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
        Mock -ModuleName KNAT Get-KNATOperatingSystemInventoryTarget {
            [pscustomobject]@{ QueryCount = 2; Warnings = @(); Data = [pscustomobject]@{
                Caption = 'Test OS'; DisplayVersion = '24H2'; BuildNumber = '26100'; FullBuild = '26100.1'; UpdateBuildRevision = 1
                Architecture = '64-bit'; LastBoot = [datetime]::Now.AddDays(-1); Uptime = [timespan]::FromDays(1); SystemDrive = 'C:'
            } }
        }
        Mock -ModuleName KNAT Get-KNATNetworkInventoryTarget {
            [pscustomobject]@{ QueryCount = 2; Warnings = @(); Data = [pscustomobject]@{ PrimaryIPAddress = '10.20.30.40' } }
        }

        It 'returns Partial instead of failing when fixed-disk data is missing' {
            Mock -ModuleName KNAT Get-KNATHardwareInventoryTarget {
                [pscustomobject]@{ QueryCount = 5; Warnings = @('Fixed-disk data was unavailable.'); Data = [pscustomobject]@{
                    Manufacturer = 'Test'; Model = 'Model'; SerialNumber = 'S1'; TotalPhysicalMemoryBytes = [uint64]8GB; Processors = @(); FixedDisks = @()
                } }
            }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATComputerSummaryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $result.Data.InventoryState | Should Be 'Partial'
            ($null -eq $result.Data.SystemDriveFreePercent) | Should Be $true
        }

        It 'warns when the system drive is not in the fixed-disk inventory' {
            Mock -ModuleName KNAT Get-KNATHardwareInventoryTarget {
                [pscustomobject]@{ QueryCount = 5; Warnings = @(); Data = [pscustomobject]@{
                    Manufacturer = 'Test'; Model = 'Model'; SerialNumber = 'S1'; TotalPhysicalMemoryBytes = [uint64]8GB; Processors = @()
                    FixedDisks = @([pscustomobject]@{ DeviceId = 'D:'; SizeBytes = [uint64]100; FreeBytes = [uint64]50; FreePercent = 50 })
                } }
            }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATComputerSummaryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $result.Data.InventoryState | Should Be 'Partial'
            ($null -eq $result.Data.SystemDriveFreePercent) | Should Be $true
            (@($result.Warnings) -contains 'System drive C: was not found in the fixed-disk inventory.') | Should Be $true
        }

        It 'reports the system drive when it is present' {
            Mock -ModuleName KNAT Get-KNATHardwareInventoryTarget {
                [pscustomobject]@{ QueryCount = 5; Warnings = @(); Data = [pscustomobject]@{
                    Manufacturer = 'Test'; Model = 'Model'; SerialNumber = 'S1'; TotalPhysicalMemoryBytes = [uint64]8GB; Processors = @()
                    FixedDisks = @([pscustomobject]@{ DeviceId = 'C:'; SizeBytes = [uint64]100; FreeBytes = [uint64]40; FreePercent = 40 })
                } }
            }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATComputerSummaryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $result.Data.InventoryState | Should Be 'Complete'
            $result.Data.SystemDriveFreePercent | Should Be 40
        }
    }

    Context 'Empty CIM results under strict mode' {
        Mock -ModuleName KNAT Invoke-KNATCimQuery { }

        It 'reports a missing Win32_ComputerSystem row with a clear error' {
            { & (Get-Module KNAT) { param($Target) Get-KNATHardwareInventoryTarget -Target $Target } (New-KNATInventoryTestTarget) } | Should Throw 'Win32_ComputerSystem returned no data.'
        }

        It 'reports a missing Win32_OperatingSystem row with a clear error' {
            { & (Get-Module KNAT) { param($Target) Get-KNATOperatingSystemInventoryTarget -Target $Target } (New-KNATInventoryTestTarget) } | Should Throw 'Win32_OperatingSystem returned no data.'
        }

        It 'returns BitLocker CIM rows with unknown capacity when Win32_Volume has no match' {
            Mock -ModuleName KNAT New-KNATCimQueryContext {
                $context = [pscustomobject]@{ Transport = 'CimWSMan'; CimSession = $null; IsDisposed = $false }
                $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
                $context
            }
            Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
            Mock -ModuleName KNAT Invoke-KNATCimQuery {
                [pscustomobject]@{ DeviceID = '\\?\Volume{00000000-0000-0000-0000-000000000001}\'; DriveLetter = 'E:' }
            } -ParameterFilter { $ClassName -eq 'Win32_EncryptableVolume' }
            Mock -ModuleName KNAT Invoke-CimMethod { throw 'CIM methods are not available in this test.' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATBitLockerStatusTarget -Target $Target } (New-KNATInventoryTestTarget -IsLocal $false)
            @($result.Data.Volumes).Count | Should Be 1
            ($null -eq @($result.Data.Volumes)[0].CapacityBytes) | Should Be $true
            @($result.Data.Volumes)[0].VolumeType | Should Be 'Data'
        }
    }

    # Pester 3.4 keeps a mock made inside an It until its Context ends, so cases that need
    # different Get-Printer behaviour live in separate Contexts.
    Context 'Printer flags from PrintManagement' {
        Mock -ModuleName KNAT Get-Printer {
            [pscustomobject]@{ Name = 'Local Queue'; Type = 'Local'; DriverName = 'Test Driver'; PortName = 'PORTPROMPT:'; PrinterStatus = 'Normal'; JobCount = 0; Shared = $false; ShareName = $null; Published = $false; Comment = $null; Location = $null; RenderingMode = $null }
            [pscustomobject]@{ Name = '\\print01\Queue'; Type = 'Connection'; DriverName = 'Test Driver'; PortName = $null; PrinterStatus = 'Normal'; JobCount = 1; Shared = $false; ShareName = $null; Published = $false; Comment = $null; Location = $null; RenderingMode = $null }
        }

        It 'derives Local and Network from Type and reads Default and WorkOffline from Win32_Printer' {
            Mock -ModuleName KNAT Invoke-KNATCimQuery { [pscustomobject]@{ Name = 'Local Queue'; Default = $true; WorkOffline = $false } } -ParameterFilter { $ClassName -eq 'Win32_Printer' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATPrinterInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $localQueue = @($result.Data.Printers | Where-Object { $_.Name -eq 'Local Queue' })[0]
            $connection = @($result.Data.Printers | Where-Object { $_.Name -eq '\\print01\Queue' })[0]
            $localQueue.Local | Should Be $true
            $localQueue.Network | Should Be $false
            $localQueue.Default | Should Be $true
            $localQueue.WorkOffline | Should Be $false
            $connection.Local | Should Be $false
            $connection.Network | Should Be $true
            ($null -eq $connection.Default) | Should Be $true
            ($null -eq $connection.WorkOffline) | Should Be $true
            $result.QueryCount | Should Be 2
        }

        It 'reports unknown flags and a warning when Win32_Printer cannot be read' {
            Mock -ModuleName KNAT Invoke-KNATCimQuery { throw 'Win32_Printer is not available in this test.' } -ParameterFilter { $ClassName -eq 'Win32_Printer' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATPrinterInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $localQueue = @($result.Data.Printers | Where-Object { $_.Name -eq 'Local Queue' })[0]
            $localQueue.Local | Should Be $true
            ($null -eq $localQueue.Default) | Should Be $true
            ($null -eq $localQueue.WorkOffline) | Should Be $true
            @($result.Warnings | Where-Object { $_ -like 'Default and WorkOffline printer flags are unavailable*' }).Count | Should Be 1
        }

        It 'reports Default as unknown for a remote computer' {
            Mock -ModuleName KNAT New-KNATCimQueryContext {
                $context = [pscustomobject]@{ Transport = 'CimWSMan'; CimSession = $null; IsDisposed = $false }
                $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
                $context
            }
            Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
            Mock -ModuleName KNAT Invoke-KNATCimQuery { [pscustomobject]@{ Name = 'Local Queue'; Default = $true; WorkOffline = $true } } -ParameterFilter { $ClassName -eq 'Win32_Printer' }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATPrinterInventoryTarget -Target $Target } (New-KNATInventoryTestTarget -IsLocal $false)
            $localQueue = @($result.Data.Printers | Where-Object { $_.Name -eq 'Local Queue' })[0]
            ($null -eq $localQueue.Default) | Should Be $true
            $localQueue.WorkOffline | Should Be $true
        }
    }

    Context 'Print CIM fallbacks use real class properties' {
        # Forces the local Win32_Printer and Win32_PrintJob fallback queries (read-only, local CIM).
        Mock -ModuleName KNAT Get-Printer { throw 'PrintManagement is disabled for this test.' }

        It 'uses only real Win32_Printer properties in the local CIM fallback' {
            $result = & (Get-Module KNAT) { param($Target) Get-KNATPrinterInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $result.Data.Source | Should Be 'CIM.Win32_Printer'
        }

        It 'uses only real Win32_PrintJob properties in the local CIM fallback' {
            $result = & (Get-Module KNAT) { param($Target) Get-KNATPrintJobInventoryTarget -Target $Target } (New-KNATInventoryTestTarget)
            $result.Data.Source | Should Be 'CIM.Win32_PrintJob'
        }
    }

    Context 'Print job submitted time' {
        Mock -ModuleName KNAT Get-Printer {
            # Get-PrintJob -PrinterObject binds only a CimInstance; a client-only instance stays in memory.
            New-CimInstance -ClassName 'MSFT_Printer' -Namespace 'ROOT/StandardCimv2' -ClientOnly -Property @{ Name = 'Local Queue' }
        }

        It 'reads SubmittedTime from PrintManagement print jobs' {
            Mock -ModuleName KNAT Get-PrintJob {
                [pscustomobject]@{ Name = 'Local Queue, 7'; PrinterName = 'Local Queue'; ID = 7; JobId = $null; DocumentName = 'Test document'; UserName = 'test.user'; JobStatus = 'Normal'; Status = $null; TotalPages = 1; PagesPrinted = 0; Size = 1024; SubmittedTime = [datetime]'2026-01-02T03:04:05' }
            }
            $result = & (Get-Module KNAT) { param($Target) Get-KNATPrintJobInventoryTarget -Target $Target -PrinterName @('Local Queue') } (New-KNATInventoryTestTarget)
            $job = @($result.Data.Jobs)[0]
            $job.SubmittedAt | Should Be ([datetime]'2026-01-02T03:04:05')
        }
    }

    It 'returns no rows for a local network-connection filter without a match' {
        $result = @(Get-KNATNetworkConnection '.' -Protocol Tcp -LocalPort 1 -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        $result.Succeeded | Should Be $true
        $result.Data.ConnectionCount | Should Be 0
    }

    It 'reads local logon events when no event type is selected' {
        $result = @(Get-KNATLogonEvent '.' -StartTime ([datetime]::Now.AddMinutes(-5)) -MaxEvents 5 -ThrottleLimit 1 -OperationRoot $script:InventoryRoot)[0]
        if ($result.Succeeded) {
            $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.LogonEventInventory'
            (@($result.Data.EventTypes) -contains 'SuccessfulLogon') | Should Be $true
        }
        else {
            # Without Security-log rights the target fails for access, never for the event-type list.
            $result.Status | Should Be 'AccessDenied'
        }
    }

    # CIM time budget. The contexts are test doubles: a fake Clock reports the elapsed time,
    # and Get-CimInstance / Invoke-CimMethod are mocked, so nothing is queried.
    function New-KNATBudgetTestContext {
        param([double]$ElapsedSeconds = 10, [int]$TimeoutSeconds = 60, [bool]$WithClock = $true)
        $context = [pscustomobject]@{
            ComputerName = 'knat-test-remote.invalid'; CimSession = $null; OwnsSession = $false
            Transport = 'LocalCim'; TimeoutSeconds = $TimeoutSeconds; IsDisposed = $false
        }
        if ($WithClock) {
            Add-Member -InputObject $context -MemberType NoteProperty -Name Clock -Value ([pscustomobject]@{ Elapsed = [timespan]::FromSeconds($ElapsedSeconds) })
        }
        $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
        $context
    }

    Context 'CIM time budget helper' {
        It 'starts a clock in each new CIM query context' {
            $context = & (Get-Module KNAT) { param($Target) New-KNATCimQueryContext -Target $Target -TimeoutSeconds 45 } (New-KNATInventoryTestTarget)
            ($context.Clock -is [Diagnostics.Stopwatch]) | Should Be $true
            $context.Clock.IsRunning | Should Be $true
            $context.TimeoutSeconds | Should Be 45
        }

        It 'returns the remaining whole seconds of the budget' {
            $timeout = & (Get-Module KNAT) { param($Context) Get-KNATCimOperationTimeout -Context $Context } (New-KNATBudgetTestContext -ElapsedSeconds 10.4 -TimeoutSeconds 60)
            ($timeout -is [uint32]) | Should Be $true
            $timeout | Should Be 50
        }

        It 'returns nothing for a context without a clock' {
            $timeout = & (Get-Module KNAT) { param($Context) Get-KNATCimOperationTimeout -Context $Context } (New-KNATBudgetTestContext -WithClock $false)
            ($null -eq $timeout) | Should Be $true
        }

        It 'throws a TimeoutException when the budget is used up' {
            $caught = & (Get-Module KNAT) {
                param($Context)
                try { $null = Get-KNATCimOperationTimeout -Context $Context; $null } catch { $_.Exception }
            } (New-KNATBudgetTestContext -ElapsedSeconds 61 -TimeoutSeconds 60)
            ($caught -is [System.TimeoutException]) | Should Be $true
            $caught.Message | Should Be 'CIM time budget of 60 seconds for knat-test-remote.invalid was used up; the operation timed out.'
        }
    }

    Context 'CIM queries use the remaining time budget' {
        Mock -ModuleName KNAT Get-CimInstance { [pscustomobject]@{ Timeout = $OperationTimeoutSec } }

        It 'passes the remaining budget as OperationTimeoutSec' {
            $row = & (Get-Module KNAT) { param($Context) Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_OperatingSystem' } (New-KNATBudgetTestContext -ElapsedSeconds 10 -TimeoutSeconds 60)
            ($null -ne $row.Timeout) | Should Be $true
            $row.Timeout | Should Be 50
        }

        It 'keeps the earlier call shape for a context without a clock' {
            $row = & (Get-Module KNAT) { param($Context) Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_OperatingSystem' } (New-KNATBudgetTestContext -WithClock $false)
            # An unbound [uint32] parameter reads as 0 inside a Pester 3.4 mock; the budget is never 0.
            $row.Timeout | Should Be 0
        }

        It 'does not start a query when the budget is used up' {
            $caught = & (Get-Module KNAT) {
                param($Context)
                try { $null = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_BIOS'; $null } catch { $_.Exception }
            } (New-KNATBudgetTestContext -ElapsedSeconds 75 -TimeoutSeconds 60)
            ($caught -is [System.TimeoutException]) | Should Be $true
            Assert-MockCalled Get-CimInstance -ModuleName KNAT -Times 0 -Exactly -ParameterFilter { $ClassName -eq 'Win32_BIOS' }
        }
    }

    Context 'CIM WBEM_S_TIMEDOUT errors' {
        Mock -ModuleName KNAT Get-CimInstance {
            $hresult = if ($ClassName -eq 'Win32_Slow') { '0x40004' } else { '0x80041010' }
            $exception = New-Object Microsoft.Management.Infrastructure.CimException -ArgumentList 'Synthetic CIM failure.'
            throw (New-Object System.Management.Automation.ErrorRecord -ArgumentList @(
                $exception, "HRESULT $hresult,Microsoft.Management.Infrastructure.CimCmdlets.GetCimInstanceCommand",
                [System.Management.Automation.ErrorCategory]::OperationTimeout, $null))
        }

        It 'reports WBEM_S_TIMEDOUT as a TimeoutException' {
            $caught = & (Get-Module KNAT) {
                param($Context)
                try { $null = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Slow'; $null } catch { $_.Exception }
            } (New-KNATBudgetTestContext)
            ($caught -is [System.TimeoutException]) | Should Be $true
            ($caught.Message -match 'timed out') | Should Be $true
            ($caught.InnerException.GetType().FullName) | Should Be 'Microsoft.Management.Infrastructure.CimException'
        }

        It 'rethrows other CIM errors unchanged' {
            $caught = & (Get-Module KNAT) {
                param($Context)
                try { $null = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Missing'; $null } catch { $_ }
            } (New-KNATBudgetTestContext)
            $caught.Exception.GetType().FullName | Should Be 'Microsoft.Management.Infrastructure.CimException'
            ([string]$caught.FullyQualifiedErrorId -like 'HRESULT 0x80041010*') | Should Be $true
        }
    }

    Context 'CIM method calls use the remaining time budget' {
        Mock -ModuleName KNAT Invoke-CimMethod { [pscustomobject]@{ ReturnValue = [uint32]0; sValue = 'TEST-PC'; sNames = @('RebootPending') } }

        It 'passes the budget to registry method calls' {
            $null = & (Get-Module KNAT) { param($Context) Invoke-KNATCimRegistryMethod -Context $Context -MethodName EnumKey -SubKey 'SOFTWARE\Test' } (New-KNATBudgetTestContext -ElapsedSeconds 20 -TimeoutSeconds 60)
            Assert-MockCalled Invoke-CimMethod -ModuleName KNAT -Times 1 -Exactly -ParameterFilter { $MethodName -eq 'EnumKey' -and $OperationTimeoutSec -eq 40 }
        }

        It 'passes the budget to registry value reads' {
            $value = & (Get-Module KNAT) { param($Context) Get-KNATCimRegistryValue -Context $Context -SubKey 'SOFTWARE\Test' -ValueName 'Name' } (New-KNATBudgetTestContext -ElapsedSeconds 30 -TimeoutSeconds 60)
            $value | Should Be 'TEST-PC'
            Assert-MockCalled Invoke-CimMethod -ModuleName KNAT -Times 1 -Exactly -ParameterFilter { $MethodName -eq 'GetStringValue' -and $OperationTimeoutSec -eq 30 }
        }

        It 'passes the budget to the ConfigMgr restart check' {
            Mock -ModuleName KNAT Test-KNATCimRegistryKey { $false }
            Mock -ModuleName KNAT Get-KNATCimRegistryMultiStringValue { }
            Mock -ModuleName KNAT Get-KNATCimRegistryValue { 'TEST-PC' }
            $result = & (Get-Module KNAT) { param($Target, $Context) Get-KNATPendingRestartTarget -Target $Target -Context $Context } (New-KNATInventoryTestTarget) (New-KNATBudgetTestContext -ElapsedSeconds 5 -TimeoutSeconds 60)
            (@($result.Data.SourcesChecked) -contains 'ConfigMgr') | Should Be $true
            Assert-MockCalled Invoke-CimMethod -ModuleName KNAT -Times 1 -Exactly -ParameterFilter { $MethodName -eq 'DetermineIfRebootPending' -and $OperationTimeoutSec -eq 55 }
        }
    }

    Context 'Process owner lookups use the remaining time budget' {
        Mock -ModuleName KNAT Invoke-KNATCimQuery {
            New-CimInstance -ClassName 'Win32_Process' -Namespace 'root/cimv2' -ClientOnly -Property @{
                Name = 'test.exe'; ProcessId = [uint32]4242; ParentProcessId = [uint32]4; SessionId = [uint32]1
                ExecutablePath = 'C:\Test\test.exe'; CreationDate = [datetime]'2026-01-02T03:04:05'
                WorkingSetSize = [uint64]1024; PrivatePageCount = [uint64]2048; ThreadCount = [uint32]3
                HandleCount = [uint32]10; Priority = [uint32]8
            }
        }
        Mock -ModuleName KNAT Invoke-CimMethod { [pscustomobject]@{ ReturnValue = [uint32]0; User = 'test.user'; Domain = 'TEST' } } -ParameterFilter { $MethodName -eq 'GetOwner' }

        It 'passes the budget to GetOwner' {
            $result = & (Get-Module KNAT) { param($Target, $Context) Get-KNATProcessInventoryTarget -Target $Target -IncludeOwner $true -Context $Context } (New-KNATInventoryTestTarget) (New-KNATBudgetTestContext -ElapsedSeconds 15 -TimeoutSeconds 60)
            @($result.Data.Processes)[0].Owner | Should Be 'TEST\test.user'
            @($result.Warnings).Count | Should Be 0
            Assert-MockCalled Invoke-CimMethod -ModuleName KNAT -Times 1 -Exactly -ParameterFilter { $MethodName -eq 'GetOwner' -and $OperationTimeoutSec -eq 45 }
        }
    }

    Context 'Network connection owner lookups use the remaining time budget' {
        Mock -ModuleName KNAT Get-NetTCPConnection {
            [pscustomobject]@{
                State = 'Established'; LocalAddress = '127.0.0.1'; LocalPort = [uint16]50000
                RemoteAddress = '127.0.0.1'; RemotePort = [uint16]443; OwningProcess = [uint32]4242
                CreationTime = [datetime]'2026-01-02T03:04:05'; AppliedSetting = $null
            }
        }
        Mock -ModuleName KNAT Invoke-KNATCimQuery {
            New-CimInstance -ClassName 'Win32_Process' -Namespace 'root/cimv2' -ClientOnly -Property @{
                Name = 'test.exe'; ProcessId = [uint32]4242
            }
        }
        Mock -ModuleName KNAT Invoke-CimMethod { [pscustomobject]@{ ReturnValue = [uint32]0; User = 'test.user'; Domain = 'TEST' } } -ParameterFilter { $MethodName -eq 'GetOwner' }

        It 'passes the budget to GetOwner' {
            $result = & (Get-Module KNAT) {
                param($Target, $Context)
                Get-KNATNetworkConnectionInventoryTarget -Target $Target -Protocol Tcp -IncludeOwner $true -Context $Context
            } (New-KNATInventoryTestTarget) (New-KNATBudgetTestContext -ElapsedSeconds 15 -TimeoutSeconds 60)
            @($result.Data.Connections).Count | Should Be 1
            @($result.Data.Connections)[0].ProcessName | Should Be 'test.exe'
            @($result.Data.Connections)[0].ProcessOwner | Should Be 'TEST\test.user'
            @($result.Warnings).Count | Should Be 0
            Assert-MockCalled Invoke-CimMethod -ModuleName KNAT -Times 1 -Exactly -ParameterFilter { $MethodName -eq 'GetOwner' -and $OperationTimeoutSec -eq 45 }
        }
    }

    Context 'Computer summary when operating-system and hardware inventory both fail' {
        Mock -ModuleName KNAT New-KNATCimQueryContext {
            $context = [pscustomobject]@{ Transport = 'CimWSMan'; CimSession = $null; IsDisposed = $false }
            $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
            $context
        }
        Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
        Mock -ModuleName KNAT Get-KNATOperatingSystemInventoryTarget { throw ' Access is denied. ' }
        Mock -ModuleName KNAT Get-KNATHardwareInventoryTarget { throw 'Access is denied.' }
        Mock -ModuleName KNAT Get-KNATNetworkInventoryTarget { throw 'The RPC server is unavailable.' }

        It 'keeps the unique causes in the failure message' {
            $message = & (Get-Module KNAT) {
                param($Target)
                try { $null = Get-KNATComputerSummaryTarget -Target $Target; $null } catch { $_.Exception.Message }
            } (New-KNATInventoryTestTarget -IsLocal $false)
            $message | Should BeExactly 'Operating-system and hardware inventory both failed. Access is denied.'
        }
    }

    # The inventory worker runs in its own runspace and imports the module again, so these cases
    # run a TestDrive collector script instead of mocks. They contact no computer.
    Context 'Inventory worker warnings and timeout classification' {
        $collectorPath = Join-Path (Get-PSDrive -Name TestDrive).Root 'Test-KNATInventoryHarnessCollector.ps1'
        $operationRoot = Join-Path (Get-PSDrive -Name TestDrive).Root 'Operations'
        $null = New-Item -Path $operationRoot -ItemType Directory -Force
        Set-Content -Path $collectorPath -Encoding Ascii -Value @'
param($Target, $TimeoutSeconds, $Mode)
switch ($Mode) {
    'Warn' { [pscustomobject]@{ Provider = 'Test'; Transport = 'Test'; Warnings = @('Fixed-disk data was unavailable.', ' ', $null); Data = [pscustomobject]@{ Name = 'Plain' } } }
    'OwnWarnings' { [pscustomobject]@{ Provider = 'Test'; Transport = 'Test'; Warnings = @('Collector warning.'); Data = [pscustomobject]@{ Name = 'Own'; CollectionWarnings = @('Own warning.') } } }
    'Clean' { [pscustomobject]@{ Provider = 'Test'; Transport = 'Test'; Warnings = @(); Data = [pscustomobject]@{ Name = 'Clean' } } }
    'TimeoutException' { throw (New-Object System.TimeoutException -ArgumentList 'The budget was used up.') }
    'WrappedTimeout' { throw (New-Object System.Management.Automation.MethodInvocationException -ArgumentList @('Exception calling the provider.', (New-Object System.TimeoutException -ArgumentList 'Inner budget was used up.'))) }
    'WinRM' { throw 'WinRM cannot complete the operation within the time specified. Check if the machine name is valid and is reachable over the network.' }
    'Other' { throw 'The provider failed.' }
}
'@
        $invokeHarness = {
            param($Mode)
            & (Get-Module KNAT) {
                param($Path, $Root, $RequestedMode)
                @(Invoke-KNATInventoryOperation -FunctionName 'Test-KNATInventoryHarness' -CollectorName $Path -InputObjects @('.') `
                    -CollectorParameters ([ordered]@{ Mode = $RequestedMode }) -ThrottleLimit 1 -TimeoutSeconds 60 -OperationRoot $Root)[0]
            } $collectorPath $operationRoot $Mode
        }

        It 'adds the collector warnings to data that has no warnings property' {
            $result = & $invokeHarness 'Warn'
            $result.Status | Should Be 'SucceededWithWarnings'
            @($result.Data.Warnings).Count | Should Be 1
            @($result.Data.Warnings)[0] | Should BeExactly 'Fixed-disk data was unavailable.'
        }

        It 'leaves data that reports its own CollectionWarnings unchanged' {
            $result = & $invokeHarness 'OwnWarnings'
            $result.Status | Should Be 'SucceededWithWarnings'
            ($null -eq $result.Data.PSObject.Properties['Warnings']) | Should Be $true
            @($result.Data.CollectionWarnings)[0] | Should BeExactly 'Own warning.'
        }

        It 'does not add a warnings property when there are no warnings' {
            $result = & $invokeHarness 'Clean'
            $result.Status | Should Be 'Succeeded'
            ($null -eq $result.Data.PSObject.Properties['Warnings']) | Should Be $true
        }

        It 'classifies a TimeoutException as TimedOut' {
            $result = & $invokeHarness 'TimeoutException'
            $result.Status | Should Be 'TimedOut'
            $result.Error.Category | Should Be 'Timeout'
        }

        It 'classifies a wrapped TimeoutException as TimedOut' {
            $result = & $invokeHarness 'WrappedTimeout'
            $result.Status | Should Be 'TimedOut'
        }

        It 'classifies the WinRM within-the-time-specified text as TimedOut' {
            $result = & $invokeHarness 'WinRM'
            $result.Status | Should Be 'TimedOut'
        }

        It 'keeps other failures as Failed' {
            $result = & $invokeHarness 'Other'
            $result.Status | Should Be 'Failed'
            $result.Error.Category | Should Be 'OperationFailed'
        }
    }
}

Describe 'KNAT 0.24.0 user profile inventory' {
    BeforeAll { Import-Module $moduleManifest -Force }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    Mock -ModuleName KNAT New-KNATCimQueryContext {
        $context = [pscustomobject]@{ CimSession = $null; Transport = 'WSMan'; IsDisposed = $false }
        $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
        $context
    }
    Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
    Mock -ModuleName KNAT Invoke-KNATCimQuery {
        @(
            [pscustomobject]@{ SID = 'S-1-5-18'; LocalPath = 'C:\WINDOWS\system32\config\systemprofile'; Loaded = $true; Special = $true; LastUseTime = $null; RoamingConfigured = $false; Status = 0 },
            [pscustomobject]@{ SID = 'S-1-5-21-1-2-3-1001'; LocalPath = 'C:\Users\1234567890'; Loaded = $false; Special = $false; LastUseTime = [datetime]::Now.AddDays(-40); RoamingConfigured = $false; Status = 0 },
            [pscustomobject]@{ SID = 'S-1-5-21-1-2-3-1002'; LocalPath = 'C:\Users\1234567891'; Loaded = $true; Special = $false; LastUseTime = [datetime]::Now.AddDays(-1); RoamingConfigured = $false; Status = 0 }
        )
    }

    It 'lists user profiles oldest first and leaves out system profiles' {
        $target = [pscustomobject]@{ ComputerName = 'KNAT-TEST-01'; IsLocal = $false; ValidationStatus = 'Valid'; EligibleForExecution = $true }
        $target.PSObject.TypeNames.Insert(0, 'KNAT.Target')
        $result = & (Get-Module KNAT) { param($Target) Get-KNATUserProfileTarget -Target $Target } $target
        $profiles = @($result.Data.Profiles)
        $profiles.Count | Should Be 2
        $profiles[0].FolderName | Should BeExactly '1234567890'
        $profiles[0].DaysSinceLastUse | Should Be 40
        $profiles[0].Loaded | Should Be $false
        $result.Data.LoadedCount | Should Be 1
        $withSpecial = & (Get-Module KNAT) { param($Target) Get-KNATUserProfileTarget -Target $Target -IncludeSpecial $true } $target
        @($withSpecial.Data.Profiles).Count | Should Be 3
    }
}
