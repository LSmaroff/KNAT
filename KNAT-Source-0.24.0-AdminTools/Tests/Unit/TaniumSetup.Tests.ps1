Set-StrictMode -Version Latest

# 0.24.0 Tanium setup: the server address saved from the GUI, the recorded expiry of the API
# token, and the tutorial in the Tanium tab. Nothing here contacts a server.

function Get-KNATSetupTestError {
    param ([Parameter(Mandatory)][scriptblock]$Script)
    try { $null = & $Script; return $null } catch { return $_ }
}

function New-KNATSetupTestConfiguration {
    param ([hashtable]$Api = @{}, [string]$ServerUrl = 'https://tanium.example.test')
    & (Get-Module -Name KNAT) {
        param ($Api, $ServerUrl)
        $configuration = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
        $configuration['Tanium']['api']['serverUrl'] = $ServerUrl
        foreach ($key in $Api.Keys) { $configuration['Tanium']['api'][$key] = $Api[$key] }
        $configuration
    } $Api $ServerUrl
}

Describe 'KNAT 0.24.0 Tanium setup' {
    BeforeAll {
        $script:SetupRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $script:SetupModule = Import-Module (Join-Path $script:SetupRoot 'Source\KNAT\KNAT.psd1') -Force -PassThru
    }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    Context 'Expiry as the operator types it' {
        It 'reads a number of days and the usual date forms' {
            & $script:SetupModule {
                $now = [datetime]'2026-12-16 15:30'
                (ConvertTo-KNATTaniumExpiryDate -Text '7' -Now $now) | Should Be ([datetime]'2026-12-23')
                (ConvertTo-KNATTaniumExpiryDate -Text ' 7d ' -Now $now) | Should Be ([datetime]'2026-12-23')
                (ConvertTo-KNATTaniumExpiryDate -Text '30 Days' -Now $now) | Should Be ([datetime]'2027-01-15')
                (ConvertTo-KNATTaniumExpiryDate -Text '2026-12-23' -Now $now) | Should Be ([datetime]'2026-12-23')
                (ConvertTo-KNATTaniumExpiryDate -Text '12/23/2026' -Now $now) | Should Be ([datetime]'2026-12-23')
                (ConvertTo-KNATTaniumExpiryDate -Text '23 Dec 2026' -Now $now) | Should Be ([datetime]'2026-12-23')
                (ConvertTo-KNATTaniumExpiryDate -Text 'Dec 23, 2026' -Now $now) | Should Be ([datetime]'2026-12-23')
                # A past date is the caller's decision.
                (ConvertTo-KNATTaniumExpiryDate -Text '2026-12-01' -Now $now) | Should Be ([datetime]'2026-12-01')
            }
        }
        It 'refuses text that is not a date or a sensible number of days' {
            foreach ($text in @('', '   ', 'soon', '0', '4000', '2026-13-40', '2040-01-01', 'token-0123456789abcdef0123')) {
                $failure = Get-KNATSetupTestError { & $script:SetupModule { param($Text) ConvertTo-KNATTaniumExpiryDate -Text $Text -Now ([datetime]'2026-12-16') } $text }
                $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_EXPIRY_INVALID'
                # The message never repeats what was typed (it could be a pasted key).
                $failure.Exception.Message.Contains('token-0123') | Should Be $false
            }
        }
        It 'grades the days that are left' {
            & $script:SetupModule {
                $now = [datetime]'2026-12-16 09:00'
                $none = Get-KNATTaniumTokenExpiryState -ExpiresOn $null -Now $now
                $none.State | Should Be 'Unknown'
                $none.DaysRemaining | Should BeNullOrEmpty
                $valid = Get-KNATTaniumTokenExpiryState -ExpiresOn ([datetime]'2026-12-21') -Now $now -WarningDays 2
                $valid.State | Should Be 'Valid'
                $valid.DaysRemaining | Should Be 5
                $valid.Message | Should Match 'in 5 days \(2026-12-21\)'
                (Get-KNATTaniumTokenExpiryState -ExpiresOn ([datetime]'2026-12-19') -Now $now -WarningDays 2).State | Should Be 'Valid'
                (Get-KNATTaniumTokenExpiryState -ExpiresOn ([datetime]'2026-12-18') -Now $now -WarningDays 2).State | Should Be 'ExpiringSoon'
                $tomorrow = Get-KNATTaniumTokenExpiryState -ExpiresOn ([datetime]'2026-12-17 23:00') -Now $now -WarningDays 2
                $tomorrow.State | Should Be 'ExpiringSoon'
                $tomorrow.Message | Should Match 'expires tomorrow'
                # The key still works on its last day.
                $today = Get-KNATTaniumTokenExpiryState -ExpiresOn ([datetime]'2026-12-16') -Now $now -WarningDays 0
                $today.State | Should Be 'ExpiringSoon'
                $today.DaysRemaining | Should Be 0
                $today.Message | Should Match 'expires today'
                $expired = Get-KNATTaniumTokenExpiryState -ExpiresOn ([datetime]'2026-12-15') -Now $now
                $expired.State | Should Be 'Expired'
                $expired.DaysRemaining | Should Be -1
                $expired.Message | Should Match '1 day ago'
                (Get-KNATTaniumTokenExpiryState -ExpiresOn ([datetime]'2026-12-10') -Now $now).Message | Should Match '6 days ago'
                # With no warning days only the last day warns.
                (Get-KNATTaniumTokenExpiryState -ExpiresOn ([datetime]'2026-12-17') -Now $now -WarningDays 0).State | Should Be 'Valid'
            }
        }
    }

    Context 'Recorded expiry (a date beside the saved token)' {
        BeforeEach {
            $script:SetupSecrets = Join-Path -Path $TestDrive -ChildPath ('secrets-' + [guid]::NewGuid().ToString('N'))
            $script:SetupConfiguration = New-KNATSetupTestConfiguration
        }
        It 'records the date for the configured server and reports it' {
            $before = Get-KNATTaniumApiTokenExpiration -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets
            $before.State | Should Be 'Unknown'
            Test-Path -LiteralPath $script:SetupSecrets | Should Be $false

            $set = Set-KNATTaniumApiTokenExpiration -InDays 7 -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Confirm:$false
            $set.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.TokenExpiration'
            $set.State | Should Be 'Valid'
            $set.DaysRemaining | Should Be 7
            $set.ExpiresOn | Should Be ([datetime]::Now.Date.AddDays(7))
            $path = Join-Path $script:SetupSecrets 'tanium-api-token.expiry.json'
            $set.Path | Should BeExactly $path
            $record = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))
            (@($record.PSObject.Properties.Name) -join ',') | Should BeExactly 'SchemaVersion,ServerUrl,ExpiresOn,RecordedAt'
            $record.ServerUrl | Should BeExactly 'https://tanium.example.test'
            $record.ExpiresOn | Should BeExactly ([datetime]::Now.Date.AddDays(7).ToString('yyyy-MM-dd'))

            $soon = Get-KNATTaniumApiTokenExpiration -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Now ([datetime]::Now.AddDays(5))
            $soon.State | Should Be 'ExpiringSoon'
            $soon.WarningDays | Should Be 2
            (Get-KNATTaniumApiTokenExpiration -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Now ([datetime]::Now.AddDays(8))).State | Should Be 'Expired'
            # Tanium.api.tokenExpiryWarningDays moves the warning.
            $early = New-KNATSetupTestConfiguration -Api @{ tokenExpiryWarningDays = 10 }
            (Get-KNATTaniumApiTokenExpiration -Configuration $early -SecretRoot $script:SetupSecrets).State | Should Be 'ExpiringSoon'

            $provider = Get-KNATTaniumProvider -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets
            $provider.TokenExpiryState | Should Be 'Valid'
            $provider.TokenDaysRemaining | Should Be 7
            $provider.TokenExpiryMessage | Should Match 'in 7 days'
        }
        It 'accepts a date, ignores a date recorded for another server, and clears the record' {
            $date = [datetime]::Now.Date.AddDays(20).AddHours(13)
            $set = Set-KNATTaniumApiTokenExpiration -ExpiresOn $date -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Confirm:$false
            $set.ExpiresOn | Should Be $date.Date
            $other = New-KNATSetupTestConfiguration -ServerUrl 'https://other.example.test'
            (Get-KNATTaniumApiTokenExpiration -Configuration $other -SecretRoot $script:SetupSecrets).State | Should Be 'Unknown'
            $cleared = Set-KNATTaniumApiTokenExpiration -Clear -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Confirm:$false
            $cleared.State | Should Be 'Unknown'
            Test-Path -LiteralPath (Join-Path $script:SetupSecrets 'tanium-api-token.expiry.json') | Should Be $false
        }
        It 'treats a damaged record as no record' {
            $null = New-Item -ItemType Directory -Path $script:SetupSecrets
            [IO.File]::WriteAllText((Join-Path $script:SetupSecrets 'tanium-api-token.expiry.json'), '{"SchemaVersion":"1.0","ServerUrl":"https://tanium.example.test","ExpiresOn":"next week"}')
            (Get-KNATTaniumApiTokenExpiration -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets).State | Should Be 'Unknown'
            [IO.File]::WriteAllText((Join-Path $script:SetupSecrets 'tanium-api-token.expiry.json'), 'not json')
            (Get-KNATTaniumApiTokenExpiration -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets).State | Should Be 'Unknown'
        }
        It 'writes nothing with -WhatIf, with a closed gate, or without a server' {
            $null = Set-KNATTaniumApiTokenExpiration -InDays 7 -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -WhatIf
            $closed = New-KNATSetupTestConfiguration -Api @{ enabled = $false }
            (Get-KNATSetupTestError { Set-KNATTaniumApiTokenExpiration -InDays 7 -Configuration $closed -SecretRoot $script:SetupSecrets -Confirm:$false }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_DISABLED'
            $noServer = New-KNATSetupTestConfiguration -ServerUrl ''
            (Get-KNATSetupTestError { Set-KNATTaniumApiTokenExpiration -InDays 7 -Configuration $noServer -SecretRoot $script:SetupSecrets -Confirm:$false }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_NOT_CONFIGURED'
            (Get-KNATSetupTestError { Set-KNATTaniumApiTokenExpiration -ExpiresOn ([datetime]::Now.AddYears(20)) -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Confirm:$false }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_EXPIRY_INVALID'
            Test-Path -LiteralPath (Join-Path $script:SetupSecrets 'tanium-api-token.expiry.json') | Should Be $false
        }
        It 'forgets the expiry with the token' {
            $token = ConvertTo-SecureString -String 'token-0123456789abcdef0123456789' -AsPlainText -Force
            $null = Save-KNATTaniumApiToken -ApiToken $token -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Confirm:$false
            $null = Set-KNATTaniumApiTokenExpiration -InDays 7 -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Confirm:$false
            [IO.File]::ReadAllText((Join-Path $script:SetupSecrets 'tanium-api-token.expiry.json')).Contains('token-') | Should Be $false
            @(Get-ChildItem -LiteralPath $script:SetupSecrets -Force).Count | Should Be 2
            $removed = Remove-KNATTaniumApiToken -SecretRoot $script:SetupSecrets -Confirm:$false
            $removed.Removed | Should Be $true
            @(Get-ChildItem -LiteralPath $script:SetupSecrets -Force).Count | Should Be 0
            # An expiry record without a token is removed as well.
            $null = Set-KNATTaniumApiTokenExpiration -InDays 7 -Configuration $script:SetupConfiguration -SecretRoot $script:SetupSecrets -Confirm:$false
            $null = Remove-KNATTaniumApiToken -SecretRoot $script:SetupSecrets -Confirm:$false
            @(Get-ChildItem -LiteralPath $script:SetupSecrets -Force).Count | Should Be 0
        }
    }

    Context 'Server address in the user settings' {
        BeforeEach {
            $script:SetupUserPath = Join-Path -Path $TestDrive -ChildPath ('cfg-' + [guid]::NewGuid().ToString('N') + '\knat.user.json')
        }
        It 'saves a host name as https and makes the provider ready' {
            $change = Set-KNATTaniumServerUrl -ServerUrl ' tanium.example.test/ ' -UserConfigurationPath $script:SetupUserPath -Confirm:$false
            $change.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.ServerUrlChange'
            $change.ServerUrl | Should BeExactly 'https://tanium.example.test'
            $change.Saved | Should Be $true
            $configuration = Get-KNATConfiguration -UserConfigurationPath $script:SetupUserPath -LastValidConfigurationPath ($script:SetupUserPath + '.last') -DoNotUpdateLastValid
            $configuration.Source | Should Be 'UserOverride'
            $provider = Get-KNATTaniumProvider -Configuration $configuration -SecretRoot (Join-Path $TestDrive 'none')
            $provider.State | Should Be 'Ready'
            $provider.ServerUrl | Should BeExactly 'https://tanium.example.test'
            $provider.NetworkActivityPerformed | Should Be $false
            (Set-KNATTaniumServerUrl -ServerUrl 'HTTPS://Tanium.Example.test:8443' -UserConfigurationPath $script:SetupUserPath -Confirm:$false).ServerUrl | Should BeExactly 'https://Tanium.Example.test:8443'
        }
        It 'keeps every other setting in the file' {
            $null = New-Item -ItemType Directory -Path (Split-Path $script:SetupUserPath -Parent)
            [IO.File]::WriteAllText($script:SetupUserPath, '{"WindowsUpdate":{"installThrottle":3},"Tanium":{"displayServerNames":true,"api":{"pageSize":50,"serverUrl":"https://old.example.test"}}}')
            $null = Set-KNATTaniumServerUrl -ServerUrl 'new.example.test' -UserConfigurationPath $script:SetupUserPath -Confirm:$false
            $saved = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($script:SetupUserPath))
            $saved.WindowsUpdate.installThrottle | Should Be 3
            $saved.Tanium.displayServerNames | Should Be $true
            $saved.Tanium.api.pageSize | Should Be 50
            $saved.Tanium.api.serverUrl | Should BeExactly 'https://new.example.test'
            # An empty value removes the address.
            (Set-KNATTaniumServerUrl -ServerUrl '' -UserConfigurationPath $script:SetupUserPath -Confirm:$false).ServerUrl | Should BeExactly ''
            (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($script:SetupUserPath))).Tanium.api.serverUrl | Should BeExactly ''
        }
        It 'refuses an address that is not an https host and writes nothing' {
            foreach ($bad in @('http://tanium.example.test', 'ftp://tanium.example.test', 'tanium example', 'https://user@tanium.example.test', 'tanium.example.test/console', 'https://')) {
                $failure = Get-KNATSetupTestError { Set-KNATTaniumServerUrl -ServerUrl $bad -UserConfigurationPath $script:SetupUserPath -Confirm:$false }
                $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SERVER_URL_INVALID'
            }
            $null = Set-KNATTaniumServerUrl -ServerUrl 'tanium.example.test' -UserConfigurationPath $script:SetupUserPath -WhatIf
            Test-Path -LiteralPath $script:SetupUserPath | Should Be $false
        }
        It 'never overwrites a settings file it cannot read or would make invalid' {
            $null = New-Item -ItemType Directory -Path (Split-Path $script:SetupUserPath -Parent)
            [IO.File]::WriteAllText($script:SetupUserPath, '{ this is not json')
            (Get-KNATSetupTestError { Set-KNATTaniumServerUrl -ServerUrl 'tanium.example.test' -UserConfigurationPath $script:SetupUserPath -Confirm:$false }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SETTINGS_UNREADABLE'
            [IO.File]::ReadAllText($script:SetupUserPath) | Should BeExactly '{ this is not json'
            [IO.File]::WriteAllText($script:SetupUserPath, '{"Tanium":{"api":{"pageSize":"many"}}}')
            (Get-KNATSetupTestError { Set-KNATTaniumServerUrl -ServerUrl 'tanium.example.test' -UserConfigurationPath $script:SetupUserPath -Confirm:$false }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SETTINGS_INVALID'
            [IO.File]::ReadAllText($script:SetupUserPath) | Should BeExactly '{"Tanium":{"api":{"pageSize":"many"}}}'
        }
    }

    Context 'CAC/PIV certificate setting in the user settings' {
        BeforeEach {
            $script:SetupUserPath = Join-Path -Path $TestDrive -ChildPath ('cac-' + [guid]::NewGuid().ToString('N') + '\knat.user.json')
        }
        It 'saves SmartCard and None, and the Tanium settings follow' {
            $change = Set-KNATTaniumClientCertificateMode -Mode smartcard -UserConfigurationPath $script:SetupUserPath -Confirm:$false
            $change.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.ClientCertificateModeChange'
            $change.ClientCertificateMode | Should BeExactly 'SmartCard'
            $change.Saved | Should Be $true
            $configuration = Get-KNATConfiguration -UserConfigurationPath $script:SetupUserPath -LastValidConfigurationPath ($script:SetupUserPath + '.last') -DoNotUpdateLastValid
            $configuration.Source | Should Be 'UserOverride'
            (Get-KNATTaniumProvider -Configuration $configuration -SecretRoot (Join-Path $TestDrive 'none')).ClientCertificateMode | Should BeExactly 'SmartCard'
            (Set-KNATTaniumClientCertificateMode -Mode None -UserConfigurationPath $script:SetupUserPath -Confirm:$false).ClientCertificateMode | Should BeExactly 'None'
            (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($script:SetupUserPath))).Tanium.api.clientCertificateMode | Should BeExactly 'None'
        }
        It 'keeps every other setting in the file' {
            $null = New-Item -ItemType Directory -Path (Split-Path $script:SetupUserPath -Parent)
            [IO.File]::WriteAllText($script:SetupUserPath, '{"WindowsUpdate":{"installThrottle":3},"Tanium":{"api":{"pageSize":50,"serverUrl":"https://old.example.test"}}}')
            $null = Set-KNATTaniumClientCertificateMode -Mode SmartCard -UserConfigurationPath $script:SetupUserPath -Confirm:$false
            $saved = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($script:SetupUserPath))
            $saved.WindowsUpdate.installThrottle | Should Be 3
            $saved.Tanium.api.pageSize | Should Be 50
            $saved.Tanium.api.serverUrl | Should BeExactly 'https://old.example.test'
            $saved.Tanium.api.clientCertificateMode | Should BeExactly 'SmartCard'
        }
        It 'refuses another value, and writes nothing with -WhatIf' {
            (Get-KNATSetupTestError { Set-KNATTaniumClientCertificateMode -Mode 'Always' -UserConfigurationPath $script:SetupUserPath -Confirm:$false }).FullyQualifiedErrorId | Should Match '^ParameterArgumentValidationError'
            $null = Set-KNATTaniumClientCertificateMode -Mode SmartCard -UserConfigurationPath $script:SetupUserPath -WhatIf
            Test-Path -LiteralPath $script:SetupUserPath | Should Be $false
        }
        It 'never overwrites a settings file it cannot read or would make invalid' {
            $null = New-Item -ItemType Directory -Path (Split-Path $script:SetupUserPath -Parent)
            [IO.File]::WriteAllText($script:SetupUserPath, '{ this is not json')
            (Get-KNATSetupTestError { Set-KNATTaniumClientCertificateMode -Mode SmartCard -UserConfigurationPath $script:SetupUserPath -Confirm:$false }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SETTINGS_UNREADABLE'
            [IO.File]::ReadAllText($script:SetupUserPath) | Should BeExactly '{ this is not json'
            [IO.File]::WriteAllText($script:SetupUserPath, '{"Tanium":{"api":{"pageSize":"many"}}}')
            (Get-KNATSetupTestError { Set-KNATTaniumClientCertificateMode -Mode SmartCard -UserConfigurationPath $script:SetupUserPath -Confirm:$false }).FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SETTINGS_INVALID'
            [IO.File]::ReadAllText($script:SetupUserPath) | Should BeExactly '{"Tanium":{"api":{"pageSize":"many"}}}'
        }
        It 'has a switch on the Tanium tab that saves the setting and is read live' {
            $core = [IO.File]::ReadAllText((Join-Path $script:SetupRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
            $core.Contains('$controls.TaniumSmartCardCheckBox.Add_Click({') | Should Be $true
            $core.Contains('Set-KNATTaniumClientCertificateMode @saveParameters') | Should Be $true
            $core.Contains("`$effectiveConfiguration['Tanium']['api']['clientCertificateMode'] = [string]`$change.ClientCertificateMode") | Should Be $true
            # The mode is read from the settings each time, never from a value fixed at startup.
            $core.Contains('$taniumSmartCardMode') | Should Be $false
            $core.Contains('if (-not (& $testTaniumSmartCard)) { return $null }') | Should Be $true
            # The step-by-step check names the switch.
            $check = [IO.File]::ReadAllText((Join-Path $script:SetupRoot 'Source\KNAT\Private\Tanium\Test-KNATTaniumNetworkPath.ps1'))
            $check.Contains('turn on "This server needs my CAC/PIV certificate"') | Should Be $true
            $markup = [IO.File]::ReadAllText((Join-Path $script:SetupRoot 'Source\KNAT\UI\MainWindow.xaml'))
            $markup.Contains('x:Name="TaniumSmartCardCheckBox" Content="This server needs my CAC/PIV certificate"') | Should Be $true
        }
    }

    Context 'Tutorial and setup controls' {
        BeforeAll {
            [xml]$script:SetupXaml = [IO.File]::ReadAllText((Join-Path $script:SetupRoot 'Source\KNAT\UI\MainWindow.xaml'))
            $script:SetupNs = New-Object Xml.XmlNamespaceManager $script:SetupXaml.NameTable
            $script:SetupNs.AddNamespace('p', 'http://schemas.microsoft.com/winfx/2006/xaml/presentation')
            $script:SetupNs.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
            $script:SetupCore = [IO.File]::ReadAllText((Join-Path $script:SetupRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        }
        It 'has the address, key and expiry fields in that order, and remembers the key by default' {
            $names = @($script:SetupXaml.SelectNodes("//*[@x:Name='TaniumServerTextBox' or @x:Name='TaniumApiTokenBox' or @x:Name='TaniumKeyExpiryTextBox' or @x:Name='TaniumTestConnectionButton']", $script:SetupNs) |
                    ForEach-Object { $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') })
            ($names -join ',') | Should BeExactly 'TaniumServerTextBox,TaniumApiTokenBox,TaniumKeyExpiryTextBox,TaniumTestConnectionButton'
            $script:SetupXaml.SelectSingleNode("//*[@x:Name='TaniumApiTokenBox']", $script:SetupNs).LocalName | Should BeExactly 'PasswordBox'
            $script:SetupXaml.SelectSingleNode("//p:CheckBox[@x:Name='TaniumRememberTokenCheckBox']", $script:SetupNs).GetAttribute('IsChecked') | Should BeExactly 'True'
            foreach ($name in @('TaniumServerTextBox', 'TaniumKeyExpiryTextBox', 'TaniumHelpAddressTextBox', 'TaniumTokenHelpButton')) {
                $script:SetupXaml.SelectSingleNode("//*[@x:Name='$name']", $script:SetupNs).GetAttribute('AutomationProperties.Name') | Should Not BeNullOrEmpty
            }
        }
        It 'walks through getting a key in six steps, with this PC''s address to copy' {
            $panel = $script:SetupXaml.SelectSingleNode("//p:Border[@x:Name='TaniumTokenHelpPanel']", $script:SetupNs)
            $panel.GetAttribute('Visibility') | Should BeExactly 'Collapsed'
            $text = (@($panel.SelectNodes('.//p:TextBlock', $script:SetupNs) | ForEach-Object { $_.GetAttribute('Text') }) -join ' ')
            foreach ($phrase in @('Administration > Permissions > API Tokens', 'New API Token', 'Trusted IP addresses', 'Expiration', 'Copy icon', 'token-', 'Key expires', 'Test Connection')) {
                $text.Contains($phrase) | Should Be $true
            }
            $numbers = @($panel.SelectNodes('.//p:TextBlock', $script:SetupNs) | ForEach-Object { $_.GetAttribute('Text') } | Where-Object { $_ -match '^[1-9]$' })
            ($numbers -join '') | Should BeExactly '123456'
            $panel.SelectSingleNode(".//p:TextBox[@x:Name='TaniumHelpAddressTextBox']", $script:SetupNs).GetAttribute('IsReadOnly') | Should BeExactly 'True'
            $panel.SelectSingleNode(".//p:Button[@x:Name='TaniumCopyAddressButton']", $script:SetupNs) | Should Not BeNullOrEmpty
        }
        It 'saves the address, asks for the expiry of a new key, and records it only after a working test' {
            $script:SetupCore | Should Match 'Set-KNATTaniumServerUrl @saveParameters'
            $script:SetupCore.Contains('$effectiveConfiguration[''Tanium''][''api''][''serverUrl''] = [string]$change.ServerUrl') | Should Be $true
            $script:SetupCore | Should Match 'ConvertTo-KNATTaniumExpiryDate -Text \$expiryText'
            $script:SetupCore | Should Match 'Say when this key expires'
            # The expiry is written inside the branch for a successful connection test.
            $success = $script:SetupCore.IndexOf('if ($null -ne $connectionTest -and [bool]$connectionTest.Succeeded) {')
            $record = $script:SetupCore.IndexOf('Set-KNATTaniumApiTokenExpiration -ExpiresOn $Context.ExpiresOn')
            $failed = $script:SetupCore.IndexOf('elseif ($null -ne $connectionTest) {', $success)
            ($success -gt 0 -and $record -gt $success -and $record -lt $failed) | Should Be $true
            # No Tanium read can start before an address is saved.
            $script:SetupCore | Should Match '\$taniumReadButton\.IsEnabled = \(\$idle -and \$taniumServerReady\)'
        }
        It 'lists the IPv4 addresses of this PC without the loopback address' {
            $addresses = @(& $script:SetupModule { Get-KNATLocalIPv4Address })
            foreach ($address in $addresses) {
                $address | Should Match '^\d{1,3}(\.\d{1,3}){3}$'
                $address.StartsWith('127.') | Should Be $false
                $address.StartsWith('169.254.') | Should Be $false
            }
        }
        It 'exports the four setup commands with help' {
            foreach ($name in @('Set-KNATTaniumServerUrl', 'Set-KNATTaniumClientCertificateMode', 'Set-KNATTaniumApiTokenExpiration', 'Get-KNATTaniumApiTokenExpiration')) {
                $command = Get-Command -Module KNAT -Name $name
                $command | Should Not BeNullOrEmpty
                (Get-Help $name).Synopsis | Should Not Match '^\s*$'
            }
        }
    }
}
