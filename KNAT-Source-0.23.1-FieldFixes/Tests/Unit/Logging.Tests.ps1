#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT logging services' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:LoggingTestRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-Pester-Logging-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:LoggingTestRoot -ItemType Directory -Force
        $script:LoggingTestPath = Join-Path -Path $script:LoggingTestRoot -ChildPath 'test.jsonl'
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $script:LoggingTestRoot) {
            Remove-Item -LiteralPath $script:LoggingTestRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'redacts sensitive fields and writes valid JSON Lines' {
        $module = Get-Module -Name KNAT
        $state = & $module {
            param($Path)
            $event = New-KNATLogEvent -EventType 'FunctionStarted' -Data @{ Password = 'hidden'; Value = 7 }
            $write = Write-KNATLogEvent -Event $event -Path $Path -AllowTemporaryFallback $false
            [pscustomobject]@{ Event = $event; Write = $write }
        } $script:LoggingTestPath

        $state.Event.Data.Password | Should Be '[REDACTED]'
        $state.Write.FallbackUsed | Should Be $false
        (Get-Content -LiteralPath $script:LoggingTestPath | ConvertFrom-Json).Data.Password | Should Be '[REDACTED]'
    }

    It 'returns a bounded tail of events' {
        $module = Get-Module -Name KNAT
        & $module {
            param($Path)
            $event = New-KNATLogEvent -EventType 'FunctionCompleted'
            $null = Write-KNATLogEvent -Event $event -Path $Path -AllowTemporaryFallback $false
        } $script:LoggingTestPath

        $events = @(Get-KNATLog -Path $script:LoggingTestPath -Tail 1)
        $events.Count | Should Be 1
        $events[0].EventType | Should Be 'FunctionCompleted'
    }

    Context 'Damaged log lines' {
        BeforeEach {
            $script:damagedPath = Join-Path -Path $script:LoggingTestRoot -ChildPath ('damaged-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            $script:utf8 = New-Object Text.UTF8Encoding($false)
        }

        It 'skips a damaged line with a warning, returns the valid events, and releases the file' {
            $lines = @(
                '{"SchemaVersion":"1.0","Timestamp":"2026-12-09T09:00:00.0000000-07:00","EventType":"ApplicationStarted"}',
                '{"SchemaVersion":"1.0","EventType":"Applic',
                ([string][char]0 * 8),
                '[1,2]',
                '{"SchemaVersion":"1.0","Timestamp":"2026-12-09T09:01:00.0000000-07:00","EventType":"ApplicationClosed"}'
            )
            [IO.File]::WriteAllText($damagedPath, (($lines -join "`r`n") + "`r`n"), $utf8)

            $events = @(Get-KNATLog -Path $damagedPath -WarningVariable logWarnings -WarningAction SilentlyContinue)
            $events.Count | Should Be 2
            $events[0].EventType | Should Be 'ApplicationStarted'
            $events[1].EventType | Should Be 'ApplicationClosed'
            @($logWarnings).Count | Should Be 1
            (@($logWarnings) -join ' ') | Should Match 'Skipped 3 line\(s\)'
            (@($logWarnings) -join ' ') | Should Match 'first at line 2'
            (@($logWarnings) -join ' ') | Should Not Match 'Applic"'

            # No garbage collection: the reader must already have closed the file.
            { [IO.File]::AppendAllText($damagedPath, "x`r`n") } | Should Not Throw
        }

        It 'filters by event type when a line has no EventType' {
            $lines = @(
                '{"SchemaVersion":"1.0","Message":"no event type"}',
                '{"SchemaVersion":"1.0","EventType":"ConfigurationLoaded"}'
            )
            [IO.File]::WriteAllText($damagedPath, (($lines -join "`r`n") + "`r`n"), $utf8)
            $events = @(Get-KNATLog -Path $damagedPath -EventType 'ConfigurationLoaded')
            $events.Count | Should Be 1
            $events[0].EventType | Should Be 'ConfigurationLoaded'
            @(Get-KNATLog -Path $damagedPath).Count | Should Be 2
        }

        It 'reads a log while a writer has it open' {
            [IO.File]::WriteAllText($damagedPath, ('{"SchemaVersion":"1.0","EventType":"ApplicationStarted"}' + "`r`n"), $utf8)
            $writer = [IO.File]::Open($damagedPath, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::Read)
            try {
                $events = @(Get-KNATLog -Path $damagedPath -WarningAction Stop)
                $events.Count | Should Be 1
            }
            finally {
                $writer.Dispose()
            }
        }
    }

    Context 'Timestamps' {
        It 'writes ISO 8601 timestamps with an offset in every PowerShell edition' {
            $path = Join-Path -Path $script:LoggingTestRoot -ChildPath ('iso-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            $when = New-Object DateTimeOffset(2026, 12, 9, 9, 0, 0, ([TimeSpan]::FromHours(-7)))
            $module = Get-Module -Name KNAT
            & $module {
                param($Path, $When)
                $event = New-KNATLogEvent -EventType 'FunctionCompleted' -Timestamp $When -Data @{ When = $When; Utc = [datetime]::SpecifyKind([datetime]'2026-12-09T16:00:00', [DateTimeKind]::Utc) }
                $null = Write-KNATLogEvent -Event $event -Path $Path -AllowTemporaryFallback $false
            } $path $when

            $raw = [IO.File]::ReadAllText($path)
            $raw.Contains('"Timestamp":"2026-12-09T09:00:00.0000000-07:00"') | Should Be $true
            $raw.Contains('"When":"2026-12-09T09:00:00.0000000-07:00"') | Should Be $true
            $raw.Contains('"Utc":"2026-12-09T16:00:00.0000000Z"') | Should Be $true
            $raw.Contains('\/Date(') | Should Be $false
        }

        It 'returns every timestamp as local time, including lines written by Windows PowerShell 5.1' {
            $path = Join-Path -Path $script:LoggingTestRoot -ChildPath ('legacy-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            $lines = @(
                '{"SchemaVersion":"1.0","Timestamp":"\/Date(1796832000000)\/","EventType":"FunctionStarted"}',
                '{"SchemaVersion":"1.0","Timestamp":"2026-12-09T10:00:00.0000000-07:00","EventType":"FunctionCompleted"}',
                '{"SchemaVersion":"1.0","EventType":"ApplicationClosed"}'
            )
            [IO.File]::WriteAllText($path, (($lines -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding($false)))

            $events = @(Get-KNATLog -Path $path)
            $events.Count | Should Be 3
            $expectedUtc = @(
                (New-Object DateTime(2026, 12, 9, 16, 0, 0, [DateTimeKind]::Utc)),
                (New-Object DateTime(2026, 12, 9, 17, 0, 0, [DateTimeKind]::Utc))
            )
            for ($index = 0; $index -lt 2; $index++) {
                ($events[$index].Timestamp -is [datetime]) | Should Be $true
                $events[$index].Timestamp.Kind | Should Be ([DateTimeKind]::Local)
                $events[$index].Timestamp.ToUniversalTime() | Should Be $expectedUtc[$index]
            }
            ($null -eq $events[2].PSObject.Properties['Timestamp']) | Should Be $true
        }
    }

    Context 'Sensitive field names' {
        It 'keeps ordinary field names that only contain a short sensitive word' {
            $module = Get-Module -Name KNAT
            foreach ($name in @('DesktopInteract', 'mappingMode', 'SleepInProgress', 'Ping', 'PingSucceeded', 'Shipping', 'Grouping', 'Stopping', 'Typing', 'Mapping', 'Spinner', 'Opinion', 'Opinions', 'PingResults', 'SpinningUp', 'Pinnacle')) {
                $isSensitive = & $module { param($Name) Test-KNATSensitiveLogName -Name $Name } $name
                "$name=$isSensitive" | Should Be "$name=False"
            }
        }

        It 'still redacts passwords, PINs, tokens, secrets, keys and cookies' {
            $module = Get-Module -Name KNAT
            foreach ($name in @('SmartCardPin', 'PIN', 'UserPin', 'userpin', 'pin_code', 'Pins', 'NewPassword', 'adminpassword', 'AccessToken', 'apitoken', 'clientsecret', 'RecoveryKey', 'APIKey', 'Cookies', 'Authorization')) {
                $isSensitive = & $module { param($Name) Test-KNATSensitiveLogName -Name $Name } $name
                "$name=$isSensitive" | Should Be "$name=True"
            }
        }

        It 'redacts plural and all-caps PIN names' {
            $module = Get-Module -Name KNAT
            foreach ($name in @('PINs', 'UserPINs', 'DevicePINs', 'userpins', 'pins', 'pin', 'Pin', 'PINS', 'user_pins', 'UserPINsList', 'PINsByDevice', 'PinsList', 'PINSetting', 'NewPinValue')) {
                $isSensitive = & $module { param($Name) Test-KNATSensitiveLogName -Name $Name } $name
                "$name=$isSensitive" | Should Be "$name=True"
            }
        }

        It 'redacts plural PIN values in logged data' {
            $module = Get-Module -Name KNAT
            $safe = & $module {
                Protect-KNATLogData -InputObject ([ordered]@{
                        UserPINs = '1234'
                        Record   = [pscustomobject]@{ DevicePINs = '5678'; Ping = 'ok' }
                    })
            }
            $safe['UserPINs'] | Should Be '[REDACTED]'
            $safe['Record'].DevicePINs | Should Be '[REDACTED]'
            $safe['Record'].Ping | Should Be 'ok'
        }

        It 'keeps DesktopInteract in a persisted service result' {
            $operationRoot = Join-Path -Path $script:LoggingTestRoot -ChildPath ('operations-' + [guid]::NewGuid().ToString('N'))
            $operationId = [guid]::NewGuid()
            $module = Get-Module -Name KNAT
            & $module {
                param($Root, $Id)
                $data = [pscustomobject]@{
                    Services = @([pscustomobject]@{ Name = 'Spooler'; DesktopInteract = $true; Password = 'must-not-appear' })
                }
                $target = New-KNATTargetResult -OperationId $Id -FunctionName 'Get-KNATService' -Target 'PC01' -ReadOnly -Succeeded $true -Status 'Succeeded' -Data $data
                $null = Save-KNATTargetResult -TargetResult $target -OperationRoot $Root
            } $operationRoot $operationId

            $stored = @(Get-KNATOperationResult -OperationId $operationId -OperationRoot $operationRoot)
            $stored.Count | Should Be 1
            $service = @($stored[0].Data.Services)[0]
            $service.DesktopInteract | Should Be $true
            $service.Password | Should Be '[REDACTED]'
        }

        It 'accepts DRA parameter names that only contain a short sensitive word' {
            $module = Get-Module -Name KNAT
            $state = & $module {
                $accepted = New-KNATDRARequestRecord -RequestId ([guid]::NewGuid()) -RequestType 'Other' -TargetObjectType 'User' -TargetIdentity 'user01' -Parameters ([ordered]@{ ShippingAddress = 'Building 1' }) -CreatedBy 'tester'
                $rejected = $null
                try {
                    $null = New-KNATDRARequestRecord -RequestId ([guid]::NewGuid()) -RequestType 'Other' -TargetObjectType 'User' -TargetIdentity 'user01' -Parameters ([ordered]@{ NewPassword = 'x' }) -CreatedBy 'tester'
                }
                catch {
                    $rejected = $_.Exception.Message
                }
                [pscustomobject]@{ Accepted = $accepted.Parameters['ShippingAddress']; Rejected = $rejected }
            }
            $state.Accepted | Should Be 'Building 1'
            $state.Rejected | Should Match "'NewPassword' is sensitive"
        }
    }

    Context 'Log data shapes' {
        It 'keeps the values of wrapped lists and turns other objects into text' {
            $module = Get-Module -Name KNAT
            $safe = & $module {
                Protect-KNATLogData -InputObject ([ordered]@{
                        List    = [psobject]@(1, 2)
                        Version = [psobject][version]'1.2.3'
                        Record  = [pscustomobject]@{ Name = 'a'; Token = 'secret-value' }
                    })
            }
            (@($safe['List']) -join ',') | Should Be '1,2'
            $safe['Version'] | Should Be '1.2.3'
            $safe['Record'].Name | Should Be 'a'
            $safe['Record'].Token | Should Be '[REDACTED]'
        }
    }

    Context 'JSON Lines writer' {
        It 'waits for another writer to release the file and then appends' {
            $path = Join-Path -Path $script:LoggingTestRoot -ChildPath ('locked-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            [IO.File]::WriteAllText($path, '')
            $holder = [powershell]::Create()
            try {
                $null = $holder.AddScript({
                        param($HeldPath)
                        $handle = [IO.File]::Open($HeldPath, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
                        Start-Sleep -Milliseconds 400
                        $handle.Dispose()
                    }).AddArgument($path)
                $async = $holder.BeginInvoke()
                $deadline = [DateTime]::UtcNow.AddSeconds(10)
                while ([DateTime]::UtcNow -lt $deadline) {
                    try { [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite').Dispose() } catch { break }
                    Start-Sleep -Milliseconds 10
                }
                & (Get-Module -Name KNAT) { param($Path) Write-KNATJsonLine -Path $Path -Json '{"a":1}' } $path
                $holder.EndInvoke($async)
            }
            finally {
                $holder.Dispose()
            }
            @([IO.File]::ReadAllLines($path)) | Should Be '{"a":1}'
        }

        It 'fails with the path once its wait time has passed' {
            $path = Join-Path -Path $script:LoggingTestRoot -ChildPath ('stuck-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            [IO.File]::WriteAllText($path, '')
            $handle = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
            try {
                { & (Get-Module -Name KNAT) { param($Path) Write-KNATJsonLine -Path $Path -Json '{"a":1}' -TimeoutMilliseconds 200 } $path } |
                    Should Throw 'Timed out after 200 ms'
            }
            finally {
                $handle.Dispose()
            }
            [IO.File]::ReadAllText($path) | Should Be ''
        }

        It 'starts a new line after a final line that an interrupted append left without a line break' {
            $path = Join-Path -Path $script:LoggingTestRoot -ChildPath ('torn-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            [IO.File]::WriteAllText($path, ('{"a":1}' + "`r`n" + '{"b":'))
            & (Get-Module -Name KNAT) { param($Path) Write-KNATJsonLine -Path $Path -Json '{"c":3}' } $path
            [IO.File]::ReadAllText($path) | Should Be ('{"a":1}' + "`r`n" + '{"b":' + "`r`n" + '{"c":3}' + "`r`n")
        }

        It 'adds no blank line when the file already ends with a line break, and creates a missing file' {
            $path = Join-Path -Path $script:LoggingTestRoot -ChildPath ('whole-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            & (Get-Module -Name KNAT) {
                param($Path)
                Write-KNATJsonLine -Path $Path -Json '{"a":1}'
                Write-KNATJsonLine -Path $Path -Json '{"b":2}'
            } $path
            [IO.File]::ReadAllText($path) | Should Be ('{"a":1}' + "`r`n" + '{"b":2}' + "`r`n")
        }

        It 'still lets a reader that shares the file read while the writer appends' {
            $path = Join-Path -Path $script:LoggingTestRoot -ChildPath ('shared-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            [IO.File]::WriteAllText($path, ('{"a":1}' + "`r`n"))
            $reader = New-Object -TypeName System.IO.FileStream -ArgumentList @($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
            try {
                & (Get-Module -Name KNAT) { param($Path) Write-KNATJsonLine -Path $Path -Json '{"b":2}' -TimeoutMilliseconds 200 } $path
            }
            finally {
                $reader.Dispose()
            }
            @([IO.File]::ReadAllLines($path)).Count | Should Be 2
        }
    }
}
