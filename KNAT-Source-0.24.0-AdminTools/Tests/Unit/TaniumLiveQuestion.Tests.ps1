#Requires -Version 5.1

# Live Tanium questions: Invoke-KNATTaniumQuestion, Start-KNATTaniumQuestion and
# Wait-KNATTaniumQuestion. The HTTP seam is mocked with a queue of synthetic responses and
# Start-Sleep is mocked, so nothing reaches the network and no test waits for real time, except
# the stop test, which runs the command in a child PowerShell with a replaced seam and stops it
# the way Ctrl+C and the GUI Cancel do. Every operation record is written under $TestDrive.

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function New-KNATQuestionTestConfiguration {
    param (
        [hashtable]$Api = @{},
        [hashtable]$LiveQuestion = @{},
        [bool]$ApiEnabled = $true,
        [object]$AllowLiveQuestions = $true
    )
    & (Get-Module -Name KNAT) {
        param ($Api, $LiveQuestion, $ApiEnabled, $AllowLiveQuestions)
        $configuration = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
        $configuration['Tanium']['api']['enabled'] = $ApiEnabled
        $configuration['Tanium']['api']['serverUrl'] = 'https://tanium.example.test'
        $configuration['Tanium']['api']['allowLiveQuestions'] = $AllowLiveQuestions
        $configuration['Tanium']['api']['liveQuestion']['sensorAllowList'] = @('Computer Name', 'IP Address')
        $configuration['Tanium']['api']['liveQuestion']['maximumWaitSeconds'] = 30
        $configuration['Tanium']['api']['liveQuestion']['stableWaitSeconds'] = 10
        $configuration['Tanium']['api']['liveQuestion']['pollIntervalSeconds'] = 5
        foreach ($key in $Api.Keys) { $configuration['Tanium']['api'][$key] = $Api[$key] }
        foreach ($key in $LiveQuestion.Keys) { $configuration['Tanium']['api']['liveQuestion'][$key] = $LiveQuestion[$key] }
        $configuration
    } $Api $LiveQuestion $ApiEnabled $AllowLiveQuestions
}

function New-KNATQuestionTestResponse {
    param ([int]$StatusCode = 200, [AllowNull()][string]$Body)
    [pscustomobject]@{
        SchemaVersion = '1.0'; StatusCode = $StatusCode; Body = $Body; BodyTooLarge = $false; RedirectHost = $null
        TransportError = 'None'; TransportMessage = $null; ExceptionType = $null; DurationMs = [long]5
    }
}

function Set-KNATQuestionTestQueue {
    param ([object[]]$Responses = @())
    $items = @(foreach ($response in $Responses) { if ($response -is [string]) { New-KNATQuestionTestResponse -Body $response } else { $response } })
    & (Get-Module -Name KNAT) {
        param ($Items)
        $script:KNATTestQueue = New-Object System.Collections.Queue
        foreach ($item in $Items) { $script:KNATTestQueue.Enqueue($item) }
        $script:KNATTestBodies = New-Object System.Collections.ArrayList
    } $items
}

function Get-KNATQuestionTestRequests {
    $bodies = & (Get-Module -Name KNAT) { @($script:KNATTestBodies) }
    @(foreach ($body in $bodies) { ConvertFrom-Json -InputObject $body })
}

function Get-KNATQuestionTestQueryName {
    param ($Request)
    if ($Request.query -match '^query (\w+)') { return $Matches[1] }
    return $null
}

# An endpoints answer with collectionInfo, as the guide's live-data examples show it.
function New-KNATQuestionTestBody {
    param (
        [string[]]$Nodes = @(),
        [bool]$Active = $true,
        [bool]$Success = $false,
        [AllowNull()][string]$Cursor = 's1',
        [int]$Expected = 2,
        [bool]$HasNextPage = $false,
        [switch]$NoCollectionInfo
    )
    $edges = @(foreach ($node in $Nodes) { '{"node":' + $node + '}' }) -join ','
    $responded = @($Nodes).Count
    $percentage = if ($Expected -gt 0) { [int](100 * $responded / $Expected) } else { 0 }
    $cursorText = if ([string]::IsNullOrEmpty($Cursor)) { 'null' } else { '"' + $Cursor + '"' }
    $collection = if ($NoCollectionInfo) { 'null' } else {
        '{"active":' + $Active.ToString().ToLowerInvariant() + ',"success":' + $Success.ToString().ToLowerInvariant() +
        ',"expectedTotal":' + $Expected + ',"respondedTotal":' + $responded + ',"respondedPercentage":' + $percentage + ',"startCursor":' + $cursorText + '}'
    }
    '{"data":{"endpoints":{"edges":[' + $edges + '],"pageInfo":{"hasNextPage":' + $HasNextPage.ToString().ToLowerInvariant() + '},"collectionInfo":' + $collection + '}}}'
}

