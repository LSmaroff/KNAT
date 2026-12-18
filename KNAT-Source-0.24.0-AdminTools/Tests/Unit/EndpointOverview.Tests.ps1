#Requires -Version 5.1
# Get-KNATSignedInUser and Get-KNATEndpointOverview (0.23.0). Both commands are read-only.
# The only real calls are read-only queries of the local computer; Active Directory and remote
# computers are always replaced by mocks.

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function New-KNATEndpointOverviewTestConfiguration {
    param ([switch]$WithDomainProfile)
    & (Get-Module -Name KNAT) {
        param ($WithDomainProfile)
        $configuration = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
        if ($WithDomainProfile) {
            $configuration['ActiveDirectory']['domainProfiles'] = @(
                [ordered]@{ name = 'Corp'; domain = 'corp.example.mil'; searchBase = 'DC=corp,DC=example,DC=mil'; enabled = $true }
            )
            $configuration['ActiveDirectory']['defaultDomainProfile'] = 'Corp'
        }
        $configuration
    } ([bool]$WithDomainProfile)
}

function New-KNATEndpointOverviewTestTarget {
    param ([string]$ComputerName = 'KNAT-TEST-01', [bool]$IsLocal = $false)
    $target = [pscustomobject]@{
        InputValue           = $ComputerName
        ComputerName         = $ComputerName
        TargetType           = if ($IsLocal) { 'LocalComputer' } else { 'HostName' }
        IsLocal              = $IsLocal
        ValidationStatus     = 'Valid'
        EligibleForExecution = $true
    }
    $target.PSObject.TypeNames.Insert(0, 'KNAT.Target')
    $target
}

function New-KNATEndpointOverviewTestSession {
    param ([int]$SessionId, [string]$SessionName, [string]$State, [string]$UserName, [string]$Domain,
        [AllowNull()][object]$LogonTime = $null, [AllowNull()][object]$IdleTime = $null)
    [pscustomobject]@{
        ComputerName = 'KNAT-TEST-01'; SessionId = $SessionId; SessionName = $SessionName; State = $State
        IsActive = ($State -eq 'Active'); IsDisconnected = ($State -eq 'Disconnected'); IsConsole = ($SessionName -eq 'console')
        UserName = $UserName; Domain = $Domain
        AccountName = if ([string]::IsNullOrWhiteSpace($UserName)) { $null } else { '{0}\{1}' -f $Domain, $UserName }
        ClientName = ''; ClientAddress = $null; ProtocolType = [uint16]0; LogonTime = $LogonTime; IdleTime = $IdleTime
    }
}

# Stores what the mocks return. The mocks run in the module, so the state lives there.
function Set-KNATEndpointOverviewTestState {
    param ([hashtable]$State)
    & (Get-Module -Name KNAT) { param ($State) $script:KNATEndpointOverviewTest = $State } $State
}

function New-KNATEndpointOverviewTestState {
    $logon = [datetime]'2026-12-14T08:00:00'
    $state = @{
        Sessions       = @(
            (New-KNATEndpointOverviewTestSession -SessionId 0 -SessionName 'Services' -State 'Disconnected' -UserName '' -Domain '')
            (New-KNATEndpointOverviewTestSession -SessionId 1 -SessionName 'console' -State 'Active' -UserName 'jdoe' -Domain 'CORP' -LogonTime $logon)
            (New-KNATEndpointOverviewTestSession -SessionId 2 -SessionName '' -State 'Disconnected' -UserName 'asmith' -Domain 'CORP' -LogonTime $logon -IdleTime ([timespan]::FromMinutes(42)))
            (New-KNATEndpointOverviewTestSession -SessionId 3 -SessionName 'rdp-tcp#4' -State 'Active' -UserName 'localadmin' -Domain 'KNAT-TEST-01')
            (New-KNATEndpointOverviewTestSession -SessionId 65536 -SessionName 'rdp-tcp' -State 'Listen' -UserName '' -Domain '')
        )
        SessionProvider = 'TerminalServicesApi'
        SessionWarnings = @()
        SessionError   = $null
        DirectoryRows  = @(
            [ordered]@{ sAMAccountName = @('jdoe'); displayName = @('Doe, Jane A'); title = @('Systems Administrator') }
            [ordered]@{ sAMAccountName = @('asmith'); displayName = @('Smith, Alex'); title = @() }
        )
        DirectoryError = $null
        DirectoryFilters = (New-Object System.Collections.ArrayList)
        DirectoryTimeouts = (New-Object System.Collections.ArrayList)
        ContextError   = $null
        OperatingSystem = [pscustomobject]@{
            Caption = 'Microsoft Windows 11 Enterprise'; DisplayVersion = '24H2'; Version = [version]'10.0.26100'; FullBuild = '26100.4652'
            LastBoot = [datetime]'2026-12-11T04:00:00'; Uptime = (New-TimeSpan -Days 3 -Hours 4 -Minutes 30)
        }
        OperatingSystemError = $null
        Hardware       = [pscustomobject]@{ Manufacturer = 'Dell Inc.'; Model = 'Latitude 7450'; SerialNumber = 'ABC1234'; Domain = 'corp.example.mil' }
        HardwareError  = $null
        ComputerSystem = [pscustomobject]@{ DNSHostName = 'knat-test-01'; Domain = 'corp.example.mil'; PartOfDomain = $true }
        ComputerSystemError = $null
        PendingRestartState = 'NotPending'
        PendingRestartError = $null
    }
    Set-KNATEndpointOverviewTestState -State $state
    $state
}

