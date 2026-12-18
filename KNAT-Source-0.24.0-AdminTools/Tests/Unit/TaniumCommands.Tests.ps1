#Requires -Version 5.1

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function New-KNATTaniumCommandTestConfiguration {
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
        # Token persistence ships on since 0.24.0; these tests open it case by case.
        $configuration['Tanium']['api']['allowTokenPersistence'] = $false
        foreach ($key in $Api.Keys) { $configuration['Tanium']['api'][$key] = $Api[$key] }
        $configuration
    } $Api $ApiEnabled $TaniumEnabled
}

function New-KNATTaniumCommandTestCertificate {
    param (
        [string]$Subject = 'CN=KNAT Test Client',
        [string[]]$Usages = @('1.3.6.1.5.5.7.3.2'),
        [switch]$NoEnhancedKeyUsage,
        [switch]$WithoutPrivateKey,
        [int]$NotBeforeDays = -1,
        [int]$NotAfterDays = 30
    )
    $rsa = [System.Security.Cryptography.RSA]::Create(2048)
    $request = New-Object System.Security.Cryptography.X509Certificates.CertificateRequest($Subject, $rsa, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    if (-not $NoEnhancedKeyUsage) {
        $oids = New-Object System.Security.Cryptography.OidCollection
        foreach ($usage in $Usages) { $null = $oids.Add((New-Object System.Security.Cryptography.Oid($usage))) }
        $request.CertificateExtensions.Add((New-Object System.Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension($oids, $false)))
    }
    $certificate = $request.CreateSelfSigned([datetimeoffset]::UtcNow.AddDays($NotBeforeDays), [datetimeoffset]::UtcNow.AddDays($NotAfterDays))
    if ($WithoutPrivateKey) {
        return (New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(, [byte[]]$certificate.RawData))
    }
    return $certificate
}

function Get-KNATTaniumCommandTestError {
    param ([Parameter(Mandatory)][scriptblock]$ScriptBlock)
    try {
        $null = & $ScriptBlock
    }
    catch {
        return $_
    }
    return $null
}

function ConvertFrom-KNATTaniumCommandTestSecureString {
    param ([Parameter(Mandatory)][System.Security.SecureString]$Value)
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Value)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    }
}

