#Requires -Version 5.1

# Cached Tanium reads: Get-KNATTaniumEndpoint, Get-KNATTaniumInstalledApplication and
# Get-KNATTaniumComputerGroup. The HTTP seam is mocked with a queue of synthetic responses;
# nothing reaches the network, and every operation record is written under $TestDrive.

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function New-KNATReadTestConfiguration {
    param (
        [hashtable]$Api = @{},
        [bool]$ApiEnabled = $true,
        [bool]$TaniumEnabled = $true
    )
    & (Get-Module -Name KNAT) {
        param ($Api, $ApiEnabled, $TaniumEnabled)
        $configuration = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
        $configuration['Tanium']['enabled'] = $TaniumEnabled
        $configuration['Tanium']['api']['enabled'] = $ApiEnabled
        $configuration['Tanium']['api']['serverUrl'] = 'https://tanium.example.test'
        foreach ($key in $Api.Keys) { $configuration['Tanium']['api'][$key] = $Api[$key] }
        $configuration
    } $Api $ApiEnabled $TaniumEnabled
}

function New-KNATReadTestResponse {
    param ([int]$StatusCode = 200, [AllowNull()][string]$Body)
    [pscustomobject]@{
        SchemaVersion = '1.0'; StatusCode = $StatusCode; Body = $Body; BodyTooLarge = $false; RedirectHost = $null
        TransportError = 'None'; TransportMessage = $null; ExceptionType = $null; DurationMs = [long]5
    }
}

# Queues the seam answers (a string is a 200 body) and clears the recorded request bodies.
function Set-KNATReadTestQueue {
    param ([object[]]$Responses = @())
    $items = @(foreach ($response in $Responses) { if ($response -is [string]) { New-KNATReadTestResponse -Body $response } else { $response } })
    & (Get-Module -Name KNAT) {
        param ($Items)
        $script:KNATTestQueue = New-Object System.Collections.Queue
        foreach ($item in $Items) { $script:KNATTestQueue.Enqueue($item) }
        $script:KNATTestBodies = New-Object System.Collections.ArrayList
    } $items
}

# The parsed JSON bodies the commands sent, in order.
function Get-KNATReadTestRequests {
    $bodies = & (Get-Module -Name KNAT) { @($script:KNATTestBodies) }
    @(foreach ($body in $bodies) { ConvertFrom-Json -InputObject $body })
}

function Get-KNATReadTestQueryName {
    param ($Request)
    if ($Request.query -match '^query (\w+)') { return $Matches[1] }
    return $null
}

function New-KNATReadTestNode {
    param ([string]$Name, [string]$Id = '1', [string]$Extra = '')
    '{"id":"' + $Id + '","computerID":"10' + $Id + '","name":"' + $Name + '","domainName":"example.mil","serialNumber":"SN' + $Id +
    '","manufacturer":"Dell Inc.","model":"Latitude 7440","chassisType":"Notebook","isVirtual":false,"isEncrypted":"[no results]","ipAddress":"10.0.0.' + $Id +
    '","macAddresses":["00-11-22-33-44-5' + $Id + '"],"eidFirstSeen":"2026-01-02T03:04:05Z","eidLastSeen":"2026-12-08T10:00:00Z",' +
    '"os":{"name":"Windows 11 Enterprise","platform":"Windows","generation":"Windows 11"},' +
    '"primaryUser":{"email":"jane.doe@example.mil"},"lastLoggedInUser":"EXAMPLE\\jdoe"' + $Extra + '}'
}

function New-KNATReadTestPage {
    param (
        [string]$Root = 'endpoints',
        [string[]]$Nodes = @(),
        [bool]$HasNextPage = $false,
        [AllowNull()][string]$EndCursor,
        [AllowNull()][string]$Errors
    )
    $edges = @(foreach ($node in $Nodes) { '{"node":' + $node + '}' }) -join ','
    $cursorText = if ([string]::IsNullOrEmpty($EndCursor)) { 'null' } else { '"' + $EndCursor + '"' }
    $body = '{"data":{"' + $Root + '":{"totalRecords":' + @($Nodes).Count + ',"edges":[' + $edges + '],"pageInfo":{"hasNextPage":' +
        $HasNextPage.ToString().ToLowerInvariant() + ',"endCursor":' + $cursorText + '}}}'
    if (-not [string]::IsNullOrEmpty($Errors)) { $body += ',"errors":' + $Errors }
    return $body + '}'
}

function New-KNATReadTestApplicationsNode {
    param ([string]$Name, [string[]]$Applications)
    '{"id":"7","name":"' + $Name + '","installedApplications":[' + ($Applications -join ',') + ']}'
}

function New-KNATReadTestGroupNode {
    param ([string]$Name, [string]$Id = '1')
    '{"id":"' + $Id + '","name":"' + $Name + '","type":"MANUAL_GROUP","filterEnabled":true,"managementRightsEnabled":false,"contentSet":{"name":"Default"}}'
}

function Get-KNATReadTestError {
    param ([Parameter(Mandatory)][scriptblock]$ScriptBlock)
    try { $null = & $ScriptBlock } catch { return $_ }
    return $null
}

function Get-KNATReadTestOperation {
    param ([Parameter(Mandatory)][string]$Root)
    $directories = @(Get-ChildItem -LiteralPath $Root -Directory)
    if ($directories.Count -ne 1) { throw "Expected one operation under $Root, found $($directories.Count)." }
    $directory = $directories[0].FullName
    $resultsPath = Join-Path $directory 'results.jsonl'
    $results = @()
    if (Test-Path -LiteralPath $resultsPath) {
        $results = @(foreach ($line in [IO.File]::ReadAllLines($resultsPath)) { if ($line.Trim()) { ConvertFrom-Json -InputObject $line } })
    }
    [pscustomobject]@{
        Operation = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $directory 'operation.json')))
        Results   = $results
        Progress  = [IO.File]::ReadAllText((Join-Path $directory 'progress.jsonl'))
        Text      = (@(Get-ChildItem -LiteralPath $directory -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n")
    }
}