function Get-KNATEndpointOverviewTestError {
    param ([Parameter(Mandatory)][scriptblock]$ScriptBlock)
    try { $null = & $ScriptBlock } catch { return $_ }
    return $null
}

Describe 'KNAT signed-in users and endpoint overview (local computer)' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:OverviewRoot = Join-Path ([IO.Path]::GetTempPath()) ('KNAT-Pester-Overview-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:OverviewRoot -ItemType Directory -Force
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
        if (Test-Path $script:OverviewRoot) { Remove-Item $script:OverviewRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    # The operator's Documents\KNAT folder must never be read or written by a unit test.
    Mock -ModuleName KNAT Get-KNATDataRoot { throw 'The endpoint overview tests must not use the operator data root.' }

    It 'exports the four endpoint commands with help, 94 commands in total' {
        foreach ($name in @('Get-KNATSignedInUser', 'Get-KNATEndpointOverview', 'Invoke-KNATEndpointAction', 'Start-KNATRemoteConsole')) {
            $command = Get-Command -Module KNAT -Name $name -ErrorAction SilentlyContinue
            ($null -ne $command) | Should Be $true
            $help = Get-Help -Name $name
            $help.Synopsis | Should Not BeNullOrEmpty
            (($help.Description | Out-String).Trim().Length -gt 40) | Should Be $true
        }
        @((Get-Module -Name KNAT).ExportedFunctions.Keys).Count | Should Be 94
        $manifest = Import-PowerShellDataFile -LiteralPath $moduleManifest
        @($manifest.FunctionsToExport).Count | Should Be 94
    }

    It 'keeps the endpoint helpers private' {
        foreach ($name in @(
                'Get-KNATSignedInUserReport', 'Resolve-KNATSignedInUserDirectoryInfo', 'Get-KNATEndpointOverviewTarget',
                'Get-KNATEndpointActionDefinition', 'Invoke-KNATEndpointCimMethod', 'Start-KNATConsoleProcess',
                'Invoke-KNATEndpointActionCore', 'Request-KNATEndpointActionConfirmation', 'ConvertTo-KNATUptimeText')) {
            ($null -eq (Get-Command -Module KNAT -Name $name -ErrorAction SilentlyContinue)) | Should Be $true
            ($null -ne (& (Get-Module KNAT) { param ($n) Get-Command -Name $n -CommandType Function -ErrorAction SilentlyContinue } $name)) | Should Be $true
        }
    }

    It 'reports the signed-in users of the local computer' {
        $report = Get-KNATSignedInUser -ComputerName '.' -SkipDirectoryLookup
        $report.PSObject.TypeNames[0] | Should Be 'KNAT.SignedInUserReport'
        $report.SchemaVersion | Should Be '1.0'
        $report.ComputerName | Should Be $env:COMPUTERNAME.ToUpperInvariant()
        $report.Reachable | Should Be $true
        $report.DirectoryLookup | Should Be 'Skipped'
        ($report.RetrievedAt -is [datetimeoffset]) | Should Be $true
        foreach ($name in @('ComputerName', 'Reachable', 'Sessions', 'SignedInCount', 'ActiveCount', 'DirectoryLookup', 'Warnings', 'RetrievedAt')) {
            ($null -ne $report.PSObject.Properties[$name]) | Should Be $true
        }
        if ($report.CollectionProvider -eq 'TerminalServicesApi') {
            $report.SignedInCount | Should Be @($report.Sessions).Count
            ($report.ActiveCount -le $report.SignedInCount) | Should Be $true
        }
        foreach ($session in @($report.Sessions)) {
            $session.PSObject.TypeNames[0] | Should Be 'KNAT.SignedInUser'
            foreach ($name in @('UserName', 'Domain', 'SessionId', 'SessionName', 'State', 'LogonTime', 'IdleTime', 'DisplayName', 'Title')) {
                ($null -ne $session.PSObject.Properties[$name]) | Should Be $true
            }
            ($null -eq $session.DisplayName) | Should Be $true
        }
    }

    It 'adds the logon time to local session records and bounds the enumeration' {
        $result = & (Get-Module KNAT) { param ($t) Get-KNATSessionInventoryTarget -Target $t -TimeoutSeconds 30 } (@(Resolve-KNATTarget -InputObject '.')[0])
        foreach ($session in @($result.Data.Sessions)) {
            ($null -ne $session.PSObject.Properties['LogonTime']) | Should Be $true
            ($null -ne $session.PSObject.Properties['IdleTime']) | Should Be $true
        }
        if ($result.Provider -eq 'TerminalServicesApi') {
            $bounded = [KNAT.Native.WtsApi].GetMethod('Enumerate', [type[]]@([string], [bool], [int]))
            ($null -ne $bounded) | Should Be $true
            foreach ($session in @($result.Data.Sessions | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.UserName) -and $_.State -eq 'Active' })) {
                ($session.LogonTime -is [datetime]) | Should Be $true
                ($session.LogonTime -le [datetime]::Now.AddMinutes(5)) | Should Be $true
            }
        }
        $collector = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Inventory\Get-KNATSessionInventoryTarget.ps1'))
        $collector | Should Match 'enumerationTimeoutMilliseconds'
    }

    It 'rejects a computer name that is not a valid target' {
        foreach ($name in @('bad;name', "pc'; calc", 'a b', '10.1.2.3')) {
            $failure = Get-KNATEndpointOverviewTestError { Get-KNATSignedInUser -ComputerName $name -SkipDirectoryLookup }
            ($null -ne $failure) | Should Be $true
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_INVALID_TARGET'
        }
    }

    It 'collects the overview of the local computer through the inventory pattern' {
        $result = @(Get-KNATEndpointOverview '.' -SkipDirectoryLookup -OperationRoot $script:OverviewRoot)[0]
        $result.PSObject.TypeNames[0] | Should Be 'KNAT.TargetResult'
        $result.Function | Should Be 'Get-KNATEndpointOverview'
        $result.Succeeded | Should Be $true
        $result.ReadOnly | Should Be $true
        $result.StateChanging | Should Be $false
        $result.Changed | Should Be $false
        $data = $result.Data
        $data.PSObject.TypeNames[0] | Should Be 'KNAT.EndpointOverview'
        foreach ($name in @(
                'ComputerName', 'DnsHostName', 'Domain', 'Reachable', 'OperatingSystem', 'OsVersion', 'OsBuild', 'LastBoot',
                'Uptime', 'UptimeText', 'PendingRestart', 'Manufacturer', 'Model', 'SerialNumber', 'SignedInUsers',
                'SignedInCount', 'Warnings', 'CollectedAt')) {
            ($null -ne $data.PSObject.Properties[$name]) | Should Be $true
        }
        $data.ComputerName | Should Be $env:COMPUTERNAME.ToUpperInvariant()
        $data.Reachable | Should Be $true
        $data.OperatingSystem | Should Not BeNullOrEmpty
        $data.OsBuild | Should Match '^\d+'
        ($data.Uptime -is [timespan]) | Should Be $true
        $data.UptimeText | Should Match '^\d+ (d \d+ h|h \d+ min|min)$'
        ($null -eq $data.PendingRestart -or $data.PendingRestart -is [bool]) | Should Be $true
        $data.DirectoryLookup | Should Be 'Skipped'

        $operation = Get-KNATOperation -OperationId $result.OperationId -OperationRoot $script:OverviewRoot
        $operation.Function | Should Be 'Get-KNATEndpointOverview'
        $operation.Category | Should Be 'Inventory'
        $operation.ReadOnly | Should Be $true
        $operation.Status | Should Be 'Completed'
    }

    It 'takes exactly one computer' {
        $failure = Get-KNATEndpointOverviewTestError { Get-KNATEndpointOverview -InputObject @('.', 'KNAT-TEST-01') -SkipDirectoryLookup -OperationRoot $script:OverviewRoot }
        $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_SINGLE_TARGET_REQUIRED'
    }

    It 'formats uptime as two units' {
        $cases = @(
            @((New-TimeSpan -Days 3 -Hours 4 -Minutes 59), '3 d 4 h'),
            @((New-TimeSpan -Days 1), '1 d 0 h'),
            @((New-TimeSpan -Days 120 -Hours 23), '120 d 23 h'),
            @((New-TimeSpan -Hours 5 -Minutes 7), '5 h 7 min'),
            @((New-TimeSpan -Minutes 42 -Seconds 50), '42 min'),
            @([timespan]::Zero, '0 min')
        )
        foreach ($case in $cases) {
            (& (Get-Module KNAT) { param ($u) ConvertTo-KNATUptimeText -Uptime $u } $case[0]) | Should Be $case[1]
        }
        ($null -eq (& (Get-Module KNAT) { ConvertTo-KNATUptimeText -Uptime $null })) | Should Be $true
        ($null -eq (& (Get-Module KNAT) { ConvertTo-KNATUptimeText -Uptime ([timespan]::FromMinutes(-5)) })) | Should Be $true
    }
}