Describe 'KNAT Tanium commands' {
    BeforeAll {
        $script:Module = Import-Module -Name $moduleManifest -Force -PassThru
        $script:PlainToken = 'token-0123456789abcdefABCDEF0123'
        $script:TestToken = ConvertTo-SecureString -String $script:PlainToken -AsPlainText -Force
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # Tripwires: no command in this file may reach the network or the real certificate store.
    Mock -ModuleName KNAT Invoke-RestMethod { throw 'Invoke-RestMethod tripwire: KNAT must not call it.' }
    Mock -ModuleName KNAT Invoke-WebRequest { throw 'Invoke-WebRequest tripwire: a network call was attempted.' }
    Mock -ModuleName KNAT Invoke-KNATTaniumHttpRequest { throw 'Tanium seam tripwire: a request was attempted.' }
    Mock -ModuleName KNAT Get-KNATTaniumClientCertificateCandidate { @() }
    Mock -ModuleName KNAT Start-Sleep { }

    Context 'Exported commands' {
        It 'exports the five Tanium Gateway commands with help' {
            foreach ($name in @('Get-KNATTaniumProvider', 'Test-KNATTaniumConnection', 'Save-KNATTaniumApiToken', 'Remove-KNATTaniumApiToken', 'Get-KNATTaniumClientCertificate')) {
                $command = Get-Command -Module KNAT -Name $name -ErrorAction SilentlyContinue
                $command | Should Not BeNullOrEmpty
                (Get-Help -Name $name).Synopsis | Should Not BeNullOrEmpty
            }
            (Get-Command -Module KNAT -Name 'Save-KNATTaniumApiToken').Parameters['ApiToken'].ParameterType | Should Be ([System.Security.SecureString])
            (Get-Command -Module KNAT -Name 'Test-KNATTaniumConnection').Parameters['ApiToken'].ParameterType | Should Be ([System.Security.SecureString])
            (Get-Command -Module KNAT -Name 'Save-KNATTaniumApiToken').Parameters.ContainsKey('WhatIf') | Should Be $true
            (Get-Command -Module KNAT -Name 'Remove-KNATTaniumApiToken').Parameters.ContainsKey('WhatIf') | Should Be $true
        }
    }

    Context 'Provider state and diagnostics (no network)' {
        It 'reports NotConfigured with the shipped configuration and does not throw' {
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'p1\u.json') -LastValidConfigurationPath (Join-Path $TestDrive 'p1\l.json') -DoNotUpdateLastValid
            $provider = Get-KNATTaniumProvider -Configuration $configuration -SecretRoot (Join-Path $TestDrive 'p1-secrets')
            $provider.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.Provider'
            # 0.24.0: the gate ships open, but there is no server until the operator saves one.
            $provider.State | Should Be 'NotConfigured'
            $provider.Reason | Should Match 'serverUrl'
            $provider.GateOpen | Should Be $true
            $provider.LiveQuestionsAllowed | Should Be $false
            $provider.TokenPersistenceAllowed | Should Be $true
            $provider.ClientCertificateMode | Should Be 'None'
            $provider.SavedTokenState | Should Be 'None'
            $provider.TokenExpiryState | Should Be 'Unknown'
            $provider.TokenExpiresOn | Should BeNullOrEmpty
            $provider.NetworkActivityPerformed | Should Be $false
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'needs both Tanium.enabled and Tanium.api.enabled as the Boolean value true' {
            $taniumOff = Get-KNATTaniumProvider -Configuration (New-KNATTaniumCommandTestConfiguration -TaniumEnabled $false) -SecretRoot (Join-Path $TestDrive 'p2')
            $taniumOff.State | Should Be 'Disabled'
            $taniumOff.Reason | Should Match 'Tanium.enabled is not'
            $textGate = New-KNATTaniumCommandTestConfiguration
            $textGate['Tanium']['api']['enabled'] = 'true'
            (Get-KNATTaniumProvider -Configuration $textGate -SecretRoot (Join-Path $TestDrive 'p2')).State | Should Be 'Disabled'
            $numberGate = New-KNATTaniumCommandTestConfiguration
            $numberGate['Tanium']['api']['enabled'] = 1
            (Get-KNATTaniumProvider -Configuration $numberGate -SecretRoot (Join-Path $TestDrive 'p2')).State | Should Be 'Disabled'
            $missingApi = New-KNATTaniumCommandTestConfiguration
            $missingApi['Tanium'].Remove('api')
            $missing = Get-KNATTaniumProvider -Configuration $missingApi -SecretRoot (Join-Path $TestDrive 'p2')
            $missing.State | Should Be 'Disabled'
            $missing.Reason | Should Match 'missing or is not an object'
        }

        It 'reports NotConfigured and Ready from the server URL' {
            $empty = New-KNATTaniumCommandTestConfiguration -Api @{ serverUrl = '' }
            (Get-KNATTaniumProvider -Configuration $empty -SecretRoot (Join-Path $TestDrive 'p3')).State | Should Be 'NotConfigured'
            $bad = New-KNATTaniumCommandTestConfiguration -Api @{ serverUrl = 'http://tanium.example.test' }
            $badProvider = Get-KNATTaniumProvider -Configuration $bad -SecretRoot (Join-Path $TestDrive 'p3')
            $badProvider.State | Should Be 'NotConfigured'
            $badProvider.Reason | Should Match 'https://'
            $ready = Get-KNATTaniumProvider -Configuration (New-KNATTaniumCommandTestConfiguration -Api @{ serverUrl = 'https://Tanium.Example.Test:8443/' }) -SecretRoot (Join-Path $TestDrive 'p3')
            $ready.State | Should Be 'Ready'
            $ready.ServerUrl | Should BeExactly 'https://Tanium.Example.Test:8443'
            $ready.GraphqlUri | Should BeExactly 'https://Tanium.Example.Test:8443/plugin/products/gateway/graphql'
            $ready.NetworkActivityPerformed | Should Be $false
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'adds a Tanium block to the diagnostic snapshot without reading the token' {
            Mock -ModuleName KNAT Get-KNATTaniumSecretPath {
                [pscustomobject]@{ Root = $TestDrive; Path = (Join-Path $TestDrive 'diag-token.json'); TemporaryPath = (Join-Path $TestDrive 'diag-token.json.tmp'); ExpiryPath = (Join-Path $TestDrive 'diag-token.expiry.json'); IsDefault = $true }
            }
            Mock -ModuleName KNAT Read-KNATTaniumSavedApiToken { throw 'The diagnostic snapshot must not read the token.' }
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'd1\u.json') -LastValidConfigurationPath (Join-Path $TestDrive 'd1\l.json') -DoNotUpdateLastValid
            $snapshot = Get-KNATDiagnosticSnapshot -Configuration $configuration
            $snapshot.Tanium.ApiGateOpen | Should Be $true
            $snapshot.Tanium.ServerConfigured | Should Be $false
            $snapshot.Tanium.SavedTokenPresent | Should Be $false
            $snapshot.Tanium.NetworkActivityPerformed | Should Be $false
            [IO.File]::WriteAllText((Join-Path $TestDrive 'diag-token.json'), '{}')
            (Get-KNATDiagnosticSnapshot -Configuration $configuration).Tanium.SavedTokenPresent | Should Be $true
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }
    }

    Context 'Saved token (DPAPI) under TestDrive' {
        BeforeEach {
            $script:SecretRoot = Join-Path -Path $TestDrive -ChildPath ('secrets-' + [guid]::NewGuid().ToString('N'))
            $script:PersistConfiguration = New-KNATTaniumCommandTestConfiguration -Api @{ allowTokenPersistence = $true }
        }

        It 'refuses to save while Tanium.api.allowTokenPersistence is false' {
            $failure = Get-KNATTaniumCommandTestError { Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration (New-KNATTaniumCommandTestConfiguration) -SecretRoot $script:SecretRoot -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_TOKEN_PERSISTENCE_DISABLED'
            Test-Path -LiteralPath $script:SecretRoot | Should Be $false
        }

        It 'refuses to save while the API gate is closed' {
            $failure = Get-KNATTaniumCommandTestError { Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration (New-KNATTaniumCommandTestConfiguration -ApiEnabled $false -Api @{ allowTokenPersistence = $true }) -SecretRoot $script:SecretRoot -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_DISABLED'
        }

        It 'refuses a malformed token before writing anything' {
            $bad = ConvertTo-SecureString -String 'not-a-token-value-at-all' -AsPlainText -Force
            $failure = Get-KNATTaniumCommandTestError { Save-KNATTaniumApiToken -ApiToken $bad -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_TOKEN_FORMAT'
            Test-Path -LiteralPath $script:SecretRoot | Should Be $false
        }

        It 'writes nothing with -WhatIf' {
            $null = Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot -WhatIf
            Test-Path -LiteralPath (Join-Path $script:SecretRoot 'tanium-api-token.json') | Should Be $false
        }

        It 'saves the token twice in a row and keeps it readable by the current user only' {
            # The second save rewrites protected permissions. With Set-Acl that needed
            # SeSecurityPrivilege, which a normal account does not hold (found on NIPR in 0.23.0).
            $null = Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot -Confirm:$false
            $null = Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot -Confirm:$false
            $path = Join-Path $script:SecretRoot 'tanium-api-token.json'
            $acl = Get-Acl -LiteralPath $path
            $acl.AreAccessRulesProtected | Should Be $true
            @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])).Count | Should Be 1
            $writer = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Tanium\Write-KNATTaniumSavedApiToken.ps1'))
            $writer | Should Not Match '(?m)^\s*Set-Acl\b'
            $writer | Should Match 'SetAccessControl'
        }

        It 'round-trips the token through DPAPI, bound to the server, readable by the current user only' {
            $saved = Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot -Confirm:$false
            $saved.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.SavedToken'
            $saved.TokenIncluded | Should Be $false
            $saved.ServerUrl | Should BeExactly 'https://tanium.example.test'
            $path = Join-Path $script:SecretRoot 'tanium-api-token.json'
            $saved.Path | Should BeExactly $path
            Test-Path -LiteralPath ($path + '.tmp') | Should Be $false

            $bytes = [IO.File]::ReadAllBytes($path)
            ($bytes[0] -eq 0xEF) | Should Be $false
            $text = [IO.File]::ReadAllText($path)
            $text.Contains($script:PlainToken) | Should Be $false
            $text.Contains('token-') | Should Be $false
            $envelope = ConvertFrom-Json -InputObject $text
            $envelope.SchemaVersion | Should BeExactly '1.0'
            $envelope.Protection | Should BeExactly 'DPAPI-CurrentUser'
            $envelope.ServerUrl | Should BeExactly 'https://tanium.example.test'
            [string]::IsNullOrEmpty($envelope.EncryptedToken) | Should Be $false

            $currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
            foreach ($item in @($path, $script:SecretRoot)) {
                $acl = Get-Acl -LiteralPath $item
                $acl.AreAccessRulesProtected | Should Be $true
                $rules = @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
                $rules.Count | Should Be 1
                $rules[0].IdentityReference.Value | Should BeExactly $currentUser.Value
                $rules[0].AccessControlType | Should Be 'Allow'
            }

            $settings = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } $script:PersistConfiguration
            $read = & $script:Module { param ($Settings, $Root) Read-KNATTaniumSavedApiToken -Settings $Settings -SecretRoot $Root } $settings $script:SecretRoot
            ($read -is [System.Security.SecureString]) | Should Be $true
            $read.IsReadOnly() | Should Be $true
            (ConvertFrom-KNATTaniumCommandTestSecureString -Value $read) | Should BeExactly $script:PlainToken

            (Get-KNATTaniumProvider -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot).SavedTokenState | Should Be 'Available'
            (Get-KNATTaniumProvider -Configuration (New-KNATTaniumCommandTestConfiguration) -SecretRoot $script:SecretRoot).SavedTokenState | Should Be 'IgnoredPersistenceDisabled'

            # Saving again replaces the file.
            $second = ConvertTo-SecureString -String 'token-SECOND0123456789abcdef' -AsPlainText -Force
            $null = Save-KNATTaniumApiToken -ApiToken $second -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot -Confirm:$false
            $reread = & $script:Module { param ($Settings, $Root) Read-KNATTaniumSavedApiToken -Settings $Settings -SecretRoot $Root } $settings $script:SecretRoot
            (ConvertFrom-KNATTaniumCommandTestSecureString -Value $reread) | Should BeExactly 'token-SECOND0123456789abcdef'
            @(Get-ChildItem -LiteralPath $script:SecretRoot -Force).Count | Should Be 1
        }

        It 'does not send a token saved for another server' {
            $null = Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot -Confirm:$false
            $other = New-KNATTaniumCommandTestConfiguration -Api @{ allowTokenPersistence = $true; serverUrl = 'https://other.example.test' }
            (Get-KNATTaniumProvider -Configuration $other -SecretRoot $script:SecretRoot).SavedTokenState | Should Be 'OtherServer'
            $failure = Get-KNATTaniumCommandTestError { Test-KNATTaniumConnection -Configuration $other -SecretRoot $script:SecretRoot }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SAVED_TOKEN_SERVER_MISMATCH'
            $failure.Exception.Message | Should Match 'Remove-KNATTaniumApiToken'
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'reports a damaged saved token as unreadable' {
            $null = New-Item -ItemType Directory -Path $script:SecretRoot
            $path = Join-Path $script:SecretRoot 'tanium-api-token.json'
            [IO.File]::WriteAllText($path, '{"SchemaVersion":"1.0","Protection":"DPAPI-CurrentUser","ServerUrl":"https://tanium.example.test","SavedAt":"2026-12-09T10:00:00Z","EncryptedToken":"00ff00ff"}')
            $settings = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } $script:PersistConfiguration
            $failure = Get-KNATTaniumCommandTestError { & $script:Module { param ($Settings, $Root) Read-KNATTaniumSavedApiToken -Settings $Settings -SecretRoot $Root } $settings $script:SecretRoot }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SAVED_TOKEN_UNREADABLE'
            [IO.File]::WriteAllText($path, 'not json')
            (Get-KNATTaniumProvider -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot).SavedTokenState | Should Be 'Unreadable'
            $failure = Get-KNATTaniumCommandTestError { & $script:Module { param ($Settings, $Root) Read-KNATTaniumSavedApiToken -Settings $Settings -SecretRoot $Root } $settings $script:SecretRoot }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SAVED_TOKEN_UNREADABLE'
        }

        It 'forgets the saved token and a leftover temporary file' {
            $null = Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot -Confirm:$false
            [IO.File]::WriteAllText((Join-Path $script:SecretRoot 'tanium-api-token.json.tmp'), '{}')
            $null = Remove-KNATTaniumApiToken -SecretRoot $script:SecretRoot -WhatIf
            Test-Path -LiteralPath (Join-Path $script:SecretRoot 'tanium-api-token.json') | Should Be $true
            $removed = Remove-KNATTaniumApiToken -SecretRoot $script:SecretRoot -Confirm:$false
            $removed.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.SavedTokenRemoval'
            $removed.Removed | Should Be $true
            @(Get-ChildItem -LiteralPath $script:SecretRoot -Force).Count | Should Be 0
            (Remove-KNATTaniumApiToken -SecretRoot $script:SecretRoot -Confirm:$false).Removed | Should Be $false
            (Get-KNATTaniumProvider -Configuration $script:PersistConfiguration -SecretRoot $script:SecretRoot).SavedTokenState | Should Be 'None'
        }

        $badRoots = @('\\server\share\secrets', '//server/share', 'relative\secrets', 'C:\secrets*', 'https://example.test/secrets', 'Env:\secrets')
        foreach ($badRoot in $badRoots) {
            It "rejects the secret folder $badRoot" {
                $failure = Get-KNATTaniumCommandTestError { Remove-KNATTaniumApiToken -SecretRoot $badRoot -Confirm:$false }
                $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SECRET_ROOT_INVALID'
                $providerFailure = Get-KNATTaniumCommandTestError { Get-KNATTaniumProvider -Configuration (New-KNATTaniumCommandTestConfiguration) -SecretRoot $badRoot }
                $providerFailure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SECRET_ROOT_INVALID'
            }
        }

        It 'rejects a secret folder on a mapped network drive' {
            Mock -ModuleName KNAT Get-KNATGuiDriveType { [IO.DriveType]::Network }
            $failure = Get-KNATTaniumCommandTestError { Remove-KNATTaniumApiToken -SecretRoot 'Z:\secrets' -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SECRET_ROOT_INVALID'
            $failure.Exception.Message | Should Match 'mapped network drive'
        }

        It 'defaults to the Secrets folder under the local application data folder' {
            $path = & $script:Module { Get-KNATTaniumSecretPath }
            $expected = [IO.Path]::Combine([Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData), 'KNAT', 'Secrets', 'tanium-api-token.json')
            $path.Path | Should BeExactly $expected
            $path.IsDefault | Should Be $true
        }
    }

    Context 'Token resolution' {
        It 'requires a token when none is given and none may be loaded' {
            $settings = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } (New-KNATTaniumCommandTestConfiguration)
            $failure = Get-KNATTaniumCommandTestError { & $script:Module { param ($Settings, $Root) Resolve-KNATTaniumApiToken -Settings $Settings -SecretRoot $Root } $settings (Join-Path $TestDrive 'empty-secrets') }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_TOKEN_REQUIRED'
        }

        It 'prefers the parameter over a saved token' {
            $root = Join-Path $TestDrive 'resolve-secrets'
            $configuration = New-KNATTaniumCommandTestConfiguration -Api @{ allowTokenPersistence = $true }
            $saved = ConvertTo-SecureString -String 'token-SAVED0123456789abcdef' -AsPlainText -Force
            $null = Save-KNATTaniumApiToken -ApiToken $saved -Configuration $configuration -SecretRoot $root -Confirm:$false
            $settings = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } $configuration
            $fromParameter = & $script:Module { param ($Settings, $Token, $Root) Resolve-KNATTaniumApiToken -Settings $Settings -ApiToken $Token -SecretRoot $Root } $settings $script:TestToken $root
            $fromParameter.TokenSource | Should Be 'Parameter'
            $fromSaved = & $script:Module { param ($Settings, $Root) Resolve-KNATTaniumApiToken -Settings $Settings -SecretRoot $Root } $settings $root
            $fromSaved.TokenSource | Should Be 'Saved'
            (ConvertFrom-KNATTaniumCommandTestSecureString -Value $fromSaved.ApiToken) | Should BeExactly 'token-SAVED0123456789abcdef'
            $null = Remove-KNATTaniumApiToken -SecretRoot $root -Confirm:$false
        }
    }

    Context 'Client certificates' {
        It 'selects nothing in mode None and refuses a certificate passed in mode None' {
            $settings = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } (New-KNATTaniumCommandTestConfiguration)
            (& $script:Module { param ($Settings) Resolve-KNATTaniumClientCertificate -Settings $Settings } $settings) | Should BeNullOrEmpty
            $certificate = New-KNATTaniumCommandTestCertificate
            $failure = Get-KNATTaniumCommandTestError { & $script:Module { param ($Settings, $Certificate) Resolve-KNATTaniumClientCertificate -Settings $Settings -ClientCertificate $Certificate } $settings $certificate }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_CLIENT_CERT_MODE'
            Assert-MockCalled -ModuleName KNAT -CommandName Get-KNATTaniumClientCertificateCandidate -Times 0 -Exactly -Scope It
        }

        It 'judges eligibility by private key, validity period and Client Authentication' {
            $cases = @(
                @{ Certificate = (New-KNATTaniumCommandTestCertificate); Eligible = $true; Reason = $null }
                @{ Certificate = (New-KNATTaniumCommandTestCertificate -WithoutPrivateKey); Eligible = $false; Reason = 'no private key' }
                @{ Certificate = (New-KNATTaniumCommandTestCertificate -NotBeforeDays -30 -NotAfterDays -1); Eligible = $false; Reason = 'expired' }
                @{ Certificate = (New-KNATTaniumCommandTestCertificate -NotBeforeDays 5 -NotAfterDays 30); Eligible = $false; Reason = 'not valid yet' }
                @{ Certificate = (New-KNATTaniumCommandTestCertificate -Usages @('1.3.6.1.5.5.7.3.4')); Eligible = $false; Reason = 'not valid for Client Authentication' }
                @{ Certificate = (New-KNATTaniumCommandTestCertificate -NoEnhancedKeyUsage); Eligible = $false; Reason = 'no Enhanced Key Usage' }
            )
            foreach ($case in $cases) {
                $check = & $script:Module { param ($Certificate) Test-KNATTaniumClientCertificate -Certificate $Certificate } $case.Certificate
                $check.Eligible | Should Be $case.Eligible
                if ($null -ne $case.Reason) {
                    ($check.IneligibleReasons -join ' ') | Should Match $case.Reason
                }
            }
        }

        It 'picks the only eligible smart-card certificate' {
            $good = New-KNATTaniumCommandTestCertificate -Subject 'CN=Only Good'
            $noKey = New-KNATTaniumCommandTestCertificate -Subject 'CN=No Key' -WithoutPrivateKey
            & $script:Module { param ($List) $script:KNATTestCertificates = $List } @($good, $noKey)
            Mock -ModuleName KNAT Get-KNATTaniumClientCertificateCandidate { $script:KNATTestCertificates }
            $settings = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } (New-KNATTaniumCommandTestConfiguration -Api @{ clientCertificateMode = 'SmartCard' })
            $selected = & $script:Module { param ($Settings) Resolve-KNATTaniumClientCertificate -Settings $Settings } $settings
            $selected.Thumbprint | Should BeExactly $good.Thumbprint
        }

        It 'reports several eligible certificates as ambiguous and honours a thumbprint pin' {
            $first = New-KNATTaniumCommandTestCertificate -Subject 'CN=First Card'
            $second = New-KNATTaniumCommandTestCertificate -Subject 'CN=Second Card'
            & $script:Module { param ($List) $script:KNATTestCertificates = $List } @($first, $second)
            Mock -ModuleName KNAT Get-KNATTaniumClientCertificateCandidate { $script:KNATTestCertificates }
            $settings = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } (New-KNATTaniumCommandTestConfiguration -Api @{ clientCertificateMode = 'SmartCard' })
            $failure = Get-KNATTaniumCommandTestError { & $script:Module { param ($Settings) Resolve-KNATTaniumClientCertificate -Settings $Settings } $settings }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_CLIENT_CERT_AMBIGUOUS'
            $failure.Exception.Message | Should Match 'CN=First Card'
            $failure.Exception.Message | Should Match 'CN=Second Card'
            $failure.Exception.Message | Should Match 'clientCertificateThumbprint'

            $pinned = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } (New-KNATTaniumCommandTestConfiguration -Api @{ clientCertificateMode = 'SmartCard'; clientCertificateThumbprint = $second.Thumbprint.ToLowerInvariant() })
            (& $script:Module { param ($Settings) Resolve-KNATTaniumClientCertificate -Settings $Settings } $pinned).Thumbprint | Should BeExactly $second.Thumbprint

            $failure = Get-KNATTaniumCommandTestError { & $script:Module { param ($Settings, $Certificate) Resolve-KNATTaniumClientCertificate -Settings $Settings -ClientCertificate $Certificate } $pinned $first }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_CLIENT_CERT_INVALID'

            $missingPin = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } (New-KNATTaniumCommandTestConfiguration -Api @{ clientCertificateMode = 'SmartCard'; clientCertificateThumbprint = ('A' * 40) })
            $failure = Get-KNATTaniumCommandTestError { & $script:Module { param ($Settings) Resolve-KNATTaniumClientCertificate -Settings $Settings } $missingPin }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_CLIENT_CERT_NOT_FOUND'

            $rows = @(Get-KNATTaniumClientCertificate -Configuration (New-KNATTaniumCommandTestConfiguration -Api @{ clientCertificateMode = 'SmartCard'; clientCertificateThumbprint = $second.Thumbprint }))
            $rows.Count | Should Be 2
            $rows[0].Thumbprint | Should BeExactly $second.Thumbprint
            $rows[0].Pinned | Should Be $true
            $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.ClientCertificate'
        }

        It 'reports no eligible certificate as not found and lists ineligible ones on request' {
            $noKey = New-KNATTaniumCommandTestCertificate -Subject 'CN=No Key' -WithoutPrivateKey
            & $script:Module { param ($List) $script:KNATTestCertificates = $List } @($noKey)
            Mock -ModuleName KNAT Get-KNATTaniumClientCertificateCandidate { $script:KNATTestCertificates }
            $settings = & $script:Module { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } (New-KNATTaniumCommandTestConfiguration -Api @{ clientCertificateMode = 'SmartCard' })
            $failure = Get-KNATTaniumCommandTestError { & $script:Module { param ($Settings) Resolve-KNATTaniumClientCertificate -Settings $Settings } $settings }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_CLIENT_CERT_NOT_FOUND'
            @(Get-KNATTaniumClientCertificate -Configuration (New-KNATTaniumCommandTestConfiguration)).Count | Should Be 0
            $all = @(Get-KNATTaniumClientCertificate -Configuration (New-KNATTaniumCommandTestConfiguration) -IncludeIneligible)
            $all.Count | Should Be 1
            $all[0].Eligible | Should Be $false
        }
    }

    Context 'Test-KNATTaniumConnection' {
        Mock -ModuleName KNAT Invoke-KNATTaniumHttpRequest {
            $script:KNATTestConnectionBody = (New-Object Text.UTF8Encoding($false)).GetString($Body)
            $script:KNATTestConnectionCertificate = $ClientCertificate
            $script:KNATTestConnectionResponse
        }

        $setResponse = {
            param ([int]$StatusCode, [AllowNull()][string]$Body)
            & $script:Module {
                param ($StatusCode, $Body)
                $script:KNATTestConnectionResponse = [pscustomobject]@{
                    SchemaVersion = '1.0'; StatusCode = $StatusCode; Body = $Body; BodyTooLarge = $false; RedirectHost = $null
                    TransportError = 'None'; TransportMessage = $null; ExceptionType = $null; DurationMs = [long]37
                }
            } $StatusCode $Body
        }

        It 'throws KNAT_TANIUM_NOT_CONFIGURED with the shipped configuration, KNAT_TANIUM_DISABLED with a closed gate, and sends nothing' {
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'c1\u.json') -LastValidConfigurationPath (Join-Path $TestDrive 'c1\l.json') -DoNotUpdateLastValid
            $failure = Get-KNATTaniumCommandTestError { Test-KNATTaniumConnection -Configuration $configuration -ApiToken $script:TestToken }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_NOT_CONFIGURED'
            $failure = Get-KNATTaniumCommandTestError { Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration -ApiEnabled $false) -ApiToken $script:TestToken }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_DISABLED'
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'throws KNAT_TANIUM_NOT_CONFIGURED without a server URL' {
            $failure = Get-KNATTaniumCommandTestError { Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration -Api @{ serverUrl = '' }) -ApiToken $script:TestToken }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_NOT_CONFIGURED'
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'throws KNAT_TANIUM_TOKEN_REQUIRED without a token' {
            $failure = Get-KNATTaniumCommandTestError { Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -SecretRoot (Join-Path $TestDrive 'none') }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_TOKEN_REQUIRED'
            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-KNATTaniumHttpRequest -Times 0 -Exactly -Scope It
        }

        It 'reports the server time, user and persona' {
            & $setResponse 200 '{"data":{"now":"2026-12-09T10:00:00Z","currentUserContext":{"user":{"id":"42","username":"jdoe","displayName":"Jane Doe"},"persona":{"id":"7","name":"KNAT Read Only"}}}}'
            $result = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -WarningVariable warnings -WarningAction SilentlyContinue
            $result.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.ConnectionTest'
            $result.Succeeded | Should Be $true
            $result.State | Should Be 'Connected'
            $result.Server | Should BeExactly 'tanium.example.test'
            $result.ServerTime.UtcDateTime | Should Be (New-Object DateTime(2026, 12, 9, 10, 0, 0, [DateTimeKind]::Utc))
            $result.LatencyMs | Should Be 37
            $result.UserId | Should BeExactly '42'
            $result.UserName | Should BeExactly 'jdoe'
            $result.DisplayName | Should BeExactly 'Jane Doe'
            $result.PersonaId | Should BeExactly '7'
            $result.PersonaName | Should BeExactly 'KNAT Read Only'
            $result.DefaultPersona | Should Be $false
            $result.TokenSource | Should Be 'Parameter'
            $result.ErrorCode | Should BeNullOrEmpty
            @($result.Warnings).Count | Should Be 0
            @($warnings).Count | Should Be 0
            $sent = & $script:Module { $script:KNATTestConnectionBody }
            $sent | Should Match 'query KnatConnectionTest'
            $sent | Should Match 'now'
            $sent | Should Match 'currentUserContext'
            $sent.Contains('token-') | Should Be $false
            (ConvertTo-Json -InputObject $result -Depth 6).Contains($script:PlainToken) | Should Be $false
        }

        It 'warns about the default persona' {
            & $setResponse 200 '{"data":{"now":"2026-12-09T10:00:00Z","currentUserContext":{"user":{"id":"42","username":"jdoe","displayName":"Jane Doe"},"persona":null}}}'
            $result = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -WarningVariable warnings -WarningAction SilentlyContinue
            $result.Succeeded | Should Be $true
            $result.DefaultPersona | Should Be $true
            (@($result.Warnings) -join ' ') | Should Match 'default persona'
            (@($warnings) -join ' ') | Should Match 'limited to submitting only query requests'

            & $setResponse 200 '{"data":{"now":"2026-12-09T10:00:00Z","currentUserContext":{"user":{"id":"42"},"persona":{"id":null,"name":"Default"}}}}'
            (Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -WarningAction SilentlyContinue).DefaultPersona | Should Be $true
        }

        $stateRows = @(
            @{ Status = 401; State = 'TokenRejected'; Code = 'KNAT_TANIUM_TOKEN_REJECTED' }
            @{ Status = 403; State = 'Forbidden'; Code = 'KNAT_TANIUM_FORBIDDEN' }
            @{ Status = 404; State = 'GatewayNotFound'; Code = 'KNAT_TANIUM_GATEWAY_NOT_FOUND' }
            @{ Status = 502; State = 'GatewayUnavailable'; Code = 'KNAT_TANIUM_GATEWAY_UNAVAILABLE' }
            @{ Status = 503; State = 'Busy'; Code = 'KNAT_TANIUM_BUSY' }
            @{ Status = 301; State = 'RedirectRefused'; Code = 'KNAT_TANIUM_REDIRECT_REFUSED' }
            @{ Status = 500; State = 'Failed'; Code = 'KNAT_TANIUM_SERVER_ERROR' }
        )
        foreach ($stateRow in $stateRows) {
            It "returns State $($stateRow.State) for HTTP $($stateRow.Status) without throwing" {
                & $setResponse $stateRow.Status 'denied'
                $result = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -WarningAction SilentlyContinue
                $result.Succeeded | Should Be $false
                $result.State | Should Be $stateRow.State
                $result.ErrorCode | Should BeExactly $stateRow.Code
                [string]::IsNullOrEmpty($result.ErrorMessage) | Should Be $false
                $result.UserId | Should BeNullOrEmpty
            }
        }

        # Failures without an HTTP answer (Pester 3 has no nested Context, so these sit here).
        Mock -ModuleName KNAT Test-KNATTaniumNetworkPath {
            [pscustomobject]@{ Step = 1; Check = 'Address'; Outcome = 'Passed'; Detail = 'mock' }
            [pscustomobject]@{ Step = 2; Check = 'What this means'; Outcome = 'Failed'; Detail = 'mock conclusion' }
        }
        $setTransportFailure = {
            param ([string]$TransportError, [string]$TransportMessage)
            & $script:Module {
                param ($TransportError, $TransportMessage)
                $script:KNATTestConnectionResponse = [pscustomobject]@{
                    SchemaVersion = '1.0'; StatusCode = 0; Body = $null; BodyTooLarge = $false; RedirectHost = $null
                    TransportError = $TransportError; TransportMessage = $TransportMessage; ExceptionType = 'System.Net.WebException'; DurationMs = [long]5
                }
            } $TransportError $TransportMessage
        }

        $transportRows = @(
            @{ Transport = 'NameResolution'; State = 'Unreachable'; Code = 'KNAT_TANIUM_UNREACHABLE' }
            @{ Transport = 'ConnectFailure'; State = 'Unreachable'; Code = 'KNAT_TANIUM_UNREACHABLE' }
            @{ Transport = 'ConnectionClosed'; State = 'ConnectionClosed'; Code = 'KNAT_TANIUM_CONNECTION_CLOSED' }
            @{ Transport = 'Proxy'; State = 'ProxyBlocked'; Code = 'KNAT_TANIUM_PROXY' }
            @{ Transport = 'Timeout'; State = 'Timeout'; Code = 'KNAT_TANIUM_TIMEOUT' }
        )
        foreach ($transportRow in $transportRows) {
            It "returns State $($transportRow.State) for a $($transportRow.Transport) failure, with what Windows reported" {
                & $setTransportFailure $transportRow.Transport 'Windows said so token-CANARY0123456789abcdef'
                $result = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -WarningAction SilentlyContinue
                $result.Succeeded | Should Be $false
                $result.State | Should Be $transportRow.State
                $result.ErrorCode | Should BeExactly $transportRow.Code
                $result.ErrorDetail | Should Match 'Windows said so'
                $result.ErrorDetail.Contains('CANARY') | Should Be $false
                # Without -Diagnose the step-by-step check does not run.
                @($result.NetworkChecks).Count | Should Be 0
                Assert-MockCalled -ModuleName KNAT -CommandName Test-KNATTaniumNetworkPath -Times 0 -Exactly -Scope It
            }
        }

        It 'adds the step-by-step check with -Diagnose' {
            & $setTransportFailure 'ConnectFailure' 'Unable to connect to the remote server'
            $result = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -Diagnose -WarningAction SilentlyContinue
            $result.State | Should Be 'Unreachable'
            @($result.NetworkChecks).Count | Should Be 2
            $result.NetworkChecks[1].Detail | Should BeExactly 'mock conclusion'
            Assert-MockCalled -ModuleName KNAT -CommandName Test-KNATTaniumNetworkPath -Times 1 -Exactly -Scope It
            # The check is told what the request reported, so it can repeat it in the steps.
            Assert-MockCalled -ModuleName KNAT -CommandName Test-KNATTaniumNetworkPath -Times 1 -Exactly -Scope It -ParameterFilter {
                $FailureCode -eq 'KNAT_TANIUM_UNREACHABLE' -and -not [string]::IsNullOrWhiteSpace($FailureDetail) -and $RequestTimeoutSeconds -gt 0
            }
        }

        It 'does not run the step-by-step check when the server answered or the test passed' {
            & $setResponse 401 ''
            $rejected = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -Diagnose -WarningAction SilentlyContinue
            $rejected.State | Should Be 'TokenRejected'
            @($rejected.NetworkChecks).Count | Should Be 0
            & $setResponse 200 '{"data":{"now":"2026-12-09T10:00:00Z","currentUserContext":{"user":{"id":"42"},"persona":{"id":"7","name":"KNAT Read Only"}}}}'
            $connected = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -Diagnose -WarningAction SilentlyContinue
            $connected.Succeeded | Should Be $true
            @($connected.NetworkChecks).Count | Should Be 0
            $connected.ErrorDetail | Should BeNullOrEmpty
            Assert-MockCalled -ModuleName KNAT -CommandName Test-KNATTaniumNetworkPath -Times 0 -Exactly -Scope It
        }

        It 'reports a body without the user context as InvalidResponse' {
            & $setResponse 200 '{"data":{"now":"2026-12-09T10:00:00Z","currentUserContext":null}}'
            $result = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration) -ApiToken $script:TestToken -WarningAction SilentlyContinue
            $result.Succeeded | Should Be $false
            $result.State | Should Be 'InvalidResponse'
        }

        It 'uses a saved token and says how to replace it when Tanium rejects it' {
            $root = Join-Path $TestDrive 'connection-secrets'
            $configuration = New-KNATTaniumCommandTestConfiguration -Api @{ allowTokenPersistence = $true }
            $null = Save-KNATTaniumApiToken -ApiToken $script:TestToken -Configuration $configuration -SecretRoot $root -Confirm:$false
            & $setResponse 401 ''
            $result = Test-KNATTaniumConnection -Configuration $configuration -SecretRoot $root -WarningAction SilentlyContinue
            $result.TokenSource | Should Be 'Saved'
            $result.State | Should Be 'TokenRejected'
            $result.ErrorMessage | Should Match 'Remove-KNATTaniumApiToken'
        }

        It 'presents the selected smart-card certificate' {
            $certificate = New-KNATTaniumCommandTestCertificate -Subject 'CN=Connection Card'
            & $script:Module { param ($List) $script:KNATTestCertificates = $List } @($certificate)
            Mock -ModuleName KNAT Get-KNATTaniumClientCertificateCandidate { $script:KNATTestCertificates }
            & $setResponse 200 '{"data":{"now":"2026-12-09T10:00:00Z","currentUserContext":{"user":{"id":"1"},"persona":{"id":"2","name":"p"}}}}'
            $result = Test-KNATTaniumConnection -Configuration (New-KNATTaniumCommandTestConfiguration -Api @{ clientCertificateMode = 'SmartCard' }) -ApiToken $script:TestToken
            $result.ClientCertificateThumbprint | Should BeExactly $certificate.Thumbprint
            (& $script:Module { $script:KNATTestConnectionCertificate }).Thumbprint | Should BeExactly $certificate.Thumbprint
        }
    }

    Context 'Support bundle canary' {
        It 'keeps token-shaped text out of every file in the bundle and says so in README.txt' {
            $canary = 'token-CANARY0123456789abcdef'
            $logFile = Join-Path $TestDrive 'bundle-logs\knat-application-20261209.jsonl'
            $null = New-Item -ItemType Directory -Path (Split-Path $logFile) -Force
            [IO.File]::WriteAllText($logFile, ('{"SchemaVersion":"1.0","EventType":"TaniumCanary","Timestamp":"2026-12-09T10:00:00Z","Message":"leaked ' + $canary + '","Data":{"Header":"' + $canary + '"}}' + "`r`n"))
            & $script:Module { param ($Path, $Canary) $script:KNATTestLogFile = $Path; $script:KNATTestCanary = $Canary } $logFile $canary
            Mock -ModuleName KNAT Get-KNATLogPath { $script:KNATTestLogFile }
            Mock -ModuleName KNAT Get-KNATDiagnosticSnapshot {
                [pscustomobject]@{ SchemaVersion = '1.0'; GeneratedAt = [datetimeoffset]::Now; Note = "snapshot $($script:KNATTestCanary)" }
            }
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'b1\u.json') -LastValidConfigurationPath (Join-Path $TestDrive 'b1\l.json') -DoNotUpdateLastValid
            $configuration.EffectiveConfiguration['Tanium']['api']['serverUrl'] = "https://$canary.example.test"
            $bundlePath = Join-Path $TestDrive 'bundle\knat-support.zip'
            $artifact = Export-KNATSupportBundle -Path $bundlePath -Configuration $configuration -IncludeConfiguration -IncludeLogs -CreateDirectory -Confirm:$false
            $artifact.FileCount | Should Be 4

            Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
            $archive = [IO.Compression.ZipFile]::OpenRead($bundlePath)
            try {
                $texts = @{}
                foreach ($entry in $archive.Entries) {
                    $reader = New-Object IO.StreamReader($entry.Open())
                    try { $texts[$entry.FullName] = $reader.ReadToEnd() } finally { $reader.Dispose() }
                }
            }
            finally {
                $archive.Dispose()
            }
            foreach ($name in $texts.Keys) {
                $texts[$name].Contains('CANARY') | Should Be $false
            }
            $texts['README.txt'] | Should Match 'No Tanium API token is included. Tanium Gateway was not contacted.'
            $texts['logs.json'] | Should Match 'TaniumCanary'
            $texts['diagnostics.json'] | Should Match ([regex]::Escape('token-[REDACTED]'))
        }
    }
}