Describe 'KNAT Tanium cached reads' {
    BeforeAll {
        $script:Module = Import-Module -Name $moduleManifest -Force -PassThru
        $script:PlainToken = 'token-0123456789abcdefABCDEF0123'
        $script:TestToken = ConvertTo-SecureString -String $script:PlainToken -AsPlainText -Force
        Set-KNATReadTestQueue
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # Tripwires: nothing in this file may reach the network or the real certificate store.
    Mock -ModuleName KNAT Invoke-RestMethod { throw 'Invoke-RestMethod tripwire: KNAT must not call it.' }
    Mock -ModuleName KNAT Invoke-WebRequest { throw 'Invoke-WebRequest tripwire: a network call was attempted.' }
    Mock -ModuleName KNAT Get-KNATTaniumClientCertificateCandidate { @() }
    Mock -ModuleName KNAT Start-Sleep { }
    Mock -ModuleName KNAT Invoke-KNATTaniumHttpRequest {
        $null = $script:KNATTestBodies.Add((New-Object Text.UTF8Encoding($false)).GetString($Body))
        if ($script:KNATTestQueue.Count -eq 0) { throw 'Unexpected Tanium request: the test queue is empty.' }
        $script:KNATTestQueue.Dequeue()
    }

    Context 'Exports, gates and local checks' {
        It 'exports the three read commands with help and SecureString tokens' {
            foreach ($name in @('Get-KNATTaniumEndpoint', 'Get-KNATTaniumInstalledApplication', 'Get-KNATTaniumComputerGroup')) {
                $command = Get-Command -Module KNAT -Name $name -ErrorAction SilentlyContinue
                $command | Should Not BeNullOrEmpty
                (Get-Help -Name $name).Synopsis | Should Not BeNullOrEmpty
                $command.Parameters['ApiToken'].ParameterType | Should Be ([System.Security.SecureString])
                $command.Parameters.ContainsKey('OperationRoot') | Should Be $true
                $command.Parameters.ContainsKey('WhatIf') | Should Be $false
            }
        }

        $closedGates = @(
            @{ Name = 'Tanium.enabled false'; TaniumEnabled = $false; ApiEnabled = $true; Text = $false }
            @{ Name = 'Tanium.api.enabled false'; TaniumEnabled = $true; ApiEnabled = $false; Text = $false }
            @{ Name = 'Tanium.api.enabled the text "true"'; TaniumEnabled = $true; ApiEnabled = $true; Text = $true }
        )
        foreach ($gate in $closedGates) {
            It "refuses every read with $($gate.Name) before any request or record" {
                Set-KNATReadTestQueue
                $configuration = New-KNATReadTestConfiguration -TaniumEnabled $gate.TaniumEnabled -ApiEnabled $gate.ApiEnabled
                if ($gate.Text) { $configuration['Tanium']['api']['enabled'] = 'true' }
                $root = Join-Path $TestDrive ('gate-' + [guid]::NewGuid().ToString('N'))
                $calls = @(
                    { Get-KNATTaniumEndpoint -ComputerName 'pc1' -Configuration $configuration -ApiToken $script:TestToken -OperationRoot $root }
                    { Get-KNATTaniumInstalledApplication -ComputerName 'pc1' -Configuration $configuration -ApiToken $script:TestToken -OperationRoot $root }
                    { Get-KNATTaniumComputerGroup -Configuration $configuration -ApiToken $script:TestToken -OperationRoot $root }
                    { Get-KNATTaniumComputerGroup -ComputerName 'pc1' -Configuration $configuration -ApiToken $script:TestToken -OperationRoot $root }
                )
                foreach ($call in $calls) {
                    $failure = Get-KNATReadTestError $call
                    $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_DISABLED'
                }
                Test-Path -LiteralPath $root | Should Be $false
                Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
            }
        }

        It 'refuses the shipped configuration (no server) and a closed gate before any request' {
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'r1\u.json') -LastValidConfigurationPath (Join-Path $TestDrive 'r1\l.json') -DoNotUpdateLastValid
            $failure = Get-KNATReadTestError { Get-KNATTaniumEndpoint -ComputerName 'pc1' -Configuration $configuration -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'r1-ops') }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_NOT_CONFIGURED'
            $closed = & (Get-Module -Name KNAT) {
                $data = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
                $data['Tanium']['api']['enabled'] = $false
                $data['Tanium']['api']['serverUrl'] = 'https://tanium.example.test'
                $data
            }
            $failure = Get-KNATReadTestError { Get-KNATTaniumEndpoint -ComputerName 'pc1' -Configuration $closed -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'r1-ops') }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_DISABLED'
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'checks the server URL, names, limits and token before any request' {
            Set-KNATReadTestQueue
            $root = Join-Path $TestDrive 'local-checks'
            $cases = @(
                @{ Code = 'KNAT_TANIUM_NOT_CONFIGURED'; Call = { Get-KNATTaniumEndpoint -ComputerName 'pc1' -Configuration (New-KNATReadTestConfiguration -Api @{ serverUrl = '' }) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_INVALID_NAME'; Call = { Get-KNATTaniumEndpoint -ComputerName 'pc1', 'bad name' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_INVALID_NAME'; Call = { Get-KNATTaniumEndpoint -ComputerName 'pc1;whoami' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_INVALID_NAME'; Call = { Get-KNATTaniumEndpoint -ComputerName '', '  ' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_INVALID_NAME'; Call = { Get-KNATTaniumEndpoint -ComputerName '-pc1' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_TOO_MANY_NAMES'; Call = { Get-KNATTaniumEndpoint -ComputerName 'pc1', 'pc2', 'pc3' -Configuration (New-KNATReadTestConfiguration -Api @{ maximumLookupNames = 2 }) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_TOKEN_REQUIRED'; Call = { Get-KNATTaniumEndpoint -ComputerName 'pc1' -Configuration (New-KNATReadTestConfiguration) -SecretRoot (Join-Path $TestDrive 'no-secrets') -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_INVALID_NAME'; Call = { Get-KNATTaniumInstalledApplication -ComputerName 'pc1' -NameFilter ('Adobe' + [char]7) -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_INVALID_NAME'; Call = { Get-KNATTaniumInstalledApplication -ComputerName 'pc1' -NameFilter ('x' * 129) -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_INVALID_NAME'; Call = { Get-KNATTaniumComputerGroup -Name ('g' * 257) -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_TOO_MANY_NAMES'; Call = { Get-KNATTaniumComputerGroup -ComputerName 'pc1' -GroupName 'a', 'b', 'c' -Configuration (New-KNATReadTestConfiguration -Api @{ maximumMembershipGroups = 2 }) -ApiToken $script:TestToken -OperationRoot $root } }
                @{ Code = 'KNAT_TANIUM_CLIENT_CERT_NOT_FOUND'; Call = { Get-KNATTaniumEndpoint -ComputerName 'pc1' -Configuration (New-KNATReadTestConfiguration -Api @{ clientCertificateMode = 'SmartCard' }) -ApiToken $script:TestToken -OperationRoot $root } }
            )
            foreach ($case in $cases) {
                $failure = Get-KNATReadTestError $case.Call
                $failure.FullyQualifiedErrorId | Should BeExactly $case.Code
            }
            Test-Path -LiteralPath $root | Should Be $false
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }
    }

    Context 'Get-KNATTaniumEndpoint' {
        It 'returns the exact match with every field and records a read-only operation' {
            $root = Join-Path $TestDrive 'ep-exact'
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'PC1.example.mil' -Id '1'))))
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'PC1.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 1
            $row = $rows[0]
            $row.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.Endpoint'
            $row.SchemaVersion | Should Be '1.0'
            $row.Status | Should Be 'Found'
            $row.MatchType | Should Be 'Exact'
            $row.InputName | Should BeExactly 'PC1.example.mil'
            $row.TaniumId | Should BeExactly '1'
            $row.ComputerId | Should BeExactly '101'
            $row.Name | Should BeExactly 'PC1.example.mil'
            $row.DomainName | Should BeExactly 'example.mil'
            $row.OperatingSystem | Should BeExactly 'Windows 11 Enterprise'
            $row.OsPlatform | Should BeExactly 'Windows'
            $row.OsGeneration | Should BeExactly 'Windows 11'
            $row.SerialNumber | Should BeExactly 'SN1'
            $row.Model | Should BeExactly 'Latitude 7440'
            $row.ChassisType | Should BeExactly 'Notebook'
            $row.IsVirtual | Should Be $false
            ($row.IsVirtual -is [bool]) | Should Be $true
            $row.IsEncrypted | Should BeExactly '[no results]'
            $row.IPAddress | Should BeExactly '10.0.0.1'
            ($row.MacAddresses -is [array]) | Should Be $true
            @($row.MacAddresses).Count | Should Be 1
            $row.MacAddresses[0] | Should BeExactly '00-11-22-33-44-51'
            ($row.FirstSeen -is [datetimeoffset]) | Should Be $true
            $row.FirstSeen.Offset | Should Be ([timespan]::Zero)
            $row.LastSeen.UtcDateTime | Should Be (New-Object DateTime(2026, 12, 8, 10, 0, 0, [DateTimeKind]::Utc))
            $row.DataSource | Should Be 'TDS'
            $row.Server | Should BeExactly 'tanium.example.test'
            $row.ErrorCode | Should BeNullOrEmpty
            ($null -eq $row.PSObject.Properties['PrimaryUserEmail']) | Should Be $true
            ($null -eq $row.PSObject.Properties['LastLoggedInUser']) | Should Be $true
            @($warnings).Count | Should Be 0

            $requests = @(Get-KNATReadTestRequests)
            $requests.Count | Should Be 1
            Get-KNATReadTestQueryName $requests[0] | Should Be 'KnatEndpointByName'
            $requests[0].variables.filter.path | Should Be 'name'
            $requests[0].variables.filter.op | Should Be 'EQ'
            $requests[0].variables.filter.value | Should BeExactly 'PC1.example.mil'
            $requests[0].variables.first | Should Be 100
            ($null -eq $requests[0].variables.PSObject.Properties['after']) | Should Be $true
            $requests[0].query | Should Not Match 'primaryUser'

            $record = Get-KNATReadTestOperation -Root $root
            $record.Operation.Function | Should Be 'Get-KNATTaniumEndpoint'
            $record.Operation.Category | Should Be 'Tanium'
            $record.Operation.ReadOnly | Should Be $true
            $record.Operation.StateChanging | Should Be $false
            $record.Operation.Status | Should Be 'Completed'
            $record.Operation.TargetCount | Should Be 1
            $record.Operation.SucceededCount | Should Be 1
            $record.Results.Count | Should Be 1
            $record.Results[0].Target | Should BeExactly 'PC1.example.mil'
            $record.Results[0].Status | Should Be 'Succeeded'
            $record.Results[0].Succeeded | Should Be $true
            $record.Results[0].Changed | Should Be $false
            $record.Results[0].ReadOnly | Should Be $true
            $record.Results[0].Provider | Should Be 'Tanium'
            $record.Results[0].Transport | Should Be 'TaniumGateway'
            $record.Results[0].Data.Endpoints[0].IPAddress | Should Be '10.0.0.1'
            $record.Text.Contains($script:PlainToken) | Should Be $false
            $rows[0].OperationId.ToString('D') | Should Be $record.Operation.OperationId
        }

        It 'falls back to the short name only for a name without a dot' {
            $root = Join-Path $TestDrive 'ep-short'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage),
                (New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.example.mil'))),
                (New-KNATReadTestPage)
            )
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'pc1', 'pc9.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root)
            $rows.Count | Should Be 2
            $rows[0].Status | Should Be 'Found'
            $rows[0].MatchType | Should Be 'ShortName'
            $rows[0].InputName | Should BeExactly 'pc1'
            $rows[0].Name | Should BeExactly 'pc1.example.mil'
            $rows[1].Status | Should Be 'NotFound'
            $rows[1].InputName | Should BeExactly 'pc9.example.mil'
            $rows[1].Name | Should BeNullOrEmpty
            $requests = @(Get-KNATReadTestRequests)
            $requests.Count | Should Be 3
            $requests[0].variables.filter.op | Should Be 'EQ'
            $requests[1].variables.filter.op | Should Be 'STARTS_WITH'
            $requests[1].variables.filter.value | Should BeExactly 'pc1.'
            $requests[2].variables.filter.op | Should Be 'EQ'
            $requests[2].variables.filter.value | Should BeExactly 'pc9.example.mil'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Operation.Status | Should Be 'CompletedWithErrors'
            $record.Operation.SucceededCount | Should Be 1
            $record.Operation.FailedCount | Should Be 1
            $record.Results[1].Status | Should Be 'NotFound'
            $record.Results[1].Error.Code | Should Be 'KNAT_TANIUM_ENDPOINT_NOT_FOUND'
        }

        It 'reads across pages with first and after' {
            $root = Join-Path $TestDrive 'ep-pages'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.a.mil' -Id '1'), (New-KNATReadTestNode -Name 'pc1.b.mil' -Id '2')) -HasNextPage $true -EndCursor 'c1'),
                (New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.c.mil' -Id '3')))
            )
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'pc1.a.mil' -Configuration (New-KNATReadTestConfiguration -Api @{ pageSize = 2 }) -ApiToken $script:TestToken -OperationRoot $root)
            $rows.Count | Should Be 3
            ($rows | ForEach-Object { $_.Name }) -join ',' | Should BeExactly 'pc1.a.mil,pc1.b.mil,pc1.c.mil'
            $requests = @(Get-KNATReadTestRequests)
            $requests.Count | Should Be 2
            $requests[0].variables.first | Should Be 2
            $requests[1].variables.after | Should BeExactly 'c1'
            $requests[1].variables.filter.value | Should BeExactly 'pc1.a.mil'
        }

        It 'stops at MaximumResults with a truncation notice and does not query later names' {
            $root = Join-Path $TestDrive 'ep-max'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.a.mil' -Id '1'), (New-KNATReadTestNode -Name 'pc1.b.mil' -Id '2')) -HasNextPage $true -EndCursor 'c1')
            )
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'pc1', 'pc2' -MaximumResults 2 -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 3
            $rows[2].InputName | Should BeExactly 'pc2'
            $rows[2].Status | Should Be 'NotQueried'
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_TRUNCATED'
            (@($warnings) -join ' ') | Should Match "'pc1' matched more endpoints"
            $requests = @(Get-KNATReadTestRequests)
            $requests.Count | Should Be 1
            $requests[0].variables.first | Should Be 2
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Status | Should Be 'SucceededWithWarnings'
            $record.Results[0].Data.Truncated | Should Be $true
            $record.Results[1].Status | Should Be 'NotQueried'
            $record.Operation.SkippedCount | Should Be 1
            $record.Operation.Status | Should Be 'Completed'
        }

        It 'adds the primary user only with -IncludePrimaryUser and uses the WithUser query' {
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.example.mil'))))
            $row = @(Get-KNATTaniumEndpoint -ComputerName 'pc1.example.mil' -IncludePrimaryUser -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'ep-user'))[0]
            $row.PrimaryUserEmail | Should BeExactly 'jane.doe@example.mil'
            $row.LastLoggedInUser | Should BeExactly 'EXAMPLE\jdoe'
            $request = @(Get-KNATReadTestRequests)[0]
            Get-KNATReadTestQueryName $request | Should Be 'KnatEndpointByNameWithUser'
            $request.query | Should Match 'primaryUser \{ email \}'
            $request.query | Should Match 'lastLoggedInUser'
        }

        It 'accepts names from the pipeline, trims them and drops duplicates and blanks' {
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.example.mil'))))
            $rows = @(' pc1.example.mil ', 'PC1.EXAMPLE.MIL', '' | Get-KNATTaniumEndpoint -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'ep-pipe'))
            $rows.Count | Should Be 1
            $rows[0].InputName | Should BeExactly 'pc1.example.mil'
            @(Get-KNATReadTestRequests).Count | Should Be 1
        }

        It 'repeats with the minimal fields when the server lacks endpoint fields, and keeps that choice' {
            $root = Join-Path $TestDrive 'ep-fields'
            $missing = '{"data":null,"errors":[{"message":"sensor not registered","extensions":{"code":"validation_exists","fieldPath":["edges","node","serialNumber"]}},{"message":"sensor not registered","extensions":{"code":"validation_exists","fieldPath":["edges","node","os","generation"]}}]}'
            Set-KNATReadTestQueue @(
                $missing,
                (New-KNATReadTestPage -Nodes @('{"id":"1","computerID":"101","name":"pc1.example.mil","eidFirstSeen":null,"eidLastSeen":"2026-12-08T10:00:00Z"}')),
                (New-KNATReadTestPage -Nodes @('{"id":"2","computerID":"102","name":"pc2.example.mil","eidFirstSeen":null,"eidLastSeen":null}'))
            )
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'pc1.example.mil', 'pc2.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 2
            $rows[0].Status | Should Be 'Found'
            (@($rows[0].UnavailableFields) -join ',') | Should BeExactly 'serialNumber,os.generation'
            $rows[0].SerialNumber | Should BeNullOrEmpty
            $rows[0].FirstSeen | Should BeNullOrEmpty
            $rows[1].Name | Should BeExactly 'pc2.example.mil'
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_FIELD_UNAVAILABLE'
            $names = @(Get-KNATReadTestRequests | ForEach-Object { Get-KNATReadTestQueryName $_ })
            ($names -join ',') | Should BeExactly 'KnatEndpointByName,KnatEndpointByNameMinimal,KnatEndpointByNameMinimal'
            (Get-KNATReadTestOperation -Root $root).Results[0].Status | Should Be 'SucceededWithWarnings'
        }

        It 'records Found, Failed and NotQueried when the second of three names is rejected, without throwing' {
            $root = Join-Path $TestDrive 'ep-401'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.example.mil'))),
                (New-KNATReadTestResponse -StatusCode 401 -Body 'denied')
            )
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'pc1.example.mil', 'pc2.example.mil', 'pc3.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            ($rows | ForEach-Object { $_.Status }) -join ',' | Should BeExactly 'Found,Failed,NotQueried'
            $rows[1].ErrorCode | Should BeExactly 'KNAT_TANIUM_TOKEN_REJECTED'
            $rows[1].ErrorMessage | Should Match 'rejected the API token'
            @($warnings).Count | Should Be 1
            $warnings[0] | Should Match 'KNAT_TANIUM_TOKEN_REJECTED'
            @(Get-KNATReadTestRequests).Count | Should Be 2
            $record = Get-KNATReadTestOperation -Root $root
            $record.Operation.Status | Should Be 'CompletedWithErrors'
            $record.Operation.SucceededCount | Should Be 1
            $record.Operation.FailedCount | Should Be 1
            $record.Operation.SkippedCount | Should Be 1
            ($record.Results | ForEach-Object { $_.Status }) -join ',' | Should BeExactly 'Succeeded,Failed,NotQueried'
            $record.Results[1].Error.Code | Should BeExactly 'KNAT_TANIUM_TOKEN_REJECTED'
            $record.Results[1].Error.Provider | Should Be 'Tanium'
        }

        It 'returns partial data with a warning when GraphQL errors come with the data' {
            $root = Join-Path $TestDrive 'ep-partial'
            $errors = '[{"message":"one TDS shard did not answer","extensions":{"code":"DOWNSTREAM_SERVICE_ERROR"}}]'
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.example.mil')) -Errors $errors))
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'pc1.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows[0].Status | Should Be 'Found'
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_PARTIAL'
            (Get-KNATReadTestOperation -Root $root).Results[0].Status | Should Be 'SucceededWithWarnings'
        }

        It 'keeps token-shaped text from a server error out of the output, warnings and records' {
            $root = Join-Path $TestDrive 'ep-canary'
            $canary = 'token-CANARY0123456789abcdef'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestResponse -StatusCode 200 -Body ('{"data":null,"errors":[{"message":"bad header ' + $canary + '","extensions":{"code":"SOMETHING_ELSE"}}]}'))
            )
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'pc1.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows[0].Status | Should Be 'Failed'
            $rows[0].ErrorCode | Should Be 'KNAT_TANIUM_GRAPHQL_ERROR'
            (ConvertTo-Json -InputObject $rows -Depth 20).Contains('CANARY') | Should Be $false
            (@($warnings) -join ' ').Contains('CANARY') | Should Be $false
            (Get-KNATReadTestOperation -Root $root).Text.Contains('CANARY') | Should Be $false
        }
    }

    Context 'Get-KNATTaniumEndpoint: Stop-KNATOperation between names' {
        Mock -ModuleName KNAT Test-KNATCancellationRequested {
            $script:KNATTestCancelChecks++
            $script:KNATTestCancelChecks -gt 1
        }

        It 'records later names as Cancelled and closes the operation Cancelled' {
            & $script:Module { $script:KNATTestCancelChecks = 0 }
            $root = Join-Path $TestDrive 'ep-cancel'
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Nodes @((New-KNATReadTestNode -Name 'pc1.example.mil'))))
            $rows = @(Get-KNATTaniumEndpoint -ComputerName 'pc1.example.mil', 'pc2.example.mil', 'pc3.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root)
            ($rows | ForEach-Object { $_.Status }) -join ',' | Should BeExactly 'Found,Cancelled,Cancelled'
            @(Get-KNATReadTestRequests).Count | Should Be 1
            $record = Get-KNATReadTestOperation -Root $root
            $record.Operation.Status | Should Be 'Cancelled'
            $record.Operation.CancelledCount | Should Be 2
            $record.Progress | Should Match 'CancellationRequested'
        }
    }

    Context 'Get-KNATTaniumEndpoint: interrupted' {
        It 'closes the operation Interrupted when an unexpected error ends the lookup' {
            $root = Join-Path $TestDrive 'ep-interrupted'
            Set-KNATReadTestQueue
            $failure = Get-KNATReadTestError { Get-KNATTaniumEndpoint -ComputerName 'pc1.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root }
            $failure.Exception.Message | Should Match 'test queue is empty'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Operation.Status | Should Be 'Interrupted'
            $record.Operation.EndTime | Should Not BeNullOrEmpty
            $record.Progress | Should Match 'interrupted before completion'
        }
    }

    Context 'Get-KNATTaniumInstalledApplication' {
        $adobe = '{"name":"Adobe Acrobat","version":"24.1","uninstallable":true}'
        $zoom = '{"name":"Zoom","version":"6.0","uninstallable":false}'
        $adobeOld = '{"name":"Adobe Acrobat","version":"23.9","uninstallable":true}'
        $client = '{"name":"Tanium Client","version":"7.6","uninstallable":"[no results]"}'

        It 'lists every application of one endpoint, sorted, from one request' {
            $root = Join-Path $TestDrive 'app-all'
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Nodes @((New-KNATReadTestApplicationsNode -Name 'pc1.example.mil' -Applications @($zoom, $adobe, $client, $adobeOld)))))
            $rows = @(Get-KNATTaniumInstalledApplication -ComputerName 'pc1.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root)
            $rows.Count | Should Be 4
            ($rows | ForEach-Object { '{0} {1}' -f $_.Name, $_.Version }) -join '|' | Should BeExactly 'Adobe Acrobat 23.9|Adobe Acrobat 24.1|Tanium Client 7.6|Zoom 6.0'
            $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.InstalledApplication'
            $rows[0].ComputerName | Should BeExactly 'pc1.example.mil'
            $rows[0].TaniumId | Should BeExactly '7'
            $rows[0].Uninstallable | Should Be $true
            $rows[2].Uninstallable | Should BeExactly '[no results]'
            $rows[3].Uninstallable | Should Be $false
            $rows[0].DataSource | Should Be 'TDS'
            $requests = @(Get-KNATReadTestRequests)
            $requests.Count | Should Be 1
            Get-KNATReadTestQueryName $requests[0] | Should Be 'KnatInstalledApplications'
            $requests[0].variables.first | Should Be 2
            $requests[0].variables.filter.op | Should Be 'EQ'
            $requests[0].query | Should Not Match 'silentUninstallString'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Operation.Category | Should Be 'Tanium'
            $record.Operation.ReadOnly | Should Be $true
            $record.Operation.Status | Should Be 'Completed'
            $record.Results[0].Data.ApplicationCount | Should Be 4
            $record.Results[0].Data.Truncated | Should Be $false
        }

        It 'throws KNAT_TANIUM_ENDPOINT_NOT_FOUND after recording the target' {
            $root = Join-Path $TestDrive 'app-none'
            Set-KNATReadTestQueue @((New-KNATReadTestPage), (New-KNATReadTestPage))
            $failure = Get-KNATReadTestError { Get-KNATTaniumInstalledApplication -ComputerName 'pc1' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_ENDPOINT_NOT_FOUND'
            $failure.Exception.Message | Should Match "'pc1'"
            @(Get-KNATReadTestRequests).Count | Should Be 2
            $record = Get-KNATReadTestOperation -Root $root
            $record.Operation.Status | Should Be 'CompletedWithErrors'
            $record.Results[0].Status | Should Be 'NotFound'
            $record.Results[0].Error.Code | Should Be 'KNAT_TANIUM_ENDPOINT_NOT_FOUND'
        }

        It 'throws KNAT_TANIUM_AMBIGUOUS_NAME naming both endpoints after recording the target' {
            $root = Join-Path $TestDrive 'app-two'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage),
                (New-KNATReadTestPage -Nodes @((New-KNATReadTestApplicationsNode -Name 'pc1.a.mil' -Applications @($zoom)), (New-KNATReadTestApplicationsNode -Name 'pc1.b.mil' -Applications @($zoom))))
            )
            $failure = Get-KNATReadTestError { Get-KNATTaniumInstalledApplication -ComputerName 'pc1' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_AMBIGUOUS_NAME'
            $failure.Exception.Message | Should Match 'pc1\.a\.mil, pc1\.b\.mil, and possibly more'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Status | Should Be 'Ambiguous'
            $record.Results[0].Error.Category | Should Be 'Conflict'
        }

        It 'filters on the server by the exact Tanium name once the endpoint is found' {
            $root = Join-Path $TestDrive 'app-filter'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage),
                (New-KNATReadTestPage -Nodes @('{"id":"7","computerID":"107","name":"pc1.example.mil","eidFirstSeen":null,"eidLastSeen":null}')),
                (New-KNATReadTestPage -Nodes @((New-KNATReadTestApplicationsNode -Name 'pc1.example.mil' -Applications @($adobe))))
            )
            $rows = @(Get-KNATTaniumInstalledApplication -ComputerName 'pc1' -NameFilter ' adobe ' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 1
            $rows[0].Name | Should BeExactly 'Adobe Acrobat'
            @($warnings).Count | Should Be 0
            $requests = @(Get-KNATReadTestRequests)
            ($requests | ForEach-Object { Get-KNATReadTestQueryName $_ }) -join ',' | Should BeExactly 'KnatEndpointByNameMinimal,KnatEndpointByNameMinimal,KnatInstalledApplicationsFiltered'
            $requests[2].variables.applicationName | Should BeExactly 'adobe'
            $requests[2].variables.filter.op | Should Be 'EQ'
            $requests[2].variables.filter.value | Should BeExactly 'pc1.example.mil'
            (Get-KNATReadTestOperation -Root $root).Results[0].Data.ServerSideFilter | Should Be $true
        }

        It 'returns nothing, without an error, when the filtered answer has no endpoint' {
            $root = Join-Path $TestDrive 'app-filter-empty'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage -Nodes @('{"id":"7","name":"pc1.example.mil"}')),
                (New-KNATReadTestPage)
            )
            $rows = @(Get-KNATTaniumInstalledApplication -ComputerName 'pc1.example.mil' -NameFilter 'Nothing' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root)
            $rows.Count | Should Be 0
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Status | Should Be 'Succeeded'
            $record.Results[0].Data.ApplicationCount | Should Be 0
        }

        It 'filters on this computer with a warning when Gateway refuses the field filter' {
            $root = Join-Path $TestDrive 'app-client-filter'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage -Nodes @('{"id":"7","name":"pc1.example.mil"}')),
                (New-KNATReadTestResponse -StatusCode 200 -Body '{"data":null,"errors":[{"message":"CONTAINS is not allowed here","extensions":{"code":"validation_invalid_field_filter"}}]}'),
                (New-KNATReadTestPage -Nodes @((New-KNATReadTestApplicationsNode -Name 'pc1.example.mil' -Applications @($zoom, $adobe, $adobeOld))))
            )
            $rows = @(Get-KNATTaniumInstalledApplication -ComputerName 'pc1.example.mil' -NameFilter 'ACROBAT' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            ($rows | ForEach-Object { $_.Version }) -join ',' | Should BeExactly '23.9,24.1'
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_CLIENT_FILTER'
            $names = @(Get-KNATReadTestRequests | ForEach-Object { Get-KNATReadTestQueryName $_ })
            ($names -join ',') | Should BeExactly 'KnatEndpointByNameMinimal,KnatInstalledApplicationsFiltered,KnatInstalledApplications'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Status | Should Be 'SucceededWithWarnings'
            $record.Results[0].Data.ServerSideFilter | Should Be $false
        }

        It 'cuts the list at MaximumResults with a warning and records Truncated' {
            $root = Join-Path $TestDrive 'app-max'
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Nodes @((New-KNATReadTestApplicationsNode -Name 'pc1.example.mil' -Applications @($zoom, $adobe, $client)))))
            $rows = @(Get-KNATTaniumInstalledApplication -ComputerName 'pc1.example.mil' -MaximumResults 2 -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 2
            ($rows | ForEach-Object { $_.Name }) -join ',' | Should BeExactly 'Adobe Acrobat,Tanium Client'
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_TRUNCATED: .*3 matching applications.*first 2'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Data.Truncated | Should Be $true
            $record.Results[0].Data.ReturnedCount | Should Be 2
        }

        It 'throws a Tanium error after recording it' {
            $root = Join-Path $TestDrive 'app-403'
            Set-KNATReadTestQueue @((New-KNATReadTestResponse -StatusCode 403 -Body 'forbidden'))
            $failure = Get-KNATReadTestError { Get-KNATTaniumInstalledApplication -ComputerName 'pc1.example.mil' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_FORBIDDEN'
            $failure.Exception.Message | Should Match 'clientCertificateMode'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Status | Should Be 'Failed'
            $record.Operation.Status | Should Be 'CompletedWithErrors'
        }
    }

    Context 'Get-KNATTaniumComputerGroup: listing' {
        It 'lists every group across pages' {
            $root = Join-Path $TestDrive 'grp-list'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage -Root 'computerGroups' -Nodes @((New-KNATReadTestGroupNode -Name 'All Windows' -Id '1'), (New-KNATReadTestGroupNode -Name 'All Servers' -Id '2')) -HasNextPage $true -EndCursor 'g1'),
                (New-KNATReadTestPage -Root 'computerGroups' -Nodes @('{"id":"3","name":"Lab","type":null,"filterEnabled":null,"managementRightsEnabled":null,"contentSet":null}'))
            )
            $rows = @(Get-KNATTaniumComputerGroup -Configuration (New-KNATReadTestConfiguration -Api @{ pageSize = 2 }) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 3
            $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.ComputerGroup'
            $rows[0].Id | Should BeExactly '1'
            $rows[0].Name | Should BeExactly 'All Windows'
            $rows[0].Type | Should BeExactly 'MANUAL_GROUP'
            $rows[0].FilterEnabled | Should Be $true
            $rows[0].ManagementRightsEnabled | Should Be $false
            $rows[0].ContentSet | Should BeExactly 'Default'
            $rows[2].ContentSet | Should BeNullOrEmpty
            $rows[2].Type | Should BeNullOrEmpty
            @($warnings).Count | Should Be 0
            $requests = @(Get-KNATReadTestRequests)
            Get-KNATReadTestQueryName $requests[0] | Should Be 'KnatComputerGroups'
            $requests[0].query | Should Not Match 'expression'
            $requests[1].variables.after | Should BeExactly 'g1'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Target | Should Be 'ComputerGroups'
            $record.Results[0].Data.ReturnedCount | Should Be 3
            $record.Operation.Status | Should Be 'Completed'
        }

        It 'warns when more groups exist than MaximumResults' {
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Root 'computerGroups' -Nodes @((New-KNATReadTestGroupNode -Name 'A'), (New-KNATReadTestGroupNode -Name 'B' -Id '2')) -HasNextPage $true -EndCursor 'g1'))
            $rows = @(Get-KNATTaniumComputerGroup -MaximumResults 2 -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'grp-max') -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 2
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_TRUNCATED.*list is incomplete'
            @(Get-KNATReadTestRequests).Count | Should Be 1
        }

        It 'finds one group by its exact name' {
            Set-KNATReadTestQueue @(('{"data":{"computerGroup":' + (New-KNATReadTestGroupNode -Name 'All Windows' -Id '9') + '}}'))
            $rows = @(Get-KNATTaniumComputerGroup -Name 'All Windows' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'grp-exact'))
            $rows.Count | Should Be 1
            $rows[0].Id | Should BeExactly '9'
            $request = @(Get-KNATReadTestRequests)[0]
            Get-KNATReadTestQueryName $request | Should Be 'KnatComputerGroupByName'
            $request.variables.name | Should BeExactly 'All Windows'
        }

        It 'treats a null group and a validation_exists error as no such group' {
            foreach ($body in @('{"data":{"computerGroup":null}}', '{"data":{"computerGroup":null},"errors":[{"message":"group does not exist","extensions":{"code":"validation_exists"}}]}')) {
                $root = Join-Path $TestDrive ('grp-missing-' + [guid]::NewGuid().ToString('N'))
                Set-KNATReadTestQueue @($body)
                $rows = @(Get-KNATTaniumComputerGroup -Name 'Nope' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
                $rows.Count | Should Be 0
                (@($warnings) -join ' ') | Should Match "KNAT_TANIUM_GROUP_NOT_FOUND: Tanium has no computer group named 'Nope'"
                $record = Get-KNATReadTestOperation -Root $root
                $record.Results[0].Status | Should Be 'NotFound'
                $record.Results[0].Error.Code | Should Be 'KNAT_TANIUM_GROUP_NOT_FOUND'
            }
        }

        It 'filters by Contains on this computer and warns when the scan stopped early' {
            Set-KNATReadTestQueue @((New-KNATReadTestPage -Root 'computerGroups' -Nodes @((New-KNATReadTestGroupNode -Name 'All Windows'), (New-KNATReadTestGroupNode -Name 'Lab Servers' -Id '2'), (New-KNATReadTestGroupNode -Name 'windows kiosks' -Id '3')) -HasNextPage $true -EndCursor 'g1'))
            $rows = @(Get-KNATTaniumComputerGroup -Name 'WINDOWS' -NameMatch Contains -MaximumResults 3 -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'grp-contains') -WarningVariable warnings -WarningAction SilentlyContinue)
            ($rows | ForEach-Object { $_.Name }) -join ',' | Should BeExactly 'All Windows,windows kiosks'
            (@($warnings) -join ' ') | Should Match 'search is incomplete'
            $request = @(Get-KNATReadTestRequests)[0]
            Get-KNATReadTestQueryName $request | Should Be 'KnatComputerGroups'
            $request.query | Should Not Match 'nameOp'
        }
    }

    Context 'Get-KNATTaniumComputerGroup: membership' {
        $resolved = New-KNATReadTestPage -Nodes @('{"id":"7","computerID":"107","name":"pc1.example.mil","eidFirstSeen":null,"eidLastSeen":null}')
        $member = New-KNATReadTestPage -Nodes @('{"id":"7","name":"pc1.example.mil"}')
        $notMember = '{"data":{"endpoints":{"edges":[]}}}'

        It 'tests the named groups with one memberOf request each' {
            $root = Join-Path $TestDrive 'mem-named'
            Set-KNATReadTestQueue @((New-KNATReadTestPage), $resolved, $member, $notMember)
            $rows = @(Get-KNATTaniumComputerGroup -ComputerName 'pc1' -GroupName 'All Windows', 'Lab' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root)
            $rows.Count | Should Be 2
            $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.ComputerGroupMembership'
            $rows[0].ComputerName | Should BeExactly 'pc1.example.mil'
            $rows[0].GroupName | Should BeExactly 'All Windows'
            $rows[0].IsMember | Should Be $true
            $rows[0].GroupId | Should BeNullOrEmpty
            $rows[1].GroupName | Should BeExactly 'Lab'
            $rows[1].IsMember | Should Be $false
            $requests = @(Get-KNATReadTestRequests)
            ($requests | ForEach-Object { Get-KNATReadTestQueryName $_ }) -join ',' | Should BeExactly 'KnatEndpointByNameMinimal,KnatEndpointByNameMinimal,KnatComputerGroupMembership,KnatComputerGroupMembership'
            $requests[2].variables.name | Should BeExactly 'pc1.example.mil'
            $requests[2].variables.groupName | Should BeExactly 'All Windows'
            $requests[2].query | Should Match 'memberOf: \{name: \$groupName\}'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Target | Should BeExactly 'pc1'
            @($record.Results[0].Data.MemberOf) -join ',' | Should BeExactly 'All Windows'
            $record.Operation.Status | Should Be 'Completed'
        }

        It 'tests the listed groups up to maximumMembershipGroups and says how the list was cut' {
            Set-KNATReadTestQueue @(
                $resolved,
                (New-KNATReadTestPage -Root 'computerGroups' -Nodes @((New-KNATReadTestGroupNode -Name 'A' -Id '1'), (New-KNATReadTestGroupNode -Name 'B' -Id '2'), (New-KNATReadTestGroupNode -Name 'C' -Id '3'))),
                $notMember,
                $member
            )
            $rows = @(Get-KNATTaniumComputerGroup -ComputerName 'pc1.example.mil' -Configuration (New-KNATReadTestConfiguration -Api @{ maximumMembershipGroups = 2 }) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'mem-listed') -WarningVariable warnings -WarningAction SilentlyContinue)
            ($rows | ForEach-Object { '{0}={1}' -f $_.GroupName, $_.IsMember }) -join ',' | Should BeExactly 'A=False,B=True'
            $rows[1].GroupId | Should BeExactly '2'
            $rows[1].GroupType | Should BeExactly 'MANUAL_GROUP'
            (@($warnings) -join ' ') | Should Match 'more than 2 computer groups'
            $requests = @(Get-KNATReadTestRequests)
            $requests.Count | Should Be 4
            $requests[1].variables.first | Should Be 3
        }

        It 'returns the groups tested before a Tanium error and names the error' {
            $root = Join-Path $TestDrive 'mem-error'
            Set-KNATReadTestQueue @($resolved, $member, (New-KNATReadTestResponse -StatusCode 403 -Body 'no'))
            $rows = @(Get-KNATTaniumComputerGroup -ComputerName 'pc1.example.mil' -GroupName 'A', 'B', 'C' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 1
            $rows[0].GroupName | Should BeExactly 'A'
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_FORBIDDEN.*1 group\(s\) were tested'
            @(Get-KNATReadTestRequests).Count | Should Be 3
            $record = Get-KNATReadTestOperation -Root $root
            $record.Results[0].Status | Should Be 'Failed'
            $record.Results[0].Data.TestedCount | Should Be 1
            $record.Operation.Status | Should Be 'CompletedWithErrors'
        }

        It 'throws KNAT_TANIUM_ENDPOINT_NOT_FOUND when the computer is unknown' {
            Set-KNATReadTestQueue @((New-KNATReadTestPage))
            $failure = Get-KNATReadTestError { Get-KNATTaniumComputerGroup -ComputerName 'pc1.example.mil' -GroupName 'A' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'mem-none') }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_ENDPOINT_NOT_FOUND'
            @(Get-KNATReadTestRequests).Count | Should Be 1
        }
    }

    Context 'Get-KNATTaniumComputerGroup: Stop-KNATOperation between groups' {
        Mock -ModuleName KNAT Test-KNATCancellationRequested {
            $script:KNATTestCancelChecks++
            $script:KNATTestCancelChecks -gt 1
        }

        It 'stops testing groups and closes the operation Cancelled' {
            & $script:Module { $script:KNATTestCancelChecks = 0 }
            $root = Join-Path $TestDrive 'mem-cancel'
            Set-KNATReadTestQueue @(
                (New-KNATReadTestPage -Nodes @('{"id":"7","name":"pc1.example.mil"}')),
                '{"data":{"endpoints":{"edges":[]}}}'
            )
            $rows = @(Get-KNATTaniumComputerGroup -ComputerName 'pc1.example.mil' -GroupName 'A', 'B', 'C' -Configuration (New-KNATReadTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 1
            (@($warnings) -join ' ') | Should Match '2 group\(s\) were not tested'
            $record = Get-KNATReadTestOperation -Root $root
            $record.Operation.Status | Should Be 'Cancelled'
            $record.Results[0].Status | Should Be 'Cancelled'
            $record.Results[0].Data.NotTested | Should Be 2
        }
    }
}
