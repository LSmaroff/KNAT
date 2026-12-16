#Requires -Version 5.1

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT configuration service' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $script:userPath = Join-Path -Path $TestDrive -ChildPath 'knat.user.json'
        $script:lastValidPath = Join-Path -Path $TestDrive -ChildPath 'knat.last-valid.json'
    }

    It 'loads shipped defaults when no user override exists' {
        $result = Get-KNATConfiguration -UserConfigurationPath $userPath -LastValidConfigurationPath $lastValidPath
        $result.Source | Should Be 'ShippedDefault'
        $result.EffectiveConfiguration.Targeting.maximumTargets | Should Be 1000
        $result.EffectiveConfiguration.DRA.enabled | Should Be $false
        $result.EffectiveConfiguration.DRA.allowInstallPrompt | Should Be $false
        $result.EffectiveConfiguration.DRA.allowGroupMove | Should Be $false
        $result.EffectiveConfiguration.DRA.timeoutSeconds | Should Be 100
    }

    It 'merges a partial user override' {
        Set-Content -LiteralPath $userPath -Value '{"Logging":{"retentionDays":30}}' -Encoding UTF8
        $result = Get-KNATConfiguration -UserConfigurationPath $userPath -LastValidConfigurationPath $lastValidPath
        $result.Source | Should Be 'UserOverride'
        $result.EffectiveConfiguration.Logging.retentionDays | Should Be 30
        $result.EffectiveConfiguration.Targeting.maximumTargets | Should Be 1000
    }

    It 'falls back to the last valid override' {
        Set-Content -LiteralPath $userPath -Value '{"Logging":{"retentionDays":30}}' -Encoding UTF8
        $null = Get-KNATConfiguration -UserConfigurationPath $userPath -LastValidConfigurationPath $lastValidPath
        Set-Content -LiteralPath $userPath -Value '{"Logging":{"retentionDays":0}}' -Encoding UTF8
        $result = Get-KNATConfiguration -UserConfigurationPath $userPath -LastValidConfigurationPath $lastValidPath
        $result.Source | Should Be 'LastValid'
        $result.IsFallback | Should Be $true
        $result.EffectiveConfiguration.Logging.retentionDays | Should Be 30
    }

    It 'rejects an unknown property' {
        Set-Content -LiteralPath $userPath -Value '{"UnknownSection":{}}' -Encoding UTF8
        $result = Test-KNATConfiguration -Path $userPath
        $result.IsValid | Should Be $false
        $result.Errors -join ' ' | Should Match 'Unknown configuration property'
    }
    It 'atomically replaces an existing JSON file' {
        $path = Join-Path -Path $TestDrive -ChildPath 'replace.json'
        $module = Get-Module -Name KNAT
        & $module {
            param($JsonPath)
            Write-KNATJsonFile -Path $JsonPath -InputObject ([ordered]@{ Value = 1 })
            Write-KNATJsonFile -Path $JsonPath -InputObject ([ordered]@{ Value = 2 })
        } $path

        $stored = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $stored.Value | Should Be 2
        @(Get-ChildItem -LiteralPath $TestDrive -Filter '.*.bak' -File -ErrorAction SilentlyContinue).Count | Should Be 0
    }

    Context 'Configuration file shape and value types' {
        BeforeEach {
            $script:caseRoot = Join-Path -Path $TestDrive -ChildPath ('shape-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $script:caseRoot -ItemType Directory -Force
            $script:caseUser = Join-Path -Path $script:caseRoot -ChildPath 'knat.user.json'
            $script:caseLast = Join-Path -Path $script:caseRoot -ChildPath 'knat.last-valid.json'
            $script:utf8 = New-Object Text.UTF8Encoding($false)
        }

        It 'rejects a user file that is not one JSON object and keeps the last-valid copy' {
            [IO.File]::WriteAllText($caseUser, '{"Logging":{"retentionDays":30}}', $utf8)
            $first = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
            $first.Source | Should Be 'UserOverride'
            $savedLastValid = [IO.File]::ReadAllText($caseLast)

            foreach ($content in @('true', '5', '[{}]', '"text"')) {
                [IO.File]::WriteAllText($caseUser, $content, $utf8)
                $result = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
                $result.Source | Should Be 'LastValid'
                $result.IsFallback | Should Be $true
                $result.EffectiveConfiguration.Logging.retentionDays | Should Be 30
                (@($result.Warnings) -join ' ') | Should Match 'one top-level JSON object'
                [IO.File]::ReadAllText($caseLast) | Should BeExactly $savedLastValid
                (Test-KNATConfiguration -Path $caseUser).IsValid | Should Be $false
            }
        }

        It 'reports values of the wrong type as field errors instead of exceptions' {
            $cases = @(
                @('{"Identity":{"administrativeAccountSuffix":[".adw",".adm"]}}', 'Identity\.administrativeAccountSuffix must be a text value'),
                @('{"Identity":{"administrativeAccountSuffix":{"a":1}}}', 'Identity\.administrativeAccountSuffix must be a text value'),
                @('{"Paths":{"dataFolderName":["KNAT"]}}', 'Paths\.dataFolderName must be a text value'),
                @('{"DRA":{"requestTypes":{"UnlockAccount":true}}}', 'DRA\.requestTypes must be an array'),
                @('{"Remoting":{"defaultThrottleLimit":"abc"}}', 'Remoting\.defaultThrottleLimit must be an integer'),
                @('{"Remoting":{"defaultThrottleLimit":3000000000}}', 'Remoting\.defaultThrottleLimit must be an integer'),
                @('{"ActiveDirectory":{"serverTimeLimitSeconds":[20]}}', 'ActiveDirectory\.serverTimeLimitSeconds must be an integer'),
                @('{"Profiles":{"profileRoots":["C:\\Users\\<x>"]}}', 'Profiles\.profileRoots contains a path with characters')
            )
            foreach ($case in $cases) {
                [IO.File]::WriteAllText($caseUser, $case[0], $utf8)
                $result = Test-KNATConfiguration -Path $caseUser
                $result.IsValid | Should Be $false
                $errorText = @($result.Errors) -join ' '
                $errorText | Should Match $case[1]
                $errorText | Should Not Match 'Cannot convert|Exception calling|cannot be found on this object'
            }
        }

        It 'still accepts integers written as text and a single profile object' {
            [IO.File]::WriteAllText($caseUser, '{"Remoting":{"defaultThrottleLimit":"5"},"Profiles":{"profileRoots":["D:\\Users"]}}', $utf8)
            $result = Test-KNATConfiguration -Path $caseUser
            $result.IsValid | Should Be $true

            [IO.File]::WriteAllText($caseUser, '{"ActiveDirectory":{"domainProfiles":{"name":"Corp","domain":"corp.example.mil","searchBase":"DC=corp,DC=example,DC=mil","enabled":true}}}', $utf8)
            (Test-KNATConfiguration -Path $caseUser).IsValid | Should Be $true
        }
    }

    Context 'Active Directory domain profiles' {
        BeforeEach {
            $script:caseRoot = Join-Path -Path $TestDrive -ChildPath ('profile-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $script:caseRoot -ItemType Directory -Force
            $script:caseUser = Join-Path -Path $script:caseRoot -ChildPath 'knat.user.json'
            $script:caseLast = Join-Path -Path $script:caseRoot -ChildPath 'knat.last-valid.json'
            $script:utf8 = New-Object Text.UTF8Encoding($false)
        }

        It 'accepts a profile with only the four required keys' {
            [IO.File]::WriteAllText($caseUser, '{"ActiveDirectory":{"defaultDomainProfile":"Corp","domainProfiles":[{"name":"Corp","domain":"corp.example.mil","searchBase":"DC=corp,DC=example,DC=mil","enabled":true}]}}', $utf8)
            $validation = Test-KNATConfiguration -Path $caseUser -WarningVariable profileWarnings -WarningAction SilentlyContinue
            $validation.IsValid | Should Be $true
            @($profileWarnings).Count | Should Be 0
            $result = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast -DoNotUpdateLastValid
            $result.Source | Should Be 'UserOverride'
            @($result.Warnings).Count | Should Be 0
        }

        It 'accepts an empty preferredProvider, which means the default provider' {
            [IO.File]::WriteAllText($caseUser, '{"ActiveDirectory":{"domainProfiles":[{"name":"Corp","domain":"corp.example.mil","server":"","searchBase":"DC=corp,DC=example,DC=mil","enabled":true,"preferredProvider":""}]}}', $utf8)
            (Test-KNATConfiguration -Path $caseUser).IsValid | Should Be $true
            [IO.File]::WriteAllText($caseUser, '{"ActiveDirectory":{"domainProfiles":[{"name":"Corp","domain":"corp.example.mil","searchBase":"DC=corp,DC=example,DC=mil","enabled":true,"preferredProvider":"Ldap"}]}}', $utf8)
            (@((Test-KNATConfiguration -Path $caseUser).Errors) -join ' ') | Should Match 'unsupported preferredProvider'
        }

        It 'lists each missing required property instead of throwing' {
            [IO.File]::WriteAllText($caseUser, '{"ActiveDirectory":{"domainProfiles":[{}]}}', $utf8)
            $result = Test-KNATConfiguration -Path $caseUser
            $result.IsValid | Should Be $false
            $errorText = @($result.Errors) -join ' '
            foreach ($name in @('name', 'domain', 'searchBase', 'enabled')) {
                $errorText | Should Match ("missing required property '{0}'" -f $name)
            }
            $errorText | Should Not Match 'cannot be found on this object'

            [IO.File]::WriteAllText($caseUser, '{"ActiveDirectory":{"domainProfiles":[{"name":"Corp","searchBase":"DC=corp,DC=example,DC=mil","enabled":true}]}}', $utf8)
            $result = Test-KNATConfiguration -Path $caseUser
            @($result.Errors) -join ' ' | Should Be "Active Directory profile is missing required property 'domain'."
        }

        It 'reports an unknown profile key as a warning and keeps the file valid' {
            [IO.File]::WriteAllText($caseUser, '{"ActiveDirectory":{"domainProfiles":[{"name":"Corp","domain":"corp.example.mil","sever":"dc01.corp.example.mil","searchBase":"DC=corp,DC=example,DC=mil","enabled":true}]}}', $utf8)
            $validation = Test-KNATConfiguration -Path $caseUser -WarningVariable profileWarnings -WarningAction SilentlyContinue
            $validation.IsValid | Should Be $true
            (@($profileWarnings) -join ' ') | Should Match "unknown property 'sever'"
            $result = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast -DoNotUpdateLastValid
            $result.Source | Should Be 'UserOverride'
            (@($result.Warnings) -join ' ') | Should Match "unknown property 'sever'"
        }

        It 'warns about a server value with a backslash, slash or whitespace and keeps the file valid' {
            foreach ($serverValue in @(('dc01' + [char]92 + 'share'), 'dc01/share', 'dc01 x')) {
                $userData = @{
                    ActiveDirectory = @{
                        domainProfiles = @(
                            @{ name = 'Corp'; domain = 'corp.example.mil'; server = $serverValue; searchBase = 'DC=corp,DC=example,DC=mil'; enabled = $true }
                        )
                    }
                }
                [IO.File]::WriteAllText($caseUser, (ConvertTo-Json -InputObject $userData -Depth 6), $utf8)
                $serverWarnings = $null
                $validation = Test-KNATConfiguration -Path $caseUser -WarningVariable serverWarnings -WarningAction SilentlyContinue
                $validation.IsValid | Should Be $true
                (@($serverWarnings) -join ' ') | Should Match 'server should be empty or a host name'
            }
        }

        It 'does not warn about a plain host name server' {
            [IO.File]::WriteAllText($caseUser, '{"ActiveDirectory":{"domainProfiles":[{"name":"Corp","domain":"corp.example.mil","server":"dc01.corp.example.mil","searchBase":"DC=corp,DC=example,DC=mil","enabled":true}]}}', $utf8)
            $serverWarnings = $null
            $validation = Test-KNATConfiguration -Path $caseUser -WarningVariable serverWarnings -WarningAction SilentlyContinue
            $validation.IsValid | Should Be $true
            @($serverWarnings).Count | Should Be 0
        }
    }

    Context 'DRA gates when the user configuration is invalid' {
        BeforeEach {
            $script:caseRoot = Join-Path -Path $TestDrive -ChildPath ('gates-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $script:caseRoot -ItemType Directory -Force
            $script:caseUser = Join-Path -Path $script:caseRoot -ChildPath 'knat.user.json'
            $script:caseLast = Join-Path -Path $script:caseRoot -ChildPath 'knat.last-valid.json'
            $script:utf8 = New-Object Text.UTF8Encoding($false)
        }

        It 'keeps the shipped DRA gate values instead of the open last-valid gates' {
            [IO.File]::WriteAllText($caseUser, '{"DRA":{"enabled":true,"allowInstallPrompt":true,"allowGroupMove":true,"defaultDomain":"corp.example.mil"}}', $utf8)
            $open = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
            $open.Source | Should Be 'UserOverride'
            $open.EffectiveConfiguration.DRA.allowGroupMove | Should Be $true

            foreach ($content in @('{"DRA":{"allowGroupMove":"false"}}', '{"DRA":{"allowGroupMoves":false}}', '{"DRA":{"allowGroupMove":false},"Logging":{"retentionDays":0}}', '{"DRA":{')) {
                [IO.File]::WriteAllText($caseUser, $content, $utf8)
                $result = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
                $result.Source | Should Be 'LastValid'
                $result.IsFallback | Should Be $true
                $result.EffectiveConfiguration.DRA.enabled | Should Be $false
                $result.EffectiveConfiguration.DRA.allowInstallPrompt | Should Be $false
                $result.EffectiveConfiguration.DRA.allowGroupMove | Should Be $false
                $result.EffectiveConfiguration.DRA.defaultDomain | Should Be 'corp.example.mil'
                (@($result.Warnings) -join ' ') | Should Match 'shipped values'
            }
        }

        It 'adds no gate warning when the last-valid copy leaves the gates closed' {
            [IO.File]::WriteAllText($caseUser, '{"Logging":{"retentionDays":30}}', $utf8)
            $null = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
            [IO.File]::WriteAllText($caseUser, '{"Logging":{"retentionDays":0}}', $utf8)
            $result = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
            $result.Source | Should Be 'LastValid'
            $result.EffectiveConfiguration.Logging.retentionDays | Should Be 30
            (@($result.Warnings) -join ' ') | Should Not Match 'shipped values'
        }
    }

    Context 'Parse errors do not repeat the file content' {
        BeforeEach {
            $script:caseRoot = Join-Path -Path $TestDrive -ChildPath ('parse-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $script:caseRoot -ItemType Directory -Force
            $script:caseUser = Join-Path -Path $script:caseRoot -ChildPath 'knat.user.json'
            $script:caseLast = Join-Path -Path $script:caseRoot -ChildPath 'knat.last-valid.json'
            $script:utf8 = New-Object Text.UTF8Encoding($false)
        }

        It 'keeps a malformed file out of warnings, the diagnostic snapshot and validation errors' {
            $malformed = @(
                "{`r`n  `"DRA`": { `"restServer`": `"leak-marker.example.mil`" `"hostServer`": `"x`" }`r`n}",
                '{"ActiveDirectory":{"domainProfiles":[{"name":"Corp","domain":"leak-marker.example.mil","searchBase":"OU=leak-marker,DC=corp,DC=example,DC=mil","enabled":true}]}}}',
                '{"DRA":{"restServer":leak-marker.example.mil}}'
            )
            foreach ($content in $malformed) {
                [IO.File]::WriteAllText($caseUser, $content, $utf8)
                $result = Get-KNATConfiguration -UserConfigurationPath $caseUser -LastValidConfigurationPath $caseLast
                $result.Source | Should Be 'ShippedDefault'
                $result.IsFallback | Should Be $true
                (@($result.Warnings) -join ' ') | Should Match 'Failed to parse JSON configuration file'
                (@($result.Warnings) -join ' ') | Should Not Match 'leak-marker'
                (Get-KNATDiagnosticSnapshot -Configuration $result | ConvertTo-Json -Depth 16) | Should Not Match 'leak-marker'
                (@((Test-KNATConfiguration -Path $caseUser).Errors) -join ' ') | Should Not Match 'leak-marker'
            }
        }

        It 'keeps the parser reason and position' {
            $module = Get-Module -Name KNAT
            $content = "{`n  `"a`": 1`n  `"b`": 2`n}"
            $message = "Invalid object passed in, ':' or '}' expected. (13): $content"
            $detail = & $module { param($Message, $Content) ConvertTo-KNATSafeJsonErrorDetail -Message $Message -Content $Content } $message $content
            if ($PSVersionTable.ContainsKey('PSEdition') -and $PSVersionTable.PSEdition -eq 'Core') {
                $detail | Should BeExactly $message
            }
            else {
                $detail | Should BeExactly "Invalid object passed in, ':' or '}' expected. Near line 3, column 3."
                $other = & $module { ConvertTo-KNATSafeJsonErrorDetail -Message 'Invalid JSON primitive: leak-marker.example.mil.' -Content '{"a":leak-marker.example.mil}' }
                $other | Should Not Match 'leak-marker'
            }
        }
    }

    Context 'Relative configuration paths' {
        It 'resolves relative paths against the PowerShell location, not the process directory' {
            $locationRoot = Join-Path -Path $TestDrive -ChildPath ('location-' + [guid]::NewGuid().ToString('N'))
            $processRoot = Join-Path -Path $TestDrive -ChildPath ('process-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $locationRoot -ItemType Directory -Force
            $null = New-Item -Path $processRoot -ItemType Directory -Force
            $utf8 = New-Object Text.UTF8Encoding($false)
            [IO.File]::WriteAllText((Join-Path -Path $locationRoot -ChildPath 'knat.user.json'), '{"Logging":{"retentionDays":30}}', $utf8)
            [IO.File]::WriteAllText((Join-Path -Path $processRoot -ChildPath 'knat.user.json'), '{"Logging":{"retentionDays":0}}', $utf8)

            $savedDirectory = [Environment]::CurrentDirectory
            Push-Location -LiteralPath $locationRoot
            try {
                [Environment]::CurrentDirectory = $processRoot
                $result = Get-KNATConfiguration -UserConfigurationPath 'knat.user.json'
                $result.Source | Should Be 'UserOverride'
                $result.EffectiveConfiguration.Logging.retentionDays | Should Be 30
                $result.UserConfigurationPath | Should Be (Join-Path -Path $locationRoot -ChildPath 'knat.user.json')
                $result.LastValidConfigurationPath | Should Be (Join-Path -Path $locationRoot -ChildPath 'knat.last-valid.json')
                (Test-Path -LiteralPath (Join-Path -Path $locationRoot -ChildPath 'knat.last-valid.json') -PathType Leaf) | Should Be $true

                $validation = Test-KNATConfiguration -Path '.\knat.user.json'
                $validation.IsValid | Should Be $true
                $validation.Path | Should Be '.\knat.user.json'
            }
            finally {
                [Environment]::CurrentDirectory = $savedDirectory
                Pop-Location
            }
            @(Get-ChildItem -LiteralPath $processRoot -Force -File | Where-Object { $_.Name -ne 'knat.user.json' }).Count | Should Be 0
        }
    }

    Context 'Shared JSON file access' {
        It 'reads a JSON file that a writer still has open' {
            $path = Join-Path -Path $TestDrive -ChildPath ('open-' + [guid]::NewGuid().ToString('N') + '.json')
            [IO.File]::WriteAllText($path, '{"Value":7}', (New-Object Text.UTF8Encoding($false)))
            $writer = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Read)
            try {
                $record = & (Get-Module -Name KNAT) { param($Path) Read-KNATJsonFile -Path $Path } $path
                $record.Value | Should Be 7
            }
            finally {
                $writer.Dispose()
            }
        }

        It 'still reports a missing JSON file as not found' {
            $path = Join-Path -Path $TestDrive -ChildPath 'missing-file.json'
            { & (Get-Module -Name KNAT) { param($Path) Read-KNATJsonFile -Path $Path } $path } |
                Should Throw 'JSON configuration file was not found'
        }

        It 'replaces a JSON file after a reader without delete sharing lets go' {
            $path = Join-Path -Path $TestDrive -ChildPath ('held-' + [guid]::NewGuid().ToString('N') + '.json')
            $module = Get-Module -Name KNAT
            & $module { param($Path) Write-KNATJsonFile -Path $Path -InputObject ([ordered]@{ Value = 1 }) } $path
            $holder = [powershell]::Create()
            try {
                $null = $holder.AddScript({
                        param($HeldPath)
                        $handle = [IO.File]::Open($HeldPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
                        Start-Sleep -Milliseconds 500
                        $handle.Dispose()
                    }).AddArgument($path)
                $async = $holder.BeginInvoke()
                $deadline = [DateTime]::UtcNow.AddSeconds(5)
                while ([DateTime]::UtcNow -lt $deadline) {
                    # Opening for writing fails once the holder has the file open.
                    try { [IO.File]::Open($path, 'Open', 'ReadWrite', 'ReadWrite').Dispose() } catch { break }
                    Start-Sleep -Milliseconds 20
                }
                & $module { param($Path) Write-KNATJsonFile -Path $Path -InputObject ([ordered]@{ Value = 2 }) } $path
                $holder.EndInvoke($async)
            }
            finally {
                $holder.Dispose()
            }
            (& $module { param($Path) Read-KNATJsonFile -Path $Path } $path).Value | Should Be 2
            @(Get-ChildItem -LiteralPath $TestDrive -Force -File | Where-Object { $_.Name -like '.*.tmp' -or $_.Name -like '.*.bak' }).Count | Should Be 0
        }
    }
}
