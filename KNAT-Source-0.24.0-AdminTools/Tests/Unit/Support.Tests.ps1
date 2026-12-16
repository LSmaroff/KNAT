#Requires -Version 5.1

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT diagnostics and support bundles' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:SupportModule = Get-Module -Name KNAT
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # Every configuration in this file is loaded from TestDrive paths: the operator's Documents\KNAT
    # configuration is never read or written.
    $newTestConfiguration = {
        param ([string]$Name)
        $folder = Join-Path -Path $TestDrive -ChildPath ('config-' + $Name)
        Get-KNATConfiguration `
            -UserConfigurationPath (Join-Path -Path $folder -ChildPath 'knat.user.json') `
            -LastValidConfigurationPath (Join-Path -Path $folder -ChildPath 'knat.user.lastvalid.json') `
            -DoNotUpdateLastValid
    }

    It 'returns a typed local diagnostic snapshot without remote activity' {
        $snapshot = Get-KNATDiagnosticSnapshot -Configuration (& $newTestConfiguration 'snapshot')
        $snapshot.PSObject.TypeNames[0] | Should Be 'KNAT.DiagnosticSnapshot'
        $snapshot.NetworkActivityPerformed | Should Be $false
        $snapshot.RemoteActivityPerformed | Should Be $false
        $snapshot.DRA.ModuleDiscoveryPerformed | Should Be $false
        $snapshot.ModuleIntegrity.IsComplete | Should Be $true
        $snapshot.Configuration.Source | Should Be 'ShippedDefault'
        $snapshot.DRA.Enabled | Should Be $false
        $snapshot.DRA.State | Should Be 'Parked'
    }

    It 'ships with DRA parked and installation prompts disabled' {
        $configuration = & $newTestConfiguration 'shipped'
        $configuration.Source | Should Be 'ShippedDefault'
        $configuration.EffectiveConfiguration.DRA.enabled | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowInstallPrompt | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowGroupMove | Should Be $false
    }

    It 'reports DRA as enabled only for the Boolean value true' {
        $configuration = & $newTestConfiguration 'dra-gates'
        foreach ($gateValue in @('true', 'True', 1, 'false')) {
            $configuration.EffectiveConfiguration.DRA.enabled = $gateValue
            $configuration.EffectiveConfiguration.DRA.allowGroupMove = $gateValue
            $snapshot = Get-KNATDiagnosticSnapshot -Configuration $configuration
            $snapshot.DRA.Enabled | Should Be $false
            $snapshot.DRA.GroupMoveEnabled | Should Be $false
            $snapshot.DRA.State | Should Be 'Parked'
        }
        $configuration.EffectiveConfiguration.DRA.enabled = $true
        $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
        $snapshot = Get-KNATDiagnosticSnapshot -Configuration $configuration
        $snapshot.DRA.Enabled | Should Be $true
        $snapshot.DRA.GroupMoveEnabled | Should Be $true
        $snapshot.DRA.State | Should Be 'Configured'
        $snapshot.DRA.ModuleDiscoveryPerformed | Should Be $false
    }

    It 'rejects network URI wildcard and non-ZIP support paths' {
        $state = & $script:SupportModule {
            $rejected = 0
            foreach ($path in @('\\server\share\bundle.zip','https://example.test/bundle.zip','C:\Temp\*.zip','C:\Temp\bundle.json')) {
                try { $null = Resolve-KNATLocalSupportBundlePath -Path $path } catch { $rejected++ }
            }
            $rejected
        }
        $state | Should Be 4
    }

    Context 'local support-bundle paths' {
        $getFreeDriveLetter = {
            foreach ($candidate in @('Q','R','S','T','U','V','W','X','Y','Z','P','O','N','M','L','K','J')) {
                $driveInfo = New-Object -TypeName IO.DriveInfo -ArgumentList ('{0}:\' -f $candidate)
                if ($driveInfo.DriveType -eq [IO.DriveType]::NoRootDirectory -and
                    $null -eq (Get-PSDrive -Name $candidate -ErrorAction SilentlyContinue)) {
                    return $candidate
                }
            }
            return $null
        }

        It 'writes through a session-only drive to the local folder it maps to' {
            $letter = & $getFreeDriveLetter
            $letter | Should Not BeNullOrEmpty
            $mappedRoot = Join-Path -Path $TestDrive -ChildPath 'bundle-mapped-root'
            $null = New-Item -Path $mappedRoot -ItemType Directory -Force
            $configuration = & $newTestConfiguration 'mapped'
            $null = New-PSDrive -Name $letter -PSProvider FileSystem -Root $mappedRoot -Scope Global
            try {
                $artifact = Export-KNATSupportBundle -Path ('{0}:\created\bundle.zip' -f $letter) -Configuration $configuration -CreateDirectory -Confirm:$false
            }
            finally {
                Remove-PSDrive -Name $letter -Scope Global -Force -ErrorAction SilentlyContinue
            }
            $expectedPath = Join-Path -Path $mappedRoot -ChildPath 'created\bundle.zip'
            $artifact.Path | Should Be $expectedPath
            Test-Path -LiteralPath $expectedPath -PathType Leaf | Should Be $true
            @(Get-ChildItem -LiteralPath (Join-Path -Path $mappedRoot -ChildPath 'created') -Force).Count | Should Be 1
        }

        It 'rejects a drive letter that neither Windows nor PowerShell knows' {
            $letter = & $getFreeDriveLetter
            $letter | Should Not BeNullOrEmpty
            $message = $null
            try { $null = & $script:SupportModule { param($Path) Resolve-KNATLocalSupportBundlePath -Path $Path } ('{0}:\created\bundle.zip' -f $letter) }
            catch { $message = $_.Exception.Message }
            $message | Should Match 'could not be validated as local'
        }

        It 'keeps the missing-folder, existing-bundle, and read-only replacement rules' {
            $configuration = & $newTestConfiguration 'rules'
            $folder = Join-Path -Path $TestDrive -ChildPath 'bundle-rules'
            $path = Join-Path -Path $folder -ChildPath 'bundle.zip'
            $message = $null
            try { $null = Export-KNATSupportBundle -Path $path -Configuration $configuration -Confirm:$false }
            catch { $message = $_.Exception.Message }
            $message | Should Match 'support-bundle directory does not exist'
            Test-Path -LiteralPath $folder | Should Be $false

            $null = Export-KNATSupportBundle -Path $path -Configuration $configuration -CreateDirectory -Confirm:$false
            [IO.File]::SetAttributes($path, [IO.FileAttributes]::ReadOnly)
            $message = $null
            try { $null = Export-KNATSupportBundle -Path $path -Configuration $configuration -Confirm:$false }
            catch { $message = $_.Exception.Message }
            $message | Should Match 'already exists'

            $artifact = Export-KNATSupportBundle -Path $path -Configuration $configuration -Force -Confirm:$false
            $artifact.Path | Should Be $path
            (Get-Item -LiteralPath $path).IsReadOnly | Should Be $false
            @(Get-ChildItem -LiteralPath $folder -Force).Count | Should Be 1
        }
    }

    It 'creates a minimal local support ZIP containing diagnostics and a description' {
        $path = Join-Path -Path $TestDrive -ChildPath 'support.zip'
        $artifact = Export-KNATSupportBundle -Path $path -Configuration (& $newTestConfiguration 'minimal') -Confirm:$false
        $artifact.PSObject.TypeNames[0] | Should Be 'KNAT.SupportBundle'
        $artifact.FileCount | Should Be 2
        $artifact.IncludedLogs | Should Be $false
        $artifact.IncludedConfiguration | Should Be $false
        (Test-Path -LiteralPath $path -PathType Leaf) | Should Be $true

        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        $archive = [IO.Compression.ZipFile]::OpenRead($path)
        try { $names = @($archive.Entries | ForEach-Object { $_.FullName }) }
        finally { $archive.Dispose() }
        $names -contains 'diagnostics.json' | Should Be $true
        $names -contains 'README.txt' | Should Be $true
        $names -contains 'logs.json' | Should Be $false
        $names -contains 'configuration.json' | Should Be $false
    }

    It 'keeps support helpers private and exposes only the approved commands' {
        (Get-Command Get-KNATDiagnosticSnapshot -ErrorAction Stop).CommandType | Should Be 'Function'
        (Get-Command Export-KNATSupportBundle -ErrorAction Stop).CommandType | Should Be 'Function'
        foreach ($name in @('Get-KNATFileSha256','Get-KNATModuleIntegrity','Resolve-KNATLocalSupportBundlePath')) {
            ($null -eq (Get-Command -Name $name -ErrorAction SilentlyContinue)) | Should Be $true
        }
    }

    Context 'Bundled application logs' {
        BeforeEach {
            # Both log folders live in TestDrive: the real Documents\KNAT and %TEMP%\KNAT logs are
            # never read or written here. The mocks run inside the module, so they build the same
            # paths from the global $TestDrive.
            $script:bundleCase = Join-Path -Path $TestDrive -ChildPath 'bundle-logs'
            if (Test-Path -LiteralPath $script:bundleCase) {
                Remove-Item -LiteralPath $script:bundleCase -Recurse -Force
            }
            $script:primaryLogRoot = Join-Path -Path $script:bundleCase -ChildPath 'Logs\Application'
            $script:fallbackRoot = Join-Path -Path $script:bundleCase -ChildPath 'Temp\KNAT'
            $null = New-Item -Path $script:primaryLogRoot -ItemType Directory -Force
            $script:configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path -Path $script:bundleCase -ChildPath 'knat.user.json') -LastValidConfigurationPath (Join-Path -Path $script:bundleCase -ChildPath 'knat.user.lastvalid.json') -DoNotUpdateLastValid
            $script:utf8 = New-Object Text.UTF8Encoding($false)
        }

        Mock -ModuleName KNAT Get-KNATLogPath {
            Join-Path -Path $TestDrive -ChildPath 'bundle-logs\Logs\Application\knat-application-20261209.jsonl'
        }
        Mock -ModuleName KNAT Get-KNATTemporaryRoot -ParameterFilter { -not $EnsureExists } -MockWith {
            Join-Path -Path $TestDrive -ChildPath 'bundle-logs\Temp\KNAT'
        }

        It 'writes an empty JSON array when there are no log events' {
            $path = Join-Path -Path $TestDrive -ChildPath 'logs0.zip'
            $artifact = Export-KNATSupportBundle -Path $path -Configuration $configuration -IncludeLogs -Confirm:$false
            $artifact.IncludedLogs | Should Be $true
            $artifact.FileCount | Should Be 3

            Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
            $archive = [IO.Compression.ZipFile]::OpenRead($path)
            try {
                $reader = New-Object IO.StreamReader($archive.GetEntry('logs.json').Open())
                try { $logsJson = $reader.ReadToEnd() } finally { $reader.Dispose() }
                $reader = New-Object IO.StreamReader($archive.GetEntry('README.txt').Open())
                try { $readme = $reader.ReadToEnd() } finally { $reader.Dispose() }
            }
            finally {
                $archive.Dispose()
            }
            # Windows PowerShell 5.1 puts line breaks inside an empty array; both forms are an empty JSON array.
            ($logsJson -replace '\s', '') | Should Be '[]'
            $readme | Should Match 'logs\.json events: 0 '
            $readme | Should Match 'application-log dates: none found'
            Assert-MockCalled Get-KNATLogPath -ModuleName KNAT -Scope It
            Assert-MockCalled Get-KNATTemporaryRoot -ModuleName KNAT -Scope It -ParameterFilter { -not $EnsureExists }
        }

        It 'writes one event as a JSON array' {
            [IO.File]::WriteAllText(
                (Join-Path -Path $primaryLogRoot -ChildPath 'knat-application-20261209.jsonl'),
                ('{"SchemaVersion":"1.0","Timestamp":"2026-12-09T09:00:00.0000000-07:00","EventType":"ApplicationStarted"}' + "`r`n"),
                $utf8
            )
            $path = Join-Path -Path $TestDrive -ChildPath 'logs1.zip'
            $null = Export-KNATSupportBundle -Path $path -Configuration $configuration -IncludeLogs -Confirm:$false

            $archive = [IO.Compression.ZipFile]::OpenRead($path)
            try {
                $reader = New-Object IO.StreamReader($archive.GetEntry('logs.json').Open())
                try { $logsJson = $reader.ReadToEnd() } finally { $reader.Dispose() }
            }
            finally {
                $archive.Dispose()
            }
            $logsJson.TrimStart().Substring(0, 1) | Should Be '['
            $events = @(ConvertFrom-Json -InputObject $logsJson | ForEach-Object { $_ })
            $events.Count | Should Be 1
            $events[0].EventType | Should Be 'ApplicationStarted'
            $events[0].Timestamp.ToString() | Should Not Match 'Date\('
        }

        It 'takes the newest events from earlier days and the fallback log, in time order' {
            $fallbackLogRoot = Join-Path -Path $fallbackRoot -ChildPath 'Logs\Application'
            $null = New-Item -Path $fallbackLogRoot -ItemType Directory -Force
            $event = '{{"SchemaVersion":"1.0","Timestamp":"{0}","EventType":"{1}"}}'
            [IO.File]::WriteAllText((Join-Path -Path $primaryLogRoot -ChildPath 'knat-application-20261206.jsonl'),
                (($event -f '2026-12-06T09:00:00.0000000-07:00', 'Old') + "`r`n"), $utf8)
            [IO.File]::WriteAllText((Join-Path -Path $primaryLogRoot -ChildPath 'knat-application-20261207.jsonl'),
                ((@(($event -f '2026-12-07T09:00:00.0000000-07:00', 'DayOneFirst'), ($event -f '2026-12-07T10:00:00.0000000-07:00', 'DayOneSecond'), '{"SchemaVersion":"1.0","EventType":"Torn') -join "`r`n") + "`r`n"), $utf8)
            [IO.File]::WriteAllText((Join-Path -Path $primaryLogRoot -ChildPath 'knat-application-20261208.jsonl'),
                ((@(($event -f '2026-12-08T09:00:00.0000000-07:00', 'DayTwoPrimaryEarly'), ($event -f '2026-12-08T11:00:00.0000000-07:00', 'DayTwoPrimaryLate')) -join "`r`n") + "`r`n"), $utf8)
            [IO.File]::WriteAllText((Join-Path -Path $fallbackLogRoot -ChildPath 'knat-application-20261208.jsonl'),
                (($event -f '2026-12-08T10:00:00.0000000-07:00', 'DayTwoFallback') + "`r`n"), $utf8)

            $path = Join-Path -Path $TestDrive -ChildPath 'logs-days.zip'
            $null = Export-KNATSupportBundle -Path $path -Configuration $configuration -IncludeLogs -LogTail 4 -Confirm:$false -WarningAction SilentlyContinue

            $archive = [IO.Compression.ZipFile]::OpenRead($path)
            try {
                $reader = New-Object IO.StreamReader($archive.GetEntry('logs.json').Open())
                try { $logsJson = $reader.ReadToEnd() } finally { $reader.Dispose() }
                $reader = New-Object IO.StreamReader($archive.GetEntry('README.txt').Open())
                try { $readme = $reader.ReadToEnd() } finally { $reader.Dispose() }
            }
            finally {
                $archive.Dispose()
            }
            $events = @(ConvertFrom-Json -InputObject $logsJson | ForEach-Object { $_ })
            (@($events | ForEach-Object { $_.EventType }) -join ',') | Should Be 'DayOneSecond,DayTwoPrimaryEarly,DayTwoFallback,DayTwoPrimaryLate'
            $readme | Should Match 'logs\.json events: 4 '
            $readme | Should Match 'application-log dates: 2026-12-07, 2026-12-08'
        }
    }

    Context 'Diagnostic snapshot file' {
        It 'stores GeneratedAt as ISO 8601 text with an offset' {
            $path = Join-Path -Path $TestDrive -ChildPath 'diagnostics-date.zip'
            $configuration = & $newTestConfiguration 'diagnostics-date'
            $null = Export-KNATSupportBundle -Path $path -Configuration $configuration -Confirm:$false

            Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
            $archive = [IO.Compression.ZipFile]::OpenRead($path)
            try {
                $reader = New-Object IO.StreamReader($archive.GetEntry('diagnostics.json').Open())
                try { $diagnosticsJson = $reader.ReadToEnd() } finally { $reader.Dispose() }
            }
            finally {
                $archive.Dispose()
            }
            $diagnosticsJson | Should Match '"GeneratedAt":\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{7}(Z|[+-]\d{2}:\d{2})"'
            $diagnosticsJson | Should Not Match 'Date\('
            $diagnosticsJson | Should Match '"SchemaVersion":\s*"1\.0"'
        }
    }
}

Describe 'KNAT 0.24.0 RSAT status and install (mocked)' {
    BeforeAll {
        $supportManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'Source\KNAT\KNAT.psd1'
        Import-Module $supportManifest -Force
    }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    Mock -ModuleName KNAT Get-KNATWindowsCapability {
        @(
            [pscustomobject]@{ Name = 'Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0'; DisplayName = 'RSAT: AD DS'; State = 'NotPresent' },
            [pscustomobject]@{ Name = 'Rsat.GroupPolicy.Management.Tools~~~~0.0.1.0'; DisplayName = 'RSAT: Group Policy'; State = 'Installed' },
            [pscustomobject]@{ Name = 'Rsat.WSUS.Tools~~~~0.0.1.0'; DisplayName = 'RSAT: WSUS'; State = 'NotPresent' },
            [pscustomobject]@{ Name = 'Language.Basic~~~en-US~0.0.1.0'; DisplayName = 'English'; State = 'Installed' }
        )
    }
    Mock -ModuleName KNAT Add-KNATWindowsCapability { [pscustomobject]@{ RestartNeeded = $false } }
    Mock -ModuleName KNAT Get-KNATIdentityContext { [pscustomobject]@{ IsElevated = $true } }

    It 'lists only RSAT capabilities and marks the recommended ones' {
        $status = @(Get-KNATRsatStatus)
        $status.Count | Should Be 3
        ($status | Where-Object { $_.ShortName -eq 'Rsat.ActiveDirectory.DS-LDS.Tools' }).Recommended | Should Be $true
        ($status | Where-Object { $_.ShortName -eq 'Rsat.WSUS.Tools' }).Recommended | Should Be $false
    }
    It 'installs only the missing recommended tools, with the configured source' {
        $configuration = [pscustomobject]@{ RSAT = [pscustomobject]@{ allowInstall = $true; featureSource = '\\server\fod' } }
        $results = @(Install-KNATRsat -Configuration $configuration -LogPath (Join-Path $TestDrive 'rsat.jsonl') -Confirm:$false)
        $results.Count | Should Be 1
        $results[0].Name | Should BeExactly 'Rsat.ActiveDirectory.DS-LDS.Tools'
        Assert-MockCalled -ModuleName KNAT Add-KNATWindowsCapability -Times 1 -Exactly -ParameterFilter { $Name -eq 'Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0' -and $Source -eq '\\server\fod' }
    }
    It 'refuses when the setting is off or KNAT is not elevated' {
        $off = [pscustomobject]@{ RSAT = [pscustomobject]@{ allowInstall = $false; featureSource = '' } }
        { Install-KNATRsat -Configuration $off -Confirm:$false } | Should Throw 'RSAT.allowInstall'
        Mock -ModuleName KNAT Get-KNATIdentityContext { [pscustomobject]@{ IsElevated = $false } }
        $on = [pscustomobject]@{ RSAT = [pscustomobject]@{ allowInstall = $true; featureSource = '' } }
        { Install-KNATRsat -Configuration $on -Confirm:$false } | Should Throw 'administrator'
        Assert-MockCalled -ModuleName KNAT Add-KNATWindowsCapability -Times 0 -Exactly -Scope It
    }
}
