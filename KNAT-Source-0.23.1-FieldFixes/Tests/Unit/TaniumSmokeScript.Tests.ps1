#Requires -Version 5.1

# Runs the operator smoke test (Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1) end to end against a
# simulated Tanium Gateway. The HTTP seam is mocked with a small fake server that answers each of
# KNAT's constant queries; nothing reaches the network, and every file goes under $TestDrive.

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$smokeScript = Join-Path -Path $sourceRoot -ChildPath 'Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1'

Describe 'KNAT Tanium operator smoke test script' {
    BeforeAll {
        $script:Module = Import-Module -Name $moduleManifest -Force -PassThru
        $script:PlainToken = 'token-0123456789abcdefABCDEF0123'
        $script:TestToken = ConvertTo-SecureString -String $script:PlainToken -AsPlainText -Force
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Mock -ModuleName KNAT Invoke-RestMethod { throw 'Invoke-RestMethod tripwire: KNAT must not call it.' }
    Mock -ModuleName KNAT Invoke-WebRequest { throw 'Invoke-WebRequest tripwire: a network call was attempted.' }
    Mock -ModuleName KNAT Start-Sleep { }
    Mock Read-Host { 'YES' }
    Mock Write-Host { }

    # The fake Gateway stores one endpoint as an FQDN and matches names case-sensitively.
    Mock -ModuleName KNAT Invoke-KNATTaniumHttpRequest {
        $request = ConvertFrom-Json -InputObject ((New-Object Text.UTF8Encoding($false)).GetString($Body))
        $queryName = if ($request.query -match '^\s*query (\w+)') { $Matches[1] } else { '' }
        $variables = $request.variables
        $stored = 'pc1.example.mil'
        $isMatch = {
            param($Filter)
            $entries = if ($null -ne $Filter.PSObject.Properties['filters']) { @($Filter.filters) } else { @($Filter) }
            foreach ($entry in $entries) {
                if (($entry.op -eq 'EQ' -and $stored -ceq $entry.value) -or ($entry.op -eq 'STARTS_WITH' -and $stored.StartsWith([string]$entry.value, [StringComparison]::Ordinal))) {
                    return $true
                }
            }
            return $false
        }
        $node = '{"id":"1","computerID":"101","name":"pc1.example.mil","domainName":"example.mil","serialNumber":"SN1","manufacturer":"Dell Inc.",' +
            '"model":"Latitude 7440","chassisType":"Notebook","isVirtual":false,"isEncrypted":true,"ipAddress":"10.0.0.1","macAddresses":["00-11-22-33-44-55"],' +
            '"eidFirstSeen":"2026-01-02T03:04:05Z","eidLastSeen":"2026-12-08T10:00:00Z","os":{"name":"Windows 11 Enterprise","platform":"Windows","generation":"Windows 11"},' +
            '"installedApplications":[{"name":"Tanium Client","version":"7.6.1","uninstallable":true},{"name":"Notepad++","version":"8.6","uninstallable":true}]}'
        $page = {
            param([bool]$Found)
            $edges = if ($Found) { '{"node":' + $node + '}' } else { '' }
            '{"data":{"endpoints":{"totalRecords":' + [int]$Found + ',"edges":[' + $edges + '],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}'
        }
        $groups = '{"id":"1","name":"All Computers","type":"MANUAL_GROUP","filterEnabled":true,"managementRightsEnabled":false,"contentSet":null}'
        $type = {
            param([string]$Name, [string]$Kind, [string[]]$Fields, [string[]]$InputFields)
            $fieldText = if ($Fields) { '[' + (@($Fields | ForEach-Object { '{"name":"' + $_ + '"}' }) -join ',') + ']' } else { 'null' }
            $inputText = if ($InputFields) {
                '[' + (@($InputFields | ForEach-Object { $parts = $_ -split ':'; '{"name":"' + $parts[0] + '","type":{"name":"' + $parts[1] + '","kind":"INPUT_OBJECT","ofType":null}}' }) -join ',') + ']'
            } else { 'null' }
            '{"data":{"schemaType":{"name":"' + $Name + '","kind":"' + $Kind + '","fields":' + $fieldText + ',"inputFields":' + $inputText + '}}}'
        }

        $body = switch ($queryName) {
            'KnatConnectionTest' {
                '{"data":{"now":"2026-12-09T12:00:00Z","currentUserContext":{"user":{"id":"5","username":"jdoe","displayName":"Jane Doe"},"persona":{"id":"9","name":"KNAT Read Only"}}}}'
            }
            'KnatSchemaType' {
                switch ([string]$variables.typeName) {
                    'Endpoint' { & $type 'Endpoint' 'OBJECT' @('id', 'computerID', 'name', 'domainName', 'serialNumber', 'manufacturer', 'model', 'chassisType', 'isVirtual', 'isEncrypted', 'ipAddress', 'macAddresses', 'eidFirstSeen', 'eidLastSeen', 'os', 'primaryUser', 'lastLoggedInUser', 'installedApplications', 'sensorReadings') $null }
                    'EndpointFieldFilter' { & $type 'EndpointFieldFilter' 'INPUT_OBJECT' $null @('any:Boolean', 'filters:EndpointFieldFilter', 'memberOf:ComputerGroupRef', 'path:String', 'op:FieldFilterOp', 'value:String') }
                    'Cursor' { & $type 'Cursor' 'SCALAR' $null $null }
                    'EndpointSource' { & $type 'EndpointSource' 'INPUT_OBJECT' $null @('ts:TsSourceOptions', 'tds:TdsSourceOptions') }
                    'TsSourceOptions' { & $type 'TsSourceOptions' 'INPUT_OBJECT' $null @('expectedCount:Int', 'stableWaitTime:Int', 'maxWaitTime:Int', 'maxAge:Int') }
                    'ComputerGroup' { & $type 'ComputerGroup' 'OBJECT' @('id', 'name', 'type', 'filterEnabled', 'managementRightsEnabled', 'contentSet') $null }
                    default { '{"data":{"schemaType":null}}' }
                }
            }
            'KnatSchemaQueryArguments' {
                '{"data":{"schemaType":{"fields":[{"name":"endpoints","args":[{"name":"first","type":{"name":"Int","kind":"SCALAR","ofType":null}},' +
                '{"name":"after","type":{"name":"Cursor","kind":"SCALAR","ofType":null}},{"name":"filter","type":{"name":"EndpointFieldFilter","kind":"INPUT_OBJECT","ofType":null}},' +
                '{"name":"source","type":{"name":"EndpointSource","kind":"INPUT_OBJECT","ofType":null}}]}]}}}'
            }
            { $_ -in @('KnatEndpointByName', 'KnatEndpointByNameWithUser', 'KnatEndpointByNameMinimal', 'KnatInstalledApplications', 'KnatInstalledApplicationsFiltered') } {
                & $page (& $isMatch $variables.filter)
            }
            'KnatComputerGroups' { '{"data":{"computerGroups":{"edges":[{"node":' + $groups + '}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}' }
            'KnatComputerGroupByName' {
                if ([string]$variables.name -eq 'All Computers') { '{"data":{"computerGroup":' + $groups + '}}' } else { '{"data":{"computerGroup":null}}' }
            }
            'KnatComputerGroupMembership' {
                $member = ([string]$variables.groupName -eq 'All Computers' -and [string]$variables.name -ceq $stored)
                $edges = if ($member) { '{"node":{"id":"1","name":"pc1.example.mil"}}' } else { '' }
                '{"data":{"endpoints":{"edges":[' + $edges + ']}}}'
            }
            { $_ -like 'KnatLiveQuestion*' } {
                '{"data":{"endpoints":{"edges":[{"node":{"name":"pc1.example.mil","computerID":"101","sensorReadings":{"columns":[{"name":"Computer Name","values":["pc1.example.mil"]}]}}}],' +
                '"pageInfo":{"hasNextPage":false},"collectionInfo":{"active":false,"success":true,"expectedTotal":1,"respondedTotal":1,"respondedPercentage":100,"startCursor":"c1"}}}}'
            }
            default { throw "The fake Gateway has no answer for query '$queryName'." }
        }
        [pscustomobject]@{
            SchemaVersion = '1.0'; StatusCode = 200; Body = $body; BodyTooLarge = $false; RedirectHost = $null
            TransportError = 'None'; TransportMessage = $null; ExceptionType = $null; DurationMs = [long]5
        }
    }

    It 'refuses an operation root inside Documents\KNAT before any request' {
        $inside = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'KNAT\smoke-test-should-not-exist'
        { & $smokeScript -ServerUrl 'https://tanium.example.test' -OperationRoot $inside -AcknowledgeTaniumContact -ApiToken $script:TestToken } |
            Should Throw 'outside'
        Test-Path -LiteralPath $inside | Should Be $false
        Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
    }

    It 'runs every step against the simulated Gateway with no FAIL and writes a report without the token' {
        $root = Join-Path $TestDrive 'smoke'
        & $smokeScript -ServerUrl 'https://tanium.example.test' -OperationRoot $root -AcknowledgeTaniumContact -ApiToken $script:TestToken `
            -TestComputerName 'pc1' -IncludeLiveQuestion -WarningAction SilentlyContinue

        $reports = @(Get-ChildItem -LiteralPath $root -Filter 'tanium-smoke-*.txt')
        $reports.Count | Should Be 1
        $text = [IO.File]::ReadAllText($reports[0].FullName)
        $text.Contains($script:PlainToken) | Should Be $false
        $text | Should Not Match '\[FAIL\]'
        $text | Should Match '\[PASS\] 3 Connection: State=Connected'
        $text | Should Match '\[PASS\] 4 Schema: Endpoint has every field KNAT requests'
        $text | Should Match 'maxWaitTime=True'
        $text | Should Match "\[PASS\] 5 Endpoint: FQDN 'pc1\.example\.mil': Status=Found; MatchType=Exact"
        $text | Should Match "\[PASS\] 5 Endpoint: short name 'pc1': Status=Found; MatchType=ShortName"
        $text | Should Match '\[PASS\] 6 Applications: 2 row'
        $text | Should Match "\[PASS\] 7 Groups: Exact lookup of 'All Computers' returned 1 row"
        $text | Should Match '\[PASS\] 7 Groups: Membership of pc1: All Computers=True'
        $text | Should Match '\[PASS\] 8 Live question: Status=Responded'
        $text | Should Match '0 FAIL'
        Assert-MockCalled Read-Host -Times 1 -Exactly -Scope It
    }
}
