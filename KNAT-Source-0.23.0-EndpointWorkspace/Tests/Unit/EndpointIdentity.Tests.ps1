#Requires -Version 5.1
# Administrative accounts (0.23.0): the suffix list, the identity context, the administrative
# gate, and the configuration validation of Identity.administrativeAccountSuffixes. The process
# identity is always replaced (Get-KNATProcessIdentity), so no test depends on the account or
# the elevation of the person who runs it.

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function New-KNATEndpointIdentityTestConfiguration {
    param ([hashtable]$Identity = @{}, [string[]]$Remove = @())
    & (Get-Module -Name KNAT) {
        param ($Identity, $Remove)
        $configuration = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
        foreach ($key in $Identity.Keys) { $configuration['Identity'][$key] = $Identity[$key] }
        foreach ($key in $Remove) { $configuration['Identity'].Remove($key) }
        $configuration
    } $Identity $Remove
}

function Set-KNATEndpointIdentityTestProcess {
    param ([string]$Name, [bool]$IsElevated)
    & (Get-Module -Name KNAT) {
        param ($Name, $IsElevated)
        $script:KNATEndpointIdentityTest = [pscustomobject]@{ Name = $Name; IsElevated = $IsElevated; IsWindows = $true }
    } $Name $IsElevated
}

function Get-KNATEndpointIdentityTestError {
    param ([Parameter(Mandatory)][scriptblock]$ScriptBlock)
    try { $null = & $ScriptBlock } catch { return $_ }
    return $null
}

