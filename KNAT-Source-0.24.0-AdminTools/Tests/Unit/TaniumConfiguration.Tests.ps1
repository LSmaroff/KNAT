#Requires -Version 5.1

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function Test-KNATTaniumTestOverride {
    param ([Parameter(Mandatory)][string]$Json)
    $path = Join-Path -Path $TestDrive -ChildPath ('override-' + [guid]::NewGuid().ToString('N') + '.json')
    [IO.File]::WriteAllText($path, $Json, (New-Object Text.UTF8Encoding($false)))
    $warnings = $null
    $result = Test-KNATConfiguration -Path $path -WarningVariable warnings -WarningAction SilentlyContinue
    [pscustomobject]@{
        IsValid  = $result.IsValid
        Errors   = @($result.Errors)
        Warnings = @($warnings | ForEach-Object { [string]$_ })
        Text     = (@($result.Errors) -join ' | ')
    }
}

Describe 'KNAT Tanium Gateway configuration' {
    BeforeAll {
        $script:Module = Import-Module -Name $moduleManifest -Force -PassThru
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Context 'Shipped defaults' {
        It 'ships the API and token persistence on, live questions off, and no server' {
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'none-last.json')
            $configuration.Source | Should Be 'ShippedDefault'
            $api = $configuration.EffectiveConfiguration['Tanium']['api']
            # 0.24.0: an operator sets Tanium up in the tab, so the API gate and token persistence
            # ship on. Live questions stay off, and with no server nothing is contacted.
            foreach ($gate in @('enabled', 'allowLiveQuestions', 'allowTokenPersistence')) {
                ($api[$gate] -is [bool]) | Should Be $true
            }
            $api['enabled'] | Should Be $true
            $api['allowTokenPersistence'] | Should Be $true
            $api['allowLiveQuestions'] | Should Be $false
            $api['tokenExpiryWarningDays'] | Should Be 2
            $configuration.EffectiveConfiguration['Tanium']['enabled'] | Should Be $true
            $api['serverUrl'] | Should BeExactly ''
            $api['clientCertificateMode'] | Should BeExactly 'None'
            $api['clientCertificateThumbprint'] | Should BeExactly ''
            $api['requestTimeoutSeconds'] | Should Be 60
            $api['pageSize'] | Should Be 100
            $api['maximumResults'] | Should Be 500
            $api['busyRetryCount'] | Should Be 1
            $api['busyRetryDelaySeconds'] | Should Be 60
            $api['liveQuestion']['maximumTargets'] | Should Be 25
            @($api['liveQuestion']['sensorAllowList']).Count | Should Be 0
            ($api['liveQuestion']['sensorAllowList'] -is [System.Collections.IList]) | Should Be $true
        }

        It 'validates the shipped configuration without errors or warnings' {
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'none-last.json')
            $validation = & $script:Module { param($Effective) Test-KNATConfigurationData -Configuration $Effective } $configuration.EffectiveConfiguration
            $validation.IsValid | Should Be $true
            @($validation.Warnings).Count | Should Be 0
        }

        It 'stores no token, credential, proxy, path or bypass key in the shipped Tanium section' {
            $defaults = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Config\default.settings.json')))
            $defaultsText = ConvertTo-Json -InputObject $defaults.Tanium -Depth 8
            $defaultsText | Should Match 'allowTokenPersistence'
            foreach ($forbidden in @('token"', 'apiToken', 'session', 'password', 'username', 'proxy', 'graphqlPath', 'maxAge', 'skipCertificate', 'restFallback')) {
                $defaultsText.IndexOf($forbidden, [StringComparison]::OrdinalIgnoreCase) | Should Be -1
            }
        }
    }

    Context 'Accepted values' {
        It 'accepts a complete, opened Tanium API section' {
            $result = Test-KNATTaniumTestOverride -Json '{"Tanium":{"api":{"enabled":true,"serverUrl":"https://tanium.example.mil:8443/","clientCertificateMode":"SmartCard","clientCertificateThumbprint":"0123456789abcdef0123456789ABCDEF01234567","allowTokenPersistence":true,"allowLiveQuestions":true,"liveQuestion":{"sensorAllowList":["Computer Name","Last Reboot"],"maximumTargets":25}}}}'
            $result.Text | Should BeExactly ''
            $result.IsValid | Should Be $true
            @($result.Warnings).Count | Should Be 0
        }

        It 'keeps an older user file without Tanium.api valid' {
            $result = Test-KNATTaniumTestOverride -Json '{"Tanium":{"enabled":true,"displayServerNames":true}}'
            $result.IsValid | Should Be $true
        }

        It 'accepts an empty server URL with the API enabled (commands report NOT_CONFIGURED)' {
            $result = Test-KNATTaniumTestOverride -Json '{"Tanium":{"api":{"enabled":true,"serverUrl":""}}}'
            $result.IsValid | Should Be $true
        }
    }

    Context 'Rejected values' {
        $cases = @(
            @{ Json = '{"Tanium":{"api":{"serverUrl":"http://tanium.example.mil"}}}'; Pattern = 'must start with https://' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":"https://user@tanium.example.mil"}}}'; Pattern = 'user name, path, query or fragment' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":"https://tanium.example.mil/plugin"}}}'; Pattern = 'user name, path, query or fragment' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":"https://tanium.example.mil?x=1"}}}'; Pattern = 'user name, path, query or fragment' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":"https://tanium.example.mil#top"}}}'; Pattern = 'user name, path, query or fragment' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":"https://tanium example.mil"}}}'; Pattern = 'must not contain whitespace' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":"https://tanium.example.mil:0"}}}'; Pattern = 'port must be 1 through 65535' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":"https://tanium.example.mil:65536"}}}'; Pattern = 'port must be 1 through 65535' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":"https://[::1]"}}}'; Pattern = 'host name and an optional port' }
            @{ Json = '{"Tanium":{"api":{"serverUrl":["https://a"]}}}'; Pattern = 'serverUrl must be a text value' }
            @{ Json = '{"Tanium":{"api":{"clientCertificateThumbprint":"0123456789abcdef0123456789ABCDEF0123456"}}}'; Pattern = '40 hexadecimal characters' }
            @{ Json = '{"Tanium":{"api":{"clientCertificateThumbprint":"01 23 45 67 89 ab cd ef 01 23 45 67 89 AB CD EF 01 23 45 67"}}}'; Pattern = '40 hexadecimal characters' }
            @{ Json = '{"Tanium":{"api":{"clientCertificateMode":"Auto"}}}'; Pattern = "clientCertificateMode has unsupported value 'Auto'" }
            @{ Json = '{"Tanium":{"api":{"enabled":"false"}}}'; Pattern = 'Tanium.api.enabled must be a Boolean value' }
            @{ Json = '{"Tanium":{"api":{"allowLiveQuestions":1}}}'; Pattern = 'Tanium.api.allowLiveQuestions must be a Boolean value' }
            @{ Json = '{"Tanium":{"api":{"allowTokenPersistence":"true"}}}'; Pattern = 'Tanium.api.allowTokenPersistence must be a Boolean value' }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"maximumTargets":26}}}}'; Pattern = 'maximumTargets must be an integer from 1 through 25' }
            @{ Json = '{"Tanium":{"api":{"pageSize":200,"maximumResults":100}}}'; Pattern = 'pageSize cannot exceed Tanium.api.maximumResults' }
            @{ Json = '{"Tanium":{"api":{"pageSize":501,"maximumResults":5000}}}'; Pattern = 'pageSize must be an integer from 1 through 500' }
            @{ Json = '{"Tanium":{"api":{"requestTimeoutSeconds":4}}}'; Pattern = 'requestTimeoutSeconds must be an integer from 5 through 300' }
            @{ Json = '{"Tanium":{"api":{"maximumResults":5001}}}'; Pattern = 'maximumResults must be an integer from 1 through 5000' }
            @{ Json = '{"Tanium":{"api":{"maximumLookupNames":101}}}'; Pattern = 'maximumLookupNames must be an integer from 1 through 100' }
            @{ Json = '{"Tanium":{"api":{"maximumMembershipGroups":0}}}'; Pattern = 'maximumMembershipGroups must be an integer from 1 through 500' }
            @{ Json = '{"Tanium":{"api":{"busyRetryCount":3}}}'; Pattern = 'busyRetryCount must be an integer from 0 through 2' }
            @{ Json = '{"Tanium":{"api":{"busyRetryDelaySeconds":9}}}'; Pattern = 'busyRetryDelaySeconds must be an integer from 10 through 120' }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"stableWaitSeconds":30,"maximumWaitSeconds":30}}}}'; Pattern = 'stableWaitSeconds must be lower than' }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"pollIntervalSeconds":20,"maximumWaitSeconds":20,"stableWaitSeconds":5}}}}'; Pattern = 'pollIntervalSeconds must be lower than' }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"maximumWaitSeconds":601}}}}'; Pattern = 'maximumWaitSeconds must be an integer from 10 through 600' }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"sensorAllowList":["Computer Name","computer name"]}}}}'; Pattern = "contains 'computer name' more than once" }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"sensorAllowList":["Bad\tName"]}}}}'; Pattern = 'without control characters' }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"sensorAllowList":[""]}}}}'; Pattern = 'without control characters' }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"sensorAllowList":[5]}}}}'; Pattern = 'without control characters' }
            @{ Json = '{"Tanium":{"api":{"liveQuestion":{"sensorAllowList":"Computer Name"}}}}'; Pattern = 'sensorAllowList must be an array' }
        )
        foreach ($case in $cases) {
            It "rejects $($case.Json)" {
                $result = Test-KNATTaniumTestOverride -Json $case.Json
                $result.IsValid | Should Be $false
                $result.Text | Should Match ([regex]::Escape($case.Pattern))
            }
        }

        It 'rejects more than 50 sensor names' {
            $names = @(1..51 | ForEach-Object { '"Sensor {0}"' -f $_ }) -join ','
            $result = Test-KNATTaniumTestOverride -Json ('{"Tanium":{"api":{"liveQuestion":{"sensorAllowList":[' + $names + ']}}}}')
            $result.IsValid | Should Be $false
            $result.Text | Should Match 'at most 50 sensor names'
        }

        It 'rejects a server URL longer than 255 characters' {
            $result = Test-KNATTaniumTestOverride -Json ('{"Tanium":{"api":{"serverUrl":"https://' + ('a' * 250) + '.mil"}}}')
            $result.IsValid | Should Be $false
            $result.Text | Should Match 'at most 255 characters'
        }

        It 'rejects unknown Tanium.api and Tanium.api.liveQuestion keys' {
            $apiKey = Test-KNATTaniumTestOverride -Json '{"Tanium":{"api":{"token":"token-abc"}}}'
            $apiKey.IsValid | Should Be $false
            $apiKey.Text | Should Match "Unknown configuration property 'Tanium.api.token'"
            $liveKey = Test-KNATTaniumTestOverride -Json '{"Tanium":{"api":{"liveQuestion":{"maxAge":60}}}}'
            $liveKey.IsValid | Should Be $false
            $liveKey.Text | Should Match "Unknown configuration property 'Tanium.api.liveQuestion.maxAge'"
        }

        It 'rejects Tanium.api given as text with the object message' {
            $result = Test-KNATTaniumTestOverride -Json '{"Tanium":{"api":"enabled"}}'
            $result.IsValid | Should Be $false
            $result.Text | Should Match "'Tanium.api' must be an object"
        }

        It 'reports a non-object Tanium.api without a strict-mode error in the validator' {
            $state = & $script:Module {
                Set-StrictMode -Version Latest
                $defaults = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
                $defaults['Tanium']['api'] = 'enabled'
                $first = Test-KNATConfigurationData -Configuration $defaults
                $defaults['Tanium']['api'] = [ordered]@{ enabled = $true; liveQuestion = 5 }
                $second = Test-KNATConfigurationData -Configuration $defaults
                [pscustomobject]@{ First = $first; Second = $second }
            }
            $state.First.IsValid | Should Be $false
            @($state.First.Errors) -join ' ' | Should Match "Configuration section 'Tanium.api' must be an object."
            @($state.First.Errors | Where-Object { $_ -like 'Tanium.api.*' }).Count | Should Be 0
            $state.Second.IsValid | Should Be $false
            @($state.Second.Errors) -join ' ' | Should Match "Configuration section 'Tanium.api.liveQuestion' must be an object."
        }
    }

    Context 'Warnings' {
        It 'warns that a thumbprint is ignored while the mode is None' {
            $result = Test-KNATTaniumTestOverride -Json '{"Tanium":{"api":{"clientCertificateThumbprint":"0123456789abcdef0123456789ABCDEF01234567"}}}'
            $result.IsValid | Should Be $true
            (@($result.Warnings) -join ' ') | Should Match 'clientCertificateThumbprint is ignored because Tanium.api.clientCertificateMode is None'
        }

        It 'warns that no live question can be asked with an empty allow-list' {
            $result = Test-KNATTaniumTestOverride -Json '{"Tanium":{"api":{"enabled":true,"allowLiveQuestions":true}}}'
            $result.IsValid | Should Be $true
            (@($result.Warnings) -join ' ') | Should Match 'no live question can be asked'
        }
    }

    Context 'Tanium API gates when the user configuration is invalid' {
        BeforeEach {
            $script:caseRoot = Join-Path -Path $TestDrive -ChildPath ('gates-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $script:caseRoot -ItemType Directory -Force
            $script:caseUser = Join-Path -Path $script:caseRoot -ChildPath 'knat.user.json'
            $script:caseLast = Join-Path -Path $script:caseRoot -ChildPath 'knat.last-valid.json'
            $script:utf8 = New-Object Text.UTF8Encoding($false)
        }

        It 'keeps a gate that ships closed closed, never reopens a gate the last-valid copy closed, and leaves Tanium.enabled alone' {
            [IO.File]::WriteAllText($caseUser, '{"Tanium":{"enabled":false,"api":{"enabled":true,"serverUrl":"https://tanium.example.mil","allowTokenPersistence":true,"allowLiveQuestions":true,"liveQuestion":{"sensorAllowList":["Computer Name"]}}}}', $utf8)
            $open = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
            $open.Source | Should Be 'UserOverride'
            $open.EffectiveConfiguration.Tanium.api.enabled | Should Be $true

            [IO.File]::WriteAllText($caseUser, '{"Tanium":{"api":{"enabled":"true"}}}', $utf8)
            $result = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
            $result.Source | Should Be 'LastValid'
            $result.IsFallback | Should Be $true
            # enabled and allowTokenPersistence ship on since 0.24.0, so the last-valid values stay.
            $result.EffectiveConfiguration.Tanium.api.enabled | Should Be $true
            $result.EffectiveConfiguration.Tanium.api.allowTokenPersistence | Should Be $true
            $result.EffectiveConfiguration.Tanium.api.allowLiveQuestions | Should Be $false
            $result.EffectiveConfiguration.Tanium.enabled | Should Be $false
            $result.EffectiveConfiguration.Tanium.api.serverUrl | Should BeExactly 'https://tanium.example.mil'
            $warningText = @($result.Warnings) -join ' '
            $warningText | Should Match 'shipped values'
            $warningText | Should Match ([regex]::Escape('so Tanium.api.allowLiveQuestions kept the shipped values'))
            $warningText | Should Not Match 'DRA\.'

            # A site that closed the gates keeps them closed when its file stops loading.
            [IO.File]::WriteAllText($caseUser, '{"Tanium":{"api":{"enabled":false,"allowTokenPersistence":false}}}', $utf8)
            (Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast).Source | Should Be 'UserOverride'
            [IO.File]::WriteAllText($caseUser, '{"Tanium":{"api":{"enabled":"true"}}}', $utf8)
            $closed = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
            $closed.Source | Should Be 'LastValid'
            $closed.EffectiveConfiguration.Tanium.api.enabled | Should Be $false
            $closed.EffectiveConfiguration.Tanium.api.allowTokenPersistence | Should Be $false
        }
    }
}