Describe 'KNAT signed-in users and endpoint overview (mocked endpoint)' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # Tripwires: nothing in this block may reach the network, a domain controller, or the
    # operator's Documents\KNAT folder.
    Mock -ModuleName KNAT Get-KNATDataRoot { throw 'The endpoint overview tests must not use the operator data root.' }
    Mock -ModuleName KNAT New-CimSession { throw 'New-CimSession tripwire: a remote CIM session was attempted.' }
    Mock -ModuleName KNAT Invoke-KNATADModuleSearch { throw 'ActiveDirectory module tripwire.' }
    Mock -ModuleName KNAT Select-KNATADProvider { , 'NativeLdap' }

    Mock -ModuleName KNAT Get-KNATSessionInventoryTarget {
        $state = $script:KNATEndpointOverviewTest
        if ($null -ne $state.SessionError) { throw [string]$state.SessionError }
        $data = [pscustomobject]@{ Sessions = @($state.Sessions) }
        [pscustomobject]@{ Provider = [string]$state.SessionProvider; Transport = 'RemoteWTS'; Data = $data; Warnings = @($state.SessionWarnings) }
    }
    Mock -ModuleName KNAT Invoke-KNATNativeLdapSearch {
        $state = $script:KNATEndpointOverviewTest
        $null = $state.DirectoryFilters.Add([string]$LdapFilter)
        $null = $state.DirectoryTimeouts.Add([int]$DomainProfile.ClientTimeoutSeconds)
        if ($null -ne $state.DirectoryError) { throw [string]$state.DirectoryError }
        foreach ($row in @($state.DirectoryRows)) {
            if ($LdapFilter -match [regex]::Escape('(sAMAccountName=' + [string]$row['sAMAccountName'][0] + ')')) { $row }
        }
    }
    Mock -ModuleName KNAT New-KNATCimQueryContext {
        $state = $script:KNATEndpointOverviewTest
        if ($null -ne $state.ContextError) { throw [string]$state.ContextError }
        $context = [pscustomobject]@{ ComputerName = [string]$Target.ComputerName; Transport = 'CimWSMan'; CimSession = $null; IsDisposed = $false }
        $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
        $context
    }
    Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
    Mock -ModuleName KNAT Get-KNATOperatingSystemInventoryTarget {
        $state = $script:KNATEndpointOverviewTest
        if ($null -ne $state.OperatingSystemError) { throw [string]$state.OperatingSystemError }
        [pscustomobject]@{ QueryCount = 6; Warnings = @(); Data = $state.OperatingSystem }
    }
    Mock -ModuleName KNAT Get-KNATHardwareInventoryTarget {
        $state = $script:KNATEndpointOverviewTest
        if ($null -ne $state.HardwareError) { throw [string]$state.HardwareError }
        [pscustomobject]@{ QueryCount = 6; Warnings = @(); Data = $state.Hardware }
    }
    Mock -ModuleName KNAT Invoke-KNATCimQuery {
        $state = $script:KNATEndpointOverviewTest
        if ($ClassName -ne 'Win32_ComputerSystem') { throw "Unexpected CIM query for $ClassName." }
        if ($null -ne $state.ComputerSystemError) { throw [string]$state.ComputerSystemError }
        $state.ComputerSystem
    }
    Mock -ModuleName KNAT Get-KNATPendingRestartTarget {
        $state = $script:KNATEndpointOverviewTest
        if ($null -ne $state.PendingRestartError) { throw [string]$state.PendingRestartError }
        [pscustomobject]@{ QueryCount = 5; Warnings = @(); Data = [pscustomobject]@{ State = [string]$state.PendingRestartState; IsPending = ($state.PendingRestartState -eq 'Pending') } }
    }

    Context 'Signed-in report with Active Directory' {
        It 'keeps every session that has a user and resolves domain accounts in one search' {
            $state = New-KNATEndpointOverviewTestState
            $configuration = New-KNATEndpointOverviewTestConfiguration -WithDomainProfile
            $report = Get-KNATSignedInUser -ComputerName 'knat-test-01' -Configuration $configuration
            $report.PSObject.TypeNames[0] | Should Be 'KNAT.SignedInUserReport'
            $report.ComputerName | Should Be 'KNAT-TEST-01'
            $report.Reachable | Should Be $true
            @($report.Sessions).Count | Should Be 3
            $report.SignedInCount | Should Be 3
            $report.ActiveCount | Should Be 2
            $report.DirectoryLookup | Should Be 'Resolved'
            @($report.Warnings).Count | Should Be 0

            $jane = @($report.Sessions | Where-Object UserName -eq 'jdoe')[0]
            $jane.PSObject.TypeNames[0] | Should Be 'KNAT.SignedInUser'
            $jane.Domain | Should Be 'CORP'
            $jane.SessionId | Should Be 1
            $jane.SessionName | Should Be 'console'
            $jane.State | Should Be 'Active'
            $jane.DisplayName | Should Be 'Doe, Jane A'
            $jane.Title | Should Be 'Systems Administrator'
            $jane.LogonTime | Should Be ([datetime]'2026-12-14T08:00:00')
            ($null -eq $jane.IdleTime) | Should Be $true
            $jane.IsLocalAccount | Should Be $false

            $alex = @($report.Sessions | Where-Object UserName -eq 'asmith')[0]
            $alex.State | Should Be 'Disconnected'
            $alex.DisplayName | Should Be 'Smith, Alex'
            ($null -eq $alex.Title) | Should Be $true
            $alex.IdleTime | Should Be ([timespan]::FromMinutes(42))

            $local = @($report.Sessions | Where-Object UserName -eq 'localadmin')[0]
            $local.IsLocalAccount | Should Be $true
            ($null -eq $local.DisplayName) | Should Be $true
            ($null -eq $local.Title) | Should Be $true

            $state.DirectoryFilters.Count | Should Be 1
            $state.DirectoryFilters[0] | Should Be '(&(objectCategory=person)(objectClass=user)(|(sAMAccountName=jdoe)(sAMAccountName=asmith)))'
            Assert-MockCalled Get-KNATDataRoot -ModuleName KNAT -Times 0 -Exactly -Scope It
        }

        It 'reports Partial and names the accounts that Active Directory does not have' {
            $state = New-KNATEndpointOverviewTestState
            $state.DirectoryRows = @($state.DirectoryRows | Where-Object { $_['sAMAccountName'][0] -eq 'jdoe' })
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -Configuration (New-KNATEndpointOverviewTestConfiguration -WithDomainProfile)
            $report.DirectoryLookup | Should Be 'Partial'
            @($report.Sessions | Where-Object UserName -eq 'jdoe')[0].DisplayName | Should Be 'Doe, Jane A'
            ($null -eq @($report.Sessions | Where-Object UserName -eq 'asmith')[0].DisplayName) | Should Be $true
            (@($report.Warnings) -join ' ') | Should Match 'no user named asmith'
            $report.SignedInCount | Should Be 3
        }

        It 'reports Unavailable, keeps the users, and does not throw when Active Directory cannot be searched' {
            $state = New-KNATEndpointOverviewTestState
            $state.DirectoryError = 'The LDAP server is unavailable.'
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -Configuration (New-KNATEndpointOverviewTestConfiguration -WithDomainProfile)
            $report.Reachable | Should Be $true
            $report.DirectoryLookup | Should Be 'Unavailable'
            $report.SignedInCount | Should Be 3
            foreach ($session in @($report.Sessions)) {
                ($null -eq $session.DisplayName) | Should Be $true
                ($null -eq $session.Title) | Should Be $true
            }
            (@($report.Warnings) -join ' ') | Should Match 'Active Directory names were not looked up'
            (@($report.Warnings) -join ' ') | Should Match 'The LDAP server is unavailable'
        }

        It 'reports Unavailable when no Active Directory domain profile is configured and the user has no domain' {
            Mock -ModuleName KNAT Get-KNATAutomaticADDomain { $null }
            $state = New-KNATEndpointOverviewTestState
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -Configuration (New-KNATEndpointOverviewTestConfiguration)
            $report.DirectoryLookup | Should Be 'Unavailable'
            $report.SignedInCount | Should Be 3
            (@($report.Warnings) -join ' ') | Should Match 'domain profile'
            $state.DirectoryFilters.Count | Should Be 0
        }

        It 'looks names up in the signed-in user''s domain when no domain profile is configured' {
            Mock -ModuleName KNAT Get-KNATAutomaticADDomain { 'corp.example.test' }
            $state = New-KNATEndpointOverviewTestState
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -Configuration (New-KNATEndpointOverviewTestConfiguration)
            $report.DirectoryLookup | Should Not Be 'Unavailable'
            $state.DirectoryFilters.Count | Should Be 1
            Assert-MockCalled Invoke-KNATNativeLdapSearch -ModuleName KNAT -Times 1 -Exactly -Scope It -ParameterFilter {
                $DomainProfile.Name -eq 'Automatic' -and $DomainProfile.Server -eq 'corp.example.test' -and $DomainProfile.SearchBase -eq 'DC=corp,DC=example,DC=test'
            }
        }

        It 'does not search Active Directory with -SkipDirectoryLookup or for local accounts only' {
            $state = New-KNATEndpointOverviewTestState
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -SkipDirectoryLookup
            $report.DirectoryLookup | Should Be 'Skipped'
            $report.SignedInCount | Should Be 3
            $state.DirectoryFilters.Count | Should Be 0

            $state = New-KNATEndpointOverviewTestState
            $state.Sessions = @($state.Sessions | Where-Object { $_.UserName -eq 'localadmin' -or [string]::IsNullOrWhiteSpace($_.UserName) })
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -Configuration (New-KNATEndpointOverviewTestConfiguration -WithDomainProfile)
            $report.DirectoryLookup | Should Be 'Skipped'
            $report.SignedInCount | Should Be 1
            $state.DirectoryFilters.Count | Should Be 0
        }

        It 'reports nobody signed in' {
            $state = New-KNATEndpointOverviewTestState
            $state.Sessions = @($state.Sessions | Where-Object { [string]::IsNullOrWhiteSpace($_.UserName) })
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -Configuration (New-KNATEndpointOverviewTestConfiguration -WithDomainProfile)
            $report.Reachable | Should Be $true
            $report.SignedInCount | Should Be 0
            $report.ActiveCount | Should Be 0
            @($report.Sessions).Count | Should Be 0
            $report.DirectoryLookup | Should Be 'Skipped'
        }

        It 'returns a report with Reachable false and a warning for a computer that does not answer' {
            $state = New-KNATEndpointOverviewTestState
            $state.SessionError = 'The RPC server is unavailable.'
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -Configuration (New-KNATEndpointOverviewTestConfiguration -WithDomainProfile)
            $report.PSObject.TypeNames[0] | Should Be 'KNAT.SignedInUserReport'
            $report.Reachable | Should Be $false
            ($null -eq $report.SignedInCount) | Should Be $true
            ($null -eq $report.ActiveCount) | Should Be $true
            @($report.Sessions).Count | Should Be 0
            $report.DirectoryLookup | Should Be 'Skipped'
            (@($report.Warnings) -join ' ') | Should Match 'KNAT-TEST-01 could not be read'
            (@($report.Warnings) -join ' ') | Should Match 'The RPC server is unavailable'
            $state.DirectoryFilters.Count | Should Be 0
        }

        It 'keeps quser fallback rows as raw text with an unknown active count' {
            $state = New-KNATEndpointOverviewTestState
            $state.SessionProvider = 'QUserFallback'
            $state.SessionWarnings = @('Terminal Services API inventory was unavailable.')
            $state.Sessions = @(
                [pscustomobject]@{ ComputerName = 'KNAT-TEST-01'; SessionId = $null; SessionName = $null; State = $null; UserName = $null; Domain = $null; LogonTime = $null; IdleTime = $null; RawText = '>jdoe  console  1  Active  none  12/14/2026 8:00 AM' }
                [pscustomobject]@{ ComputerName = 'KNAT-TEST-01'; SessionId = $null; SessionName = $null; State = $null; UserName = $null; Domain = $null; LogonTime = $null; IdleTime = $null; RawText = ' asmith  2  Disc  42  12/14/2026 8:05 AM' }
            )
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -Configuration (New-KNATEndpointOverviewTestConfiguration -WithDomainProfile)
            $report.Reachable | Should Be $true
            $report.CollectionProvider | Should Be 'QUserFallback'
            $report.SignedInCount | Should Be 2
            ($null -eq $report.ActiveCount) | Should Be $true
            $report.Sessions[0].RawText | Should Match 'jdoe'
            $report.Sessions[0].State | Should Be 'Unknown'
            ($null -eq $report.Sessions[0].UserName) | Should Be $true
            $report.DirectoryLookup | Should Be 'Skipped'
            (@($report.Warnings) -join ' ') | Should Match 'Terminal Services API'
        }

        It 'caps the directory timeouts and escapes account names in the LDAP filter' {
            $state = New-KNATEndpointOverviewTestState
            $state.Sessions = @(New-KNATEndpointOverviewTestSession -SessionId 1 -SessionName 'console' -State 'Active' -UserName 'odd(name)*' -Domain 'CORP')
            $report = Get-KNATSignedInUser -ComputerName 'KNAT-TEST-01' -TimeoutSeconds 7 -Configuration (New-KNATEndpointOverviewTestConfiguration -WithDomainProfile)
            $report.DirectoryLookup | Should Be 'Partial'
            $state.DirectoryFilters[0] | Should Be '(&(objectCategory=person)(objectClass=user)(|(sAMAccountName=odd\28name\29\2a)))'
            $state.DirectoryTimeouts[0] | Should Be 7
        }
    }

    Context 'Overview collector' {
        It 'builds the overview from the reused collectors' {
            $state = New-KNATEndpointOverviewTestState
            $configuration = New-KNATEndpointOverviewTestConfiguration -WithDomainProfile
            $result = & (Get-Module KNAT) { param ($t, $c) Get-KNATEndpointOverviewTarget -Target $t -TimeoutSeconds 180 -Configuration $c } (New-KNATEndpointOverviewTestTarget) $configuration
            $result.PSObject.TypeNames[0] | Should Be 'KNAT.InventoryProviderResult'
            $result.Transport | Should Be 'CimWSMan'
            @($result.Warnings).Count | Should Be 0
            $data = $result.Data
            $data.PSObject.TypeNames[0] | Should Be 'KNAT.EndpointOverview'
            $data.SchemaVersion | Should Be '1.0'
            $data.ComputerName | Should Be 'KNAT-TEST-01'
            $data.DnsHostName | Should Be 'knat-test-01'
            $data.Domain | Should Be 'corp.example.mil'
            $data.Reachable | Should Be $true
            $data.OperatingSystem | Should Be 'Microsoft Windows 11 Enterprise'
            $data.OsVersion | Should Be '24H2'
            $data.OsBuild | Should Be '26100.4652'
            $data.LastBoot | Should Be ([datetime]'2026-12-11T04:00:00')
            $data.Uptime | Should Be (New-TimeSpan -Days 3 -Hours 4 -Minutes 30)
            $data.UptimeText | Should Be '3 d 4 h'
            $data.PendingRestart | Should Be $false
            ($data.PendingRestart -is [bool]) | Should Be $true
            $data.Manufacturer | Should Be 'Dell Inc.'
            $data.Model | Should Be 'Latitude 7450'
            $data.SerialNumber | Should Be 'ABC1234'
            @($data.SignedInUsers).Count | Should Be 3
            $data.SignedInUsers[0].PSObject.TypeNames[0] | Should Be 'KNAT.SignedInUser'
            @($data.SignedInUsers | Where-Object UserName -eq 'jdoe')[0].DisplayName | Should Be 'Doe, Jane A'
            $data.SignedInCount | Should Be 3
            $data.DirectoryLookup | Should Be 'Resolved'
            ($data.CollectedAt -is [datetimeoffset]) | Should Be $true
            Assert-MockCalled Remove-KNATCimQueryContext -ModuleName KNAT -Times 1 -Exactly -Scope It
        }

        It 'turns a failed part into a warning and leaves its properties empty' {
            $state = New-KNATEndpointOverviewTestState
            $state.HardwareError = 'Win32_ComputerSystem returned no data.'
            $state.PendingRestartError = 'The registry provider is unavailable.'
            $state.ComputerSystemError = 'Access is denied.'
            $result = & (Get-Module KNAT) { param ($t) Get-KNATEndpointOverviewTarget -Target $t -SkipDirectoryLookup $true } (New-KNATEndpointOverviewTestTarget)
            $data = $result.Data
            $data.Reachable | Should Be $true
            $data.OperatingSystem | Should Be 'Microsoft Windows 11 Enterprise'
            $data.UptimeText | Should Be '3 d 4 h'
            ($null -eq $data.Manufacturer) | Should Be $true
            ($null -eq $data.Model) | Should Be $true
            ($null -eq $data.SerialNumber) | Should Be $true
            ($null -eq $data.DnsHostName) | Should Be $true
            ($null -eq $data.Domain) | Should Be $true
            ($null -eq $data.PendingRestart) | Should Be $true
            $data.PendingRestartState | Should Be 'Unknown'
            $data.SignedInCount | Should Be 3
            $warningText = @($result.Warnings) -join ' | '
            $warningText | Should Match 'Hardware data was unavailable\. Win32_ComputerSystem returned no data\.'
            $warningText | Should Match 'Pending-restart evidence was unavailable\. The registry provider is unavailable\.'
            $warningText | Should Match 'The DNS host name was unavailable'
            (@($data.Warnings) -join ' | ') | Should Be $warningText
        }

        It 'maps the pending-restart evidence to true, false, or unknown' {
            foreach ($case in @(@('Pending', $true), @('NotPending', $false), @('Partial', $false), @('Unknown', $null))) {
                $state = New-KNATEndpointOverviewTestState
                $state.PendingRestartState = $case[0]
                $result = & (Get-Module KNAT) { param ($t) Get-KNATEndpointOverviewTarget -Target $t -SkipDirectoryLookup $true } (New-KNATEndpointOverviewTestTarget)
                if ($null -eq $case[1]) {
                    ($null -eq $result.Data.PendingRestart) | Should Be $true
                }
                else {
                    $result.Data.PendingRestart | Should Be $case[1]
                }
                $result.Data.PendingRestartState | Should Be $case[0]
            }
        }

        It 'still returns the signed-in users when the computer does not answer CIM' {
            $state = New-KNATEndpointOverviewTestState
            $state.ContextError = 'WinRM cannot complete the operation.'
            $result = & (Get-Module KNAT) { param ($t) Get-KNATEndpointOverviewTarget -Target $t -SkipDirectoryLookup $true } (New-KNATEndpointOverviewTestTarget)
            $data = $result.Data
            $data.Reachable | Should Be $true
            ($null -eq $data.OperatingSystem) | Should Be $true
            ($null -eq $data.Uptime) | Should Be $true
            ($null -eq $data.UptimeText) | Should Be $true
            ($null -eq $data.PendingRestart) | Should Be $true
            $data.SignedInCount | Should Be 3
            (@($result.Warnings) -join ' ') | Should Match 'did not answer CIM queries\. WinRM cannot complete the operation\.'
            Assert-MockCalled Get-KNATOperatingSystemInventoryTarget -ModuleName KNAT -Times 0 -Exactly -Scope It
        }

        It 'still returns the computer data when the sessions cannot be read' {
            $state = New-KNATEndpointOverviewTestState
            $state.SessionError = 'The RPC server is unavailable.'
            $result = & (Get-Module KNAT) { param ($t) Get-KNATEndpointOverviewTarget -Target $t -SkipDirectoryLookup $true } (New-KNATEndpointOverviewTestTarget)
            $data = $result.Data
            $data.Reachable | Should Be $true
            $data.OperatingSystem | Should Be 'Microsoft Windows 11 Enterprise'
            @($data.SignedInUsers).Count | Should Be 0
            ($null -eq $data.SignedInCount) | Should Be $true
            $data.SignedInUsersKnown | Should Be $false
            (@($result.Warnings) -join ' ') | Should Match 'SignedInUsers: The signed-in users of KNAT-TEST-01 could not be read'
        }

        It 'fails only when the computer did not answer at all, and keeps the reason' {
            $state = New-KNATEndpointOverviewTestState
            $state.ContextError = 'Access is denied.'
            $state.SessionError = 'The RPC server is unavailable.'
            $failure = Get-KNATEndpointOverviewTestError { & (Get-Module KNAT) { param ($t) Get-KNATEndpointOverviewTarget -Target $t -SkipDirectoryLookup $true } (New-KNATEndpointOverviewTestTarget) }
            ($null -ne $failure) | Should Be $true
            $failure.Exception.Message | Should Match 'KNAT-TEST-01 did not answer'
            $failure.Exception.Message | Should Match 'Access is denied'
        }

        It 'gives the session read and the directory lookup a bounded share of the time budget' {
            $state = New-KNATEndpointOverviewTestState
            $null = & (Get-Module KNAT) { param ($t, $c) Get-KNATEndpointOverviewTarget -Target $t -TimeoutSeconds 60 -Configuration $c } (New-KNATEndpointOverviewTestTarget) (New-KNATEndpointOverviewTestConfiguration -WithDomainProfile)
            $state.DirectoryTimeouts[0] | Should Be 10
            Assert-MockCalled Get-KNATSessionInventoryTarget -ModuleName KNAT -Times 1 -Exactly -Scope It -ParameterFilter { $TimeoutSeconds -eq 10 }
            Assert-MockCalled New-KNATCimQueryContext -ModuleName KNAT -Times 1 -Exactly -Scope It -ParameterFilter { $TimeoutSeconds -eq 34 }
        }
    }
}