Describe 'KNAT administrative accounts' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # The operator's Documents\KNAT folder must never be read or written by a unit test.
    Mock -ModuleName KNAT Get-KNATDataRoot { throw 'The endpoint identity tests must not use the operator data root.' }
    Mock -ModuleName KNAT Get-KNATProcessIdentity { $script:KNATEndpointIdentityTest }
    Mock -ModuleName KNAT Get-KNATInteractiveIdentity {
        [pscustomobject]@{ IdentityName = [string]$script:KNATEndpointIdentityTest.Name; SessionId = 1; Source = 'Test'; Errors = @() }
    }

    Context 'Suffix matching' {
        It 'ships .adw and .adf as the administrative account suffixes' {
            $configuration = New-KNATEndpointIdentityTestConfiguration
            (@($configuration['Identity']['administrativeAccountSuffixes']) -join ',') | Should Be '.adw,.adf'
            [string]$configuration['Identity']['administrativeAccountSuffix'] | Should Be '.adw'
        }

        It 'matches a workstation administrator account (.adw), ignoring case and the domain prefix' {
            $configuration = New-KNATEndpointIdentityTestConfiguration
            foreach ($account in @('1234567890.adw', 'CORP\1234567890.adw', 'CORP\1234567890.ADW', '1234567890.adw@corp.example.mil')) {
                $match = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } $account $configuration
                $match.IsAdministrativeAccount | Should Be $true
                $match.MatchedSuffix | Should Be '.adw'
            }
        }

        It 'matches a server administrator account (.adf)' {
            $configuration = New-KNATEndpointIdentityTestConfiguration
            $match = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } 'CORP\1234567890.adf' $configuration
            $match.IsAdministrativeAccount | Should Be $true
            $match.MatchedSuffix | Should Be '.adf'
            ($match.Suffixes -join ',') | Should Be '.adw,.adf'
        }

        It 'does not match an account without an administrative suffix' {
            $configuration = New-KNATEndpointIdentityTestConfiguration
            foreach ($account in @('1234567890', 'CORP\jane.doe', 'CORP\1234567890adw', 'CORP\1234567890.adwx', '.adw', 'CORP\.adf', '', $null)) {
                $match = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } $account $configuration
                $match.IsAdministrativeAccount | Should Be $false
                ($null -eq $match.MatchedSuffix) | Should Be $true
            }
        }

        It 'keeps the older single administrativeAccountSuffix key working' {
            $configuration = New-KNATEndpointIdentityTestConfiguration -Identity @{
                administrativeAccountSuffix   = '.adm'
                administrativeAccountSuffixes = @('.adf')
            }
            $oldKey = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } 'CORP\1234567890.adm' $configuration
            $oldKey.IsAdministrativeAccount | Should Be $true
            $oldKey.MatchedSuffix | Should Be '.adm'
            ($oldKey.Suffixes -join ',') | Should Be '.adf,.adm'
            $shipped = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } 'CORP\1234567890.adw' $configuration
            $shipped.IsAdministrativeAccount | Should Be $false
        }

        It 'works with a configuration that has only the older single key' {
            $dictionary = New-KNATEndpointIdentityTestConfiguration -Remove @('administrativeAccountSuffixes')
            $handBuilt = [pscustomobject]@{ Identity = [pscustomobject]@{ administrativeAccountSuffix = '.adw' } }
            foreach ($configuration in @($dictionary, $handBuilt)) {
                $match = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } 'CORP\1234567890.adw' $configuration
                $match.IsAdministrativeAccount | Should Be $true
                ($match.Suffixes -join ',') | Should Be '.adw'
                $other = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } 'CORP\1234567890.adf' $configuration
                $other.IsAdministrativeAccount | Should Be $false
            }
        }

        It 'accepts the wrapped configuration that Get-KNATConfiguration returns' {
            $configuration = Get-KNATConfiguration `
                -UserConfigurationPath (Join-Path -Path $TestDrive -ChildPath 'wrapped\knat.user.json') `
                -LastValidConfigurationPath (Join-Path -Path $TestDrive -ChildPath 'wrapped\knat.last-valid.json')
            $match = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } 'CORP\1234567890.adf' $configuration
            $match.IsAdministrativeAccount | Should Be $true
        }
    }

    Context 'Identity context' {
        It 'reports an elevated .adw account as administrative and keeps every earlier property' {
            Set-KNATEndpointIdentityTestProcess -Name 'CORP\1234567890.adw' -IsElevated $true
            $context = Get-KNATIdentityContext -Configuration (New-KNATEndpointIdentityTestConfiguration)
            $context.PSObject.TypeNames[0] | Should Be 'KNAT.IdentityContext'
            foreach ($name in @(
                    'SchemaVersion', 'ProcessIdentity', 'InteractiveIdentity', 'InteractiveIdentitySource', 'ProcessSessionId',
                    'InteractiveSessionId', 'IsWindows', 'IsElevated', 'MappingMode', 'AdministrativeAccountSuffix',
                    'AdministrativeSuffixMatch', 'AssociationState', 'SmartCardEvidenceState', 'PrivilegedOperationsAllowed',
                    'Reason', 'DetectionWarnings', 'CollectedAt')) {
                ($null -ne $context.PSObject.Properties[$name]) | Should Be $true
            }
            $context.ProcessIdentity | Should Be 'CORP\1234567890.adw'
            $context.IsElevated | Should Be $true
            $context.AdministrativeAccountSuffix | Should Be '.adw'
            $context.AdministrativeSuffixMatch | Should Be $true
            $context.AssociationState | Should Be 'DirectAdministrativeSession'
            $context.PrivilegedOperationsAllowed | Should Be $true
            $context.IsAdministrativeAccount | Should Be $true
            $context.MatchedAdministrativeSuffix | Should Be '.adw'
            $context.AdministrativeFeaturesAvailable | Should Be $true
            $context.ElevationRecommended | Should Be $false
            (@($context.AdministrativeAccountSuffixes) -join ',') | Should Be '.adw,.adf'
        }

        It 'reports an .adf account that is not elevated as administrative with elevation recommended' {
            Set-KNATEndpointIdentityTestProcess -Name 'CORP\1234567890.adf' -IsElevated $false
            $context = Get-KNATIdentityContext -Configuration (New-KNATEndpointIdentityTestConfiguration)
            $context.IsAdministrativeAccount | Should Be $true
            $context.MatchedAdministrativeSuffix | Should Be '.adf'
            $context.AdministrativeFeaturesAvailable | Should Be $false
            $context.ElevationRecommended | Should Be $true
            # The earlier properties still use only the single suffix key (.adw).
            $context.AdministrativeSuffixMatch | Should Be $false
            $context.PrivilegedOperationsAllowed | Should Be $false
            $context.AssociationState | Should Be 'StandardUserOnly'
        }

        It 'reports an elevated .adf account as administrative while the earlier suffix match stays false' {
            Set-KNATEndpointIdentityTestProcess -Name 'CORP\1234567890.adf' -IsElevated $true
            $context = Get-KNATIdentityContext -Configuration (New-KNATEndpointIdentityTestConfiguration)
            $context.AdministrativeFeaturesAvailable | Should Be $true
            $context.ElevationRecommended | Should Be $false
            $context.AdministrativeSuffixMatch | Should Be $false
            $context.PrivilegedOperationsAllowed | Should Be $false
        }

        It 'reports a standard account as not administrative, elevated or not' {
            foreach ($elevated in @($true, $false)) {
                Set-KNATEndpointIdentityTestProcess -Name 'CORP\1234567890' -IsElevated $elevated
                $context = Get-KNATIdentityContext -Configuration (New-KNATEndpointIdentityTestConfiguration)
                $context.IsAdministrativeAccount | Should Be $false
                ($null -eq $context.MatchedAdministrativeSuffix) | Should Be $true
                $context.AdministrativeFeaturesAvailable | Should Be $false
                $context.ElevationRecommended | Should Be $false
            }
        }

        It 'honours the older single key in the new properties' {
            Set-KNATEndpointIdentityTestProcess -Name 'CORP\1234567890.adm' -IsElevated $true
            $configuration = New-KNATEndpointIdentityTestConfiguration -Identity @{ administrativeAccountSuffix = '.adm' }
            $context = Get-KNATIdentityContext -Configuration $configuration
            $context.IsAdministrativeAccount | Should Be $true
            $context.MatchedAdministrativeSuffix | Should Be '.adm'
            $context.AdministrativeSuffixMatch | Should Be $true
        }

        It 'never used the operator data root' {
            Assert-MockCalled Get-KNATDataRoot -ModuleName KNAT -Times 0 -Exactly -Scope Context
        }
    }

    Context 'Administrative gate' {
        It 'refuses an account that is not administrative and names the suffixes' {
            Set-KNATEndpointIdentityTestProcess -Name 'CORP\1234567890' -IsElevated $true
            $configuration = New-KNATEndpointIdentityTestConfiguration
            $failure = Get-KNATEndpointIdentityTestError { & (Get-Module KNAT) { param ($c) Assert-KNATAdministrativeSession -Configuration $c } $configuration }
            ($null -ne $failure) | Should Be $true
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
            $failure.Exception.Message | Should Match '\.adw or \.adf'
            $failure.Exception.Message | Should Match 'CORP\\1234567890'
            $failure.Exception.Message | Should Match 'administrative account'
        }

        It 'refuses an administrative account that is not elevated and names the suffixes' {
            Set-KNATEndpointIdentityTestProcess -Name 'CORP\1234567890.adw' -IsElevated $false
            $configuration = New-KNATEndpointIdentityTestConfiguration
            $failure = Get-KNATEndpointIdentityTestError { & (Get-Module KNAT) { param ($c) Assert-KNATAdministrativeSession -Configuration $c } $configuration }
            ($null -ne $failure) | Should Be $true
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ELEVATION_REQUIRED'
            $failure.Exception.Message | Should Match '\.adw or \.adf'
            $failure.Exception.Message | Should Match 'not elevated'
            $failure.Exception.Message | Should Match 'Run as administrator'
        }

        It 'passes an elevated administrative account and returns the identity context' {
            foreach ($account in @('CORP\1234567890.adw', 'CORP\1234567890.adf')) {
                Set-KNATEndpointIdentityTestProcess -Name $account -IsElevated $true
                $configuration = New-KNATEndpointIdentityTestConfiguration
                $context = & (Get-Module KNAT) { param ($c) Assert-KNATAdministrativeSession -Configuration $c } $configuration
                $context.PSObject.TypeNames[0] | Should Be 'KNAT.IdentityContext'
                $context.ProcessIdentity | Should Be $account
            }
        }

        It 'uses a supplied identity context without reading the identity again' {
            $configuration = New-KNATEndpointIdentityTestConfiguration
            $supplied = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890.adf'; IsElevated = $true; IsAdministrativeAccount = $true }
            $returned = & (Get-Module KNAT) { param ($c, $i) Assert-KNATAdministrativeSession -Configuration $c -IdentityContext $i } $configuration $supplied
            $returned.ProcessIdentity | Should Be 'CORP\1234567890.adf'
            Assert-MockCalled Get-KNATProcessIdentity -ModuleName KNAT -Times 0 -Exactly -Scope It
        }

        It 'opens only for the Boolean value true' {
            $configuration = New-KNATEndpointIdentityTestConfiguration
            $textAdministrative = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890.adw'; IsElevated = $true; IsAdministrativeAccount = 'false' }
            $failure = Get-KNATEndpointIdentityTestError { & (Get-Module KNAT) { param ($c, $i) Assert-KNATAdministrativeSession -Configuration $c -IdentityContext $i } $configuration $textAdministrative }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
            $textElevated = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890.adw'; IsElevated = 'false'; IsAdministrativeAccount = $true }
            $failure = Get-KNATEndpointIdentityTestError { & (Get-Module KNAT) { param ($c, $i) Assert-KNATAdministrativeSession -Configuration $c -IdentityContext $i } $configuration $textElevated }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ELEVATION_REQUIRED'
        }

        It 'derives the account state from the process identity of an older identity context' {
            $configuration = New-KNATEndpointIdentityTestConfiguration
            $older = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890.adf'; IsElevated = $true }
            $returned = & (Get-Module KNAT) { param ($c, $i) Assert-KNATAdministrativeSession -Configuration $c -IdentityContext $i } $configuration $older
            $returned.ProcessIdentity | Should Be 'CORP\1234567890.adf'
            $olderStandard = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890'; IsElevated = $true }
            $failure = Get-KNATEndpointIdentityTestError { & (Get-Module KNAT) { param ($c, $i) Assert-KNATAdministrativeSession -Configuration $c -IdentityContext $i } $configuration $olderStandard }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
        }

        It 'is private' {
            foreach ($name in @('Assert-KNATAdministrativeSession', 'Get-KNATAdministrativeAccountMatch', 'Get-KNATProcessIdentity')) {
                ($null -eq (Get-Command -Module KNAT -Name $name -ErrorAction SilentlyContinue)) | Should Be $true
            }
        }
    }

    Context 'Configuration validation of Identity.administrativeAccountSuffixes' {
        BeforeEach {
            $script:caseRoot = Join-Path -Path $TestDrive -ChildPath ('suffix-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $script:caseRoot -ItemType Directory -Force
            $script:caseUser = Join-Path -Path $script:caseRoot -ChildPath 'knat.user.json'
            $script:caseLast = Join-Path -Path $script:caseRoot -ChildPath 'knat.last-valid.json'
            $script:utf8 = New-Object Text.UTF8Encoding($false)
        }

        It 'accepts the shipped list and a valid override' {
            $defaults = New-KNATEndpointIdentityTestConfiguration
            (& (Get-Module KNAT) { param ($c) Test-KNATConfigurationData -Configuration $c } $defaults).IsValid | Should Be $true

            foreach ($content in @(
                    '{"Identity":{"administrativeAccountSuffixes":[".adw",".adf",".ada"]}}',
                    '{"Identity":{"administrativeAccountSuffixes":[".x"]}}',
                    '{"Identity":{"administrativeAccountSuffixes":[".a1",".a2",".a3",".a4",".a5",".a6",".a7",".a8"]}}',
                    ('{"Identity":{"administrativeAccountSuffixes":[".' + ('a' * 31) + '"]}}'))) {
                [IO.File]::WriteAllText($caseUser, $content, $utf8)
                $result = Test-KNATConfiguration -Path $caseUser
                (@($result.Errors) -join ' ') | Should BeExactly ''
                $result.IsValid | Should Be $true
            }
        }

        It 'loads an override through Get-KNATConfiguration' {
            [IO.File]::WriteAllText($caseUser, '{"Identity":{"administrativeAccountSuffixes":[".adw",".adf",".ada"]}}', $utf8)
            $configuration = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
            $configuration.Source | Should Be 'UserOverride'
            (@($configuration.EffectiveConfiguration.Identity.administrativeAccountSuffixes) -join ',') | Should Be '.adw,.adf,.ada'
            $match = & (Get-Module KNAT) { param ($a, $c) Get-KNATAdministrativeAccountMatch -AccountName $a -Configuration $c } 'CORP\1234567890.ada' $configuration
            $match.IsAdministrativeAccount | Should Be $true
        }

        It 'reports an invalid list as a field error' {
            $cases = @(
                @('{"Identity":{"administrativeAccountSuffixes":[]}}', 'must contain 1 through 8 suffixes'),
                @('{"Identity":{"administrativeAccountSuffixes":[".a1",".a2",".a3",".a4",".a5",".a6",".a7",".a8",".a9"]}}', 'must contain 1 through 8 suffixes'),
                @('{"Identity":{"administrativeAccountSuffixes":".adw"}}', 'Identity\.administrativeAccountSuffixes must be an array'),
                @('{"Identity":{"administrativeAccountSuffixes":{"a":".adw"}}}', 'Identity\.administrativeAccountSuffixes must be an array'),
                @('{"Identity":{"administrativeAccountSuffixes":["adw"]}}', 'starts with a dot'),
                @('{"Identity":{"administrativeAccountSuffixes":["."]}}', '2 through 32 characters'),
                @('{"Identity":{"administrativeAccountSuffixes":[". adw"]}}', 'contains no whitespace'),
                @('{"Identity":{"administrativeAccountSuffixes":[".adw\t"]}}', 'contains no whitespace'),
                @('{"Identity":{"administrativeAccountSuffixes":[5]}}', 'must be text'),
                @('{"Identity":{"administrativeAccountSuffixes":[".adw",{"a":1}]}}', 'must be text'),
                @(('{"Identity":{"administrativeAccountSuffixes":[".' + ('a' * 32) + '"]}}'), '2 through 32 characters'),
                @('{"Identity":{"administrativeAccountSuffixes":[".adw",".ADW"]}}', "contains '\.ADW' more than once")
            )
            foreach ($case in $cases) {
                [IO.File]::WriteAllText($caseUser, $case[0], $utf8)
                $result = Test-KNATConfiguration -Path $caseUser
                $result.IsValid | Should Be $false
                $errorText = @($result.Errors) -join ' '
                $errorText | Should Match 'Identity\.administrativeAccountSuffixes'
                $errorText | Should Match $case[1]
                $errorText | Should Not Match 'Cannot convert|Exception calling|cannot be found on this object'
            }
        }

        It 'still validates the older single key and accepts a configuration without the list' {
            [IO.File]::WriteAllText($caseUser, '{"Identity":{"administrativeAccountSuffix":""}}', $utf8)
            (@((Test-KNATConfiguration -Path $caseUser).Errors) -join ' ') | Should Match 'Identity\.administrativeAccountSuffix cannot be empty'

            $withoutList = New-KNATEndpointIdentityTestConfiguration -Remove @('administrativeAccountSuffixes')
            (& (Get-Module KNAT) { param ($c) Test-KNATConfigurationData -Configuration $c } $withoutList).IsValid | Should Be $true
        }

        It 'documents the key in the configuration README' {
            $readme = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Config\README.md'))
            $readme | Should Match 'Identity\.administrativeAccountSuffixes'
            $readme | Should Match '\.adf'
        }
    }
}