function New-KNATQuestionTestNode {
    param ([string]$Name, [string[]]$Values = @('value'), [string]$Column = 'Computer Name', [string]$ExtraColumns = '')
    $valueText = @(foreach ($value in $Values) { '"' + $value + '"' }) -join ','
    '{"name":"' + $Name + '","computerID":"55","sensorReadings":{"columns":[{"name":"' + $Column + '","values":[' + $valueText + ']}' + $ExtraColumns + ']}}'
}

function Get-KNATQuestionTestError {
    param ([Parameter(Mandatory)][scriptblock]$ScriptBlock)
    try { $null = & $ScriptBlock } catch { return $_ }
    return $null
}

function Get-KNATQuestionTestOperation {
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

Describe 'KNAT Tanium live questions' {
    BeforeAll {
        $script:Module = Import-Module -Name $moduleManifest -Force -PassThru
        $script:PlainToken = 'token-0123456789abcdefABCDEF0123'
        $script:TestToken = ConvertTo-SecureString -String $script:PlainToken -AsPlainText -Force
        Set-KNATQuestionTestQueue
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Mock -ModuleName KNAT Invoke-RestMethod { throw 'Invoke-RestMethod tripwire: KNAT must not call it.' }
    Mock -ModuleName KNAT Invoke-WebRequest { throw 'Invoke-WebRequest tripwire: a network call was attempted.' }
    Mock -ModuleName KNAT Get-KNATTaniumClientCertificateCandidate { @() }
    Mock -ModuleName KNAT Start-Sleep { }
    Mock -ModuleName KNAT Invoke-KNATTaniumHttpRequest {
        $null = $script:KNATTestBodies.Add((New-Object Text.UTF8Encoding($false)).GetString($Body))
        if ($script:KNATTestQueue.Count -eq 0) { throw 'Unexpected Tanium request: the test queue is empty.' }
        $script:KNATTestQueue.Dequeue()
    }

    Context 'Command shape, gates and limits (no request, no record)' {
        It 'is exported with ShouldProcess and ConfirmImpact High' {
            $command = Get-Command -Module KNAT -Name 'Invoke-KNATTaniumQuestion'
            (Get-Help -Name 'Invoke-KNATTaniumQuestion').Synopsis | Should Not BeNullOrEmpty
            $binding = @($command.ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] })[0]
            $binding.SupportsShouldProcess | Should Be $true
            [string]$binding.ConfirmImpact | Should Be 'High'
            $command.Parameters['ApiToken'].ParameterType | Should Be ([System.Security.SecureString])
            $command.Parameters.ContainsKey('WhatIf') | Should Be $true
            $command.Parameters.ContainsKey('Confirm') | Should Be $true
        }

        It 'refuses with the live-question gate closed, even when the API gate is open' {
            $root = Join-Path $TestDrive 'lq-gates'
            $cases = @(
                @{ Code = 'KNAT_TANIUM_LIVE_QUESTIONS_DISABLED'; Configuration = (New-KNATQuestionTestConfiguration -AllowLiveQuestions $false) }
                @{ Code = 'KNAT_TANIUM_LIVE_QUESTIONS_DISABLED'; Configuration = (New-KNATQuestionTestConfiguration -AllowLiveQuestions 'true') }
                @{ Code = 'KNAT_TANIUM_DISABLED'; Configuration = (New-KNATQuestionTestConfiguration -ApiEnabled $false) }
            )
            foreach ($case in $cases) {
                $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration $case.Configuration -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
                $failure.FullyQualifiedErrorId | Should BeExactly $case.Code
            }
            $shipped = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'lq1\u.json') -LastValidConfigurationPath (Join-Path $TestDrive 'lq1\l.json') -DoNotUpdateLastValid
            (Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration $shipped -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_LIVE_QUESTIONS_DISABLED'
            Test-Path -LiteralPath $root | Should Be $false
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'refuses every sensor while the allow-list is empty, and sensors not on it' {
            $root = Join-Path $TestDrive 'lq-allow'
            $empty = New-KNATQuestionTestConfiguration -LiveQuestion @{ sensorAllowList = @() }
            $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration $empty -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SENSOR_NOT_ALLOWED'
            $failure.Exception.Message | Should Match 'sensorAllowList is empty'
            $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Running Processes' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SENSOR_NOT_ALLOWED'
            $failure.Exception.Message | Should Match 'Allowed sensors: Computer Name, IP Address'
            Test-Path -LiteralPath $root | Should Be $false
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'caps the targets at maximumTargets and never above 25' {
            $root = Join-Path $TestDrive 'lq-cap'
            $three = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1', 'pc2', 'pc3' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration -LiveQuestion @{ maximumTargets = 2 }) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
            $three.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_TOO_MANY_NAMES'
            $three.Exception.Message | Should Match 'maximumTargets'
            $names26 = @(1..26 | ForEach-Object { 'pc{0}' -f $_ })
            $over = New-KNATQuestionTestConfiguration -LiveQuestion @{ maximumTargets = 30 }
            $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName $names26 -Sensor 'Computer Name' -Configuration $over -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_TOO_MANY_NAMES'
            $failure.Exception.Message | Should Match 'at most 25'
            $null = Invoke-KNATTaniumQuestion -ComputerName ($names26[0..24]) -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WhatIf
            Test-Path -LiteralPath $root | Should Be $false
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'refuses waits above the configured limits' {
            $root = Join-Path $TestDrive 'lq-wait'
            $configuration = New-KNATQuestionTestConfiguration
            foreach ($call in @(
                    { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -MaximumWaitSeconds 60 -Configuration $configuration -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false },
                    { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -StableWaitSeconds 20 -Configuration $configuration -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false },
                    { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -StableWaitSeconds 10 -MaximumWaitSeconds 10 -Configuration $configuration -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
                )) {
                (Get-KNATQuestionTestError $call).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_WAIT_LIMIT'
            }
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'sends nothing and writes no record with -WhatIf' {
            $root = Join-Path $TestDrive 'lq-whatif'
            Set-KNATQuestionTestQueue
            $output = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -WhatIf)
            $output.Count | Should Be 0
            Test-Path -LiteralPath $root | Should Be $false
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'lets the GUI path skip no check: Start-KNATTaniumQuestion re-checks gate, allow-list and cap' {
            $root = Join-Path $TestDrive 'lq-start-checks'
            $start = {
                param ($Configuration, $Names, $Sensor)
                & $script:Module {
                    param ($Configuration, $Names, $Sensor, $Token, $Root)
                    $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
                    Start-KNATTaniumQuestion -Settings $settings -ComputerName $Names -Sensor $Sensor -ApiToken $Token -OperationRoot $Root
                } $Configuration $Names $Sensor $script:TestToken $root
            }
            (Get-KNATQuestionTestError { & $start (New-KNATQuestionTestConfiguration -AllowLiveQuestions $false) @('pc1') 'Computer Name' }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_LIVE_QUESTIONS_DISABLED'
            (Get-KNATQuestionTestError { & $start (New-KNATQuestionTestConfiguration) @('pc1') 'Uptime' }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SENSOR_NOT_ALLOWED'
            (Get-KNATQuestionTestError { & $start (New-KNATQuestionTestConfiguration -LiveQuestion @{ maximumTargets = 1 }) @('pc1', 'pc2') 'Computer Name' }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_TOO_MANY_NAMES'
            Test-Path -LiteralPath $root | Should Be $false
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }
    }

    Context 'Asking and waiting' {
        It 'issues once, polls the same collection with refresh and records a TaniumLiveQuestion operation' {
            $root = Join-Path $TestDrive 'lq-happy'
            $second = '{"name":"Uptime Days","values":["3"]}'
            Set-KNATQuestionTestQueue @(
                (New-KNATQuestionTestBody),
                (New-KNATQuestionTestBody -Success $true -Nodes @((New-KNATQuestionTestNode -Name 'PC1.example.mil' -Values @('PC1') -ExtraColumns (',' + $second)), (New-KNATQuestionTestNode -Name 'pc2.example.mil' -Values @('PC2', 'PC2-ALT'))))
            )
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1', 'pc2.example.mil' -Sensor 'computer name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows.Count | Should Be 2
            $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.QuestionResult'
            $rows[0].ComputerName | Should BeExactly 'pc1'
            $rows[0].TaniumName | Should BeExactly 'PC1.example.mil'
            $rows[0].Status | Should Be 'Responded'
            $rows[0].Sensor | Should BeExactly 'Computer Name'
            @($rows[0].Readings).Count | Should Be 2
            $rows[0].Readings[0].Column | Should BeExactly 'Computer Name'
            $rows[0].ValueText | Should BeExactly 'Computer Name: PC1 / Uptime Days: 3'
            $rows[1].ValueText | Should BeExactly 'Computer Name: PC2; PC2-ALT'
            $rows[0].CollectionComplete | Should Be $true
            $rows[0].TimedOut | Should Be $false
            $rows[0].ExpectedTotal | Should Be 2
            $rows[0].RespondedTotal | Should Be 2
            $rows[0].RespondedPercentage | Should Be 100
            $rows[0].Server | Should BeExactly 'tanium.example.test'
            @($warnings).Count | Should Be 0

            $requests = @(Get-KNATQuestionTestRequests)
            $requests.Count | Should Be 2
            Get-KNATQuestionTestQueryName $requests[0] | Should Be 'KnatLiveQuestion'
            Get-KNATQuestionTestQueryName $requests[1] | Should Be 'KnatLiveQuestionRefresh'
            $issue = $requests[0].variables
            $issue.first | Should Be 100
            $issue.expectedCount | Should Be 2
            $issue.stableWaitTime | Should Be 10
            $issue.maxWaitTime | Should Be 30
            $issue.sensorName | Should BeExactly 'Computer Name'
            $issue.filter.any | Should Be $true
            @($issue.filter.filters).Count | Should Be 3
            $issue.filter.filters[0].op | Should Be 'EQ'
            $issue.filter.filters[0].value | Should BeExactly 'pc1'
            $issue.filter.filters[1].op | Should Be 'STARTS_WITH'
            $issue.filter.filters[1].value | Should BeExactly 'pc1.'
            $issue.filter.filters[2].value | Should BeExactly 'pc2.example.mil'
            ($null -eq $issue.PSObject.Properties['refresh']) | Should Be $true
            $requests[0].query | Should Match 'source: \{ts: \{expectedCount: \$expectedCount, stableWaitTime: \$stableWaitTime, maxWaitTime: \$maxWaitTime\}\}'
            $requests[1].variables.refresh | Should BeExactly 's1'
            ($requests[1].variables.maxWaitTime -ge 1 -and $requests[1].variables.maxWaitTime -le 30) | Should Be $true
            Assert-MockCalled -ModuleName KNAT -CommandName Start-Sleep -Times 1 -Exactly -Scope It -ParameterFilter { $Seconds -eq 5 }

            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Function | Should Be 'Invoke-KNATTaniumQuestion'
            $record.Operation.Category | Should Be 'TaniumLiveQuestion'
            $record.Operation.StateChanging | Should Be $true
            $record.Operation.ReadOnly | Should Be $false
            $record.Operation.Status | Should Be 'Completed'
            $record.Operation.SucceededCount | Should Be 2
            $record.Results.Count | Should Be 2
            foreach ($result in $record.Results) {
                $result.StateChanging | Should Be $true
                $result.Changed | Should Be $false
                $result.Status | Should Be 'Responded'
                $result.Provider | Should Be 'Tanium'
                $result.Transport | Should Be 'TaniumGateway'
            }
            $record.Progress | Should Match 'Issuing the live Tanium question'
            $record.Progress | Should Match 'Waiting for answers: 2 responded of 2 expected \(100%\)'
            $record.Text.Contains('s1') | Should Be $false
            $record.Text.Contains($script:PlainToken) | Should Be $false
        }

        It 'refreshes with the newest startCursor' {
            Set-KNATQuestionTestQueue @(
                (New-KNATQuestionTestBody -Cursor 's1' -Expected 1),
                (New-KNATQuestionTestBody -Cursor 's2' -Expected 1),
                (New-KNATQuestionTestBody -Cursor 's2' -Expected 1 -Success $true -Nodes @((New-KNATQuestionTestNode -Name 'pc1.example.mil')))
            )
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'lq-cursor') -Confirm:$false)
            $rows[0].Status | Should Be 'Responded'
            $requests = @(Get-KNATQuestionTestRequests)
            $requests.Count | Should Be 3
            $requests[1].variables.refresh | Should BeExactly 's1'
            $requests[2].variables.refresh | Should BeExactly 's2'
        }

        It 'stops at KNAT''s deadline with TimedOut and the partial answers' {
            $root = Join-Path $TestDrive 'lq-timeout'
            $answered = New-KNATQuestionTestBody -Nodes @((New-KNATQuestionTestNode -Name 'pc1.example.mil'))
            Set-KNATQuestionTestQueue @((New-KNATQuestionTestBody), $answered, $answered)
            $configuration = New-KNATQuestionTestConfiguration -LiveQuestion @{ maximumWaitSeconds = 10; stableWaitSeconds = 5; pollIntervalSeconds = 5 }
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1', 'pc2' -Sensor 'Computer Name' -Configuration $configuration -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue)
            ($rows | ForEach-Object { '{0}={1}' -f $_.ComputerName, $_.Status }) -join ',' | Should BeExactly 'pc1=Responded,pc2=NoResponse'
            $rows[0].TimedOut | Should Be $true
            $rows[1].TimedOut | Should Be $true
            $rows[1].CollectionComplete | Should Be $false
            @($rows[1].Readings).Count | Should Be 0
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_QUESTION_TIMEOUT'
            @(Get-KNATQuestionTestRequests).Count | Should Be 3
            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Status | Should Be 'CompletedWithErrors'
            $record.Operation.SucceededCount | Should Be 1
            $record.Operation.TimedOutCount | Should Be 1
            $record.Results[1].Status | Should Be 'NoResponse'
            $record.Results[1].Succeeded | Should Be $false
            $record.Results[1].Error | Should BeNullOrEmpty
        }

        It 'stops polling when the collection ends without success' {
            $root = Join-Path $TestDrive 'lq-inactive'
            Set-KNATQuestionTestQueue @((New-KNATQuestionTestBody -Expected 1), (New-KNATQuestionTestBody -Expected 1 -Active $false))
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows[0].Status | Should Be 'NoResponse'
            $rows[0].TimedOut | Should Be $false
            @(Get-KNATQuestionTestRequests).Count | Should Be 2
            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Status | Should Be 'CompletedWithErrors'
            $record.Operation.FailedCount | Should Be 1
            $record.Operation.TimedOutCount | Should Be 0
        }

        It 'does not poll when the first answer is already complete' {
            Set-KNATQuestionTestQueue @((New-KNATQuestionTestBody -Expected 1 -Success $true -Nodes @((New-KNATQuestionTestNode -Name 'pc1.example.mil'))))
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'IP Address' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'lq-fast') -Confirm:$false)
            $rows[0].Status | Should Be 'Responded'
            @(Get-KNATQuestionTestRequests).Count | Should Be 1
            Assert-MockCalled -ModuleName KNAT -CommandName Start-Sleep -Times 0 -Exactly -Scope It
        }

        It 'never retries the request that issues the question (503)' {
            $root = Join-Path $TestDrive 'lq-busy'
            Set-KNATQuestionTestQueue @((New-KNATQuestionTestResponse -StatusCode 503 -Body 'busy'), (New-KNATQuestionTestBody))
            $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_BUSY'
            @(Get-KNATQuestionTestRequests).Count | Should Be 1
            Assert-MockCalled -ModuleName KNAT -CommandName Start-Sleep -Times 0 -Exactly -Scope It
            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Status | Should Be 'Failed'
            $record.Operation.FailedCount | Should Be 1
            $record.Results[0].Status | Should Be 'Failed'
            $record.Results[0].Data.QuestionIssued | Should Be 'Unknown'
            $record.Results[0].Error.Code | Should Be 'KNAT_TANIUM_BUSY'
            $record.Progress | Should Match 'may or may not have been issued'
        }

        It 'asks again without maxWaitTime only when the schema rejects maxWaitTime' {
            $root = Join-Path $TestDrive 'lq-nomaxwait'
            $rejected = New-KNATQuestionTestResponse -StatusCode 400 -Body '{"errors":[{"message":"Field \"maxWaitTime\" is not defined by type \"TSDataSourceInput\".","extensions":{"code":"GRAPHQL_VALIDATION_FAILED"}}]}'
            Set-KNATQuestionTestQueue @($rejected, (New-KNATQuestionTestBody -Expected 1), (New-KNATQuestionTestBody -Expected 1 -Success $true -Nodes @((New-KNATQuestionTestNode -Name 'pc1.example.mil'))))
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows[0].Status | Should Be 'Responded'
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_MAXWAIT_UNSUPPORTED'
            $requests = @(Get-KNATQuestionTestRequests)
            ($requests | ForEach-Object { Get-KNATQuestionTestQueryName $_ }) -join ',' | Should BeExactly 'KnatLiveQuestion,KnatLiveQuestionNoMaxWait,KnatLiveQuestionNoMaxWaitRefresh'
            ($null -eq $requests[1].variables.PSObject.Properties['maxWaitTime']) | Should Be $true
            ($null -eq $requests[2].variables.PSObject.Properties['maxWaitTime']) | Should Be $true
            $requests[1].query | Should Not Match 'maxWaitTime'
            (Get-KNATQuestionTestOperation -Root $root).Operation.Status | Should Be 'Completed'
        }

        It 'does not ask again for any other schema error' {
            $root = Join-Path $TestDrive 'lq-schema'
            $rejected = New-KNATQuestionTestResponse -StatusCode 400 -Body '{"errors":[{"message":"Cannot query field \"sensorReadings\".","extensions":{"code":"GRAPHQL_VALIDATION_FAILED"}}]}'
            Set-KNATQuestionTestQueue @($rejected, (New-KNATQuestionTestBody))
            $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SCHEMA_MISMATCH'
            @(Get-KNATQuestionTestRequests).Count | Should Be 1
            (Get-KNATQuestionTestOperation -Root $root).Operation.Status | Should Be 'Failed'
        }

        It 'maps a sensor that needs parameters' {
            Set-KNATQuestionTestQueue @('{"data":{"endpoints":null},"errors":[{"message":"missing parameter","extensions":{"code":"validation_param_missing"}}]}')
            $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'lq-param') -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SENSOR_PARAMETERS_REQUIRED'
        }

        It 'returns the answers received so far when a refresh fails, without leaking token text' {
            $root = Join-Path $TestDrive 'lq-pollfail'
            $canary = 'token-CANARY0123456789abcdef'
            Set-KNATQuestionTestQueue @(
                (New-KNATQuestionTestBody -Nodes @((New-KNATQuestionTestNode -Name 'pc1.example.mil'))),
                (New-KNATQuestionTestResponse -StatusCode 401 -Body ('rejected ' + $canary))
            )
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1', 'pc2' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue)
            ($rows | ForEach-Object { '{0}={1}' -f $_.ComputerName, $_.Status }) -join ',' | Should BeExactly 'pc1=Responded,pc2=NoResponse'
            $rows[1].TimedOut | Should Be $false
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_TOKEN_REJECTED.*KNAT stopped waiting'
            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Status | Should Be 'CompletedWithErrors'
            $record.Results[1].Error.Code | Should Be 'KNAT_TANIUM_TOKEN_REJECTED'
            $record.Text.Contains('CANARY') | Should Be $false
            (@($warnings) -join ' ').Contains('CANARY') | Should Be $false
            (ConvertTo-Json -InputObject $rows -Depth 20).Contains('CANARY') | Should Be $false
        }

        It 'matches short names to several endpoints, ignores unmatched answers and warns about a second page' {
            Set-KNATQuestionTestQueue @(
                (New-KNATQuestionTestBody -Expected 1 -Success $true -HasNextPage $true -Nodes @(
                        (New-KNATQuestionTestNode -Name 'pc1.a.mil' -Values @('A')),
                        (New-KNATQuestionTestNode -Name 'PC1.B.MIL' -Values @('B')),
                        (New-KNATQuestionTestNode -Name 'pc10.a.mil' -Values @('X'))))
            )
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'lq-match') -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue)
            ($rows | ForEach-Object { $_.TaniumName }) -join ',' | Should BeExactly 'pc1.a.mil,PC1.B.MIL'
            ($rows | ForEach-Object { $_.ComputerName }) -join ',' | Should BeExactly 'pc1,pc1'
            (@($warnings) -join ' ') | Should Match "KNAT_TANIUM_UNMATCHED_ANSWER: The endpoint 'pc10.a.mil'"
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_TRUNCATED'
        }

        It 'stops waiting without a cursor and says why' {
            Set-KNATQuestionTestQueue @((New-KNATQuestionTestBody -Expected 1 -Cursor $null))
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot (Join-Path $TestDrive 'lq-nocursor') -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue)
            $rows[0].Status | Should Be 'NoResponse'
            (@($warnings) -join ' ') | Should Match 'KNAT_TANIUM_NO_CURSOR'
            @(Get-KNATQuestionTestRequests).Count | Should Be 1
        }
    }

    Context 'Stop-KNATOperation while waiting' {
        Mock -ModuleName KNAT Test-KNATCancellationRequested { $true }

        It 'records the unanswered targets Cancelled and says the question continues on the server' {
            $root = Join-Path $TestDrive 'lq-stop-request'
            Set-KNATQuestionTestQueue @((New-KNATQuestionTestBody -Nodes @((New-KNATQuestionTestNode -Name 'pc1.example.mil'))))
            $rows = @(Invoke-KNATTaniumQuestion -ComputerName 'pc1', 'pc2' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue)
            ($rows | ForEach-Object { '{0}={1}' -f $_.ComputerName, $_.Status }) -join ',' | Should BeExactly 'pc1=Responded,pc2=Cancelled'
            (@($warnings) -join ' ') | Should Match 'continues on the Tanium Server until it expires'
            @(Get-KNATQuestionTestRequests).Count | Should Be 1
            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Status | Should Be 'Cancelled'
            $record.Operation.CancelledCount | Should Be 1
            $record.Results[1].Status | Should Be 'Cancelled'
            $record.Progress | Should Match 'Waiting stopped. The question was issued and continues on the Tanium Server until it expires.'
        }
    }

    Context 'Interruptions' {
        It 'closes the operation Interrupted with KNAT_TANIUM_INTERRUPTED when issuing is interrupted' {
            $root = Join-Path $TestDrive 'lq-int-start'
            Set-KNATQuestionTestQueue
            $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
            $failure.Exception.Message | Should Match 'test queue is empty'
            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Status | Should Be 'Interrupted'
            $record.Results[0].Status | Should Be 'Interrupted'
            $record.Results[0].Error.Code | Should Be 'KNAT_TANIUM_INTERRUPTED'
            $record.Results[0].Error.Summary | Should Match 'may or may not have been issued'
        }

        It 'closes the operation Interrupted when an unexpected error ends the wait' {
            $root = Join-Path $TestDrive 'lq-int-wait'
            Set-KNATQuestionTestQueue @((New-KNATQuestionTestBody -Expected 1))
            $failure = Get-KNATQuestionTestError { Invoke-KNATTaniumQuestion -ComputerName 'pc1' -Sensor 'Computer Name' -Configuration (New-KNATQuestionTestConfiguration) -ApiToken $script:TestToken -OperationRoot $root -Confirm:$false }
            $failure.Exception.Message | Should Match 'test queue is empty'
            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Status | Should Be 'Interrupted'
            $record.Results[0].Status | Should Be 'Cancelled'
        }

        It 'refuses to wait twice on the same question state' {
            Set-KNATQuestionTestQueue @((New-KNATQuestionTestBody -Expected 1 -Success $true -Nodes @((New-KNATQuestionTestNode -Name 'pc1.example.mil'))))
            $failure = Get-KNATQuestionTestError {
                & $script:Module {
                    param ($Configuration, $Token, $Root)
                    $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
                    $state = Start-KNATTaniumQuestion -Settings $settings -ComputerName 'pc1' -Sensor 'Computer Name' -ApiToken $Token -OperationRoot $Root
                    $null = Wait-KNATTaniumQuestion -State $state -Settings $settings -ApiToken $Token
                    $null = Wait-KNATTaniumQuestion -State $state -Settings $settings -ApiToken $Token
                } (New-KNATQuestionTestConfiguration) $script:TestToken (Join-Path $TestDrive 'lq-twice')
            }
            $failure.Exception.Message | Should Match 'already recorded as Completed'
        }
    }

    Context 'Stopping the wait like Ctrl+C or the GUI Cancel' {
        It 'records every unanswered target Cancelled and the operation Cancelled' {
            $root = Join-Path $TestDrive 'lq-pipeline-stop'
            # A child PowerShell in this process, as the GUI worker is. Its seam is replaced by
            # a function that answers "collection still active"; Start-Sleep is real, and
            # PowerShell.Stop() stops the pipeline during the wait.
            $child = {
                param ($Manifest, $Root)
                $ErrorActionPreference = 'Stop'
                $module = Import-Module -Name $Manifest -Force -PassThru
                & $module {
                    function script:Invoke-KNATTaniumHttpRequest {
                        param ($Uri, $ApiToken, $Body, $TimeoutSeconds, $ClientCertificate)
                        [pscustomobject]@{
                            SchemaVersion = '1.0'; StatusCode = 200; BodyTooLarge = $false; RedirectHost = $null
                            Body = '{"data":{"endpoints":{"edges":[],"pageInfo":{"hasNextPage":false},"collectionInfo":{"active":true,"success":false,"expectedTotal":2,"respondedTotal":0,"respondedPercentage":0,"startCursor":"s1"}}}}'
                            TransportError = 'None'; TransportMessage = $null; ExceptionType = $null; DurationMs = [long]1
                        }
                    }
                }
                $configuration = & $module {
                    $settings = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
                    $settings['Tanium']['api']['enabled'] = $true
                    $settings['Tanium']['api']['serverUrl'] = 'https://tanium.example.test'
                    $settings['Tanium']['api']['allowLiveQuestions'] = $true
                    $settings['Tanium']['api']['liveQuestion']['sensorAllowList'] = @('Computer Name')
                    $settings['Tanium']['api']['liveQuestion']['pollIntervalSeconds'] = 2
                    $settings
                }
                $token = ConvertTo-SecureString -String 'token-0123456789abcdefABCDEF0123' -AsPlainText -Force
                Invoke-KNATTaniumQuestion -ComputerName 'pc1', 'pc2' -Sensor 'Computer Name' -Configuration $configuration -ApiToken $token -OperationRoot $Root -Confirm:$false
            }
            $powerShell = [powershell]::Create()
            try {
                $null = $powerShell.AddScript($child.ToString()).AddArgument($moduleManifest).AddArgument($root)
                $null = $powerShell.BeginInvoke()
                $issued = $false
                $clock = [Diagnostics.Stopwatch]::StartNew()
                while (-not $issued -and $clock.Elapsed.TotalSeconds -lt 60) {
                    [Threading.Thread]::Sleep(100)
                    foreach ($progress in @(Get-ChildItem -LiteralPath $root -Filter 'progress.jsonl' -Recurse -ErrorAction SilentlyContinue)) {
                        if ([IO.File]::ReadAllText($progress.FullName).Contains('was issued')) { $issued = $true }
                    }
                }
                $issued | Should Be $true
                $powerShell.Stop()
            }
            finally {
                $powerShell.Dispose()
            }
            $record = Get-KNATQuestionTestOperation -Root $root
            $record.Operation.Status | Should Be 'Cancelled'
            $record.Operation.CancelledCount | Should Be 2
            ($record.Results | ForEach-Object { $_.Status }) -join ',' | Should BeExactly 'Cancelled,Cancelled'
            $record.Progress | Should Match 'continues on the Tanium Server until it expires'
        }
    }
}
