#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT application lifecycle' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:ApplicationTestRoot = Join-Path ([IO.Path]::GetTempPath()) ('KNAT-Pester-App-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:ApplicationTestRoot -ItemType Directory -Force
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $script:ApplicationTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    Context 'command-line session' {
        It 'logs a complete command-line lifecycle' {
            Mock -ModuleName KNAT Get-KNATDataRoot { Join-Path $TestDrive 'operator-data-root' }
            $logPath = Join-Path $script:ApplicationTestRoot 'application.jsonl'
            $session = Start-KNAT -Mode CommandLine -LogPath $logPath `
                -UserConfigurationPath (Join-Path $script:ApplicationTestRoot 'knat.user.json') `
                -LastValidConfigurationPath (Join-Path $script:ApplicationTestRoot 'knat.last-valid.json') `
                -PassThru
            $session.PSObject.TypeNames[0] | Should Be 'KNAT.ApplicationSession'
            $session.ModeState | Should Be 'Ready'
            $eventTypes = @((Get-KNATLog -Path $logPath).EventType)
            ($eventTypes -contains 'ApplicationStarted') | Should Be $true
            ($eventTypes -contains 'ApplicationClosed') | Should Be $true
            Assert-MockCalled -ModuleName KNAT Get-KNATDataRoot -Times 0 -Exactly -Scope It
        }

        It 'writes configuration warnings to the warning stream without changing the session output' {
            Mock -ModuleName KNAT Get-KNATDataRoot { Join-Path $TestDrive 'operator-data-root' }
            $userPath = Join-Path $TestDrive 'warned.user.json'
            [IO.File]::WriteAllText($userPath, '{ "DRA": ')
            $configurationWarnings = $null
            $output = @(Start-KNAT -Mode CommandLine -LogPath (Join-Path $TestDrive 'warned.jsonl') `
                -UserConfigurationPath $userPath `
                -LastValidConfigurationPath (Join-Path $TestDrive 'warned.last-valid.json') `
                -PassThru -WarningVariable configurationWarnings -WarningAction SilentlyContinue)
            $output.Count | Should Be 1
            $output[0].PSObject.TypeNames[0] | Should Be 'KNAT.ApplicationSession'
            $output[0].ModeState | Should Be 'Ready'
            $messages = @($configurationWarnings | ForEach-Object { [string]$_.Message })
            $messages.Count | Should Be 1
            $messages[0] | Should Match '^User configuration was not applied\.'

            $cleanWarnings = $null
            $null = Start-KNAT -Mode CommandLine -LogPath (Join-Path $TestDrive 'clean.jsonl') `
                -UserConfigurationPath (Join-Path $TestDrive 'clean.user.json') `
                -LastValidConfigurationPath (Join-Path $TestDrive 'clean.last-valid.json') `
                -WarningVariable cleanWarnings -WarningAction SilentlyContinue
            @($cleanWarnings).Count | Should Be 0
            Assert-MockCalled -ModuleName KNAT Get-KNATDataRoot -Times 0 -Exactly -Scope It
        }

        It 'leaves configuration warnings to the window when the GUI is shown' {
            Mock -ModuleName KNAT Get-KNATGuiAvailability {
                [pscustomobject]@{ IsAvailable = $true; State = 'Available'; Message = 'Test GUI availability.' }
            }
            Mock -ModuleName KNAT Show-KNATMainWindow { [pscustomobject]@{ ActionCount = 0 } }
            $userPath = Join-Path $TestDrive 'gui-warned.user.json'
            [IO.File]::WriteAllText($userPath, '{ "DRA": ')
            $guiWarnings = $null
            $null = Start-KNAT -Mode Gui -LogPath (Join-Path $TestDrive 'gui-warned.jsonl') `
                -UserConfigurationPath $userPath `
                -LastValidConfigurationPath (Join-Path $TestDrive 'gui-warned.last-valid.json') `
                -WarningVariable guiWarnings -WarningAction SilentlyContinue
            @($guiWarnings).Count | Should Be 0
            Assert-MockCalled -ModuleName KNAT Show-KNATMainWindow -Times 1 -Exactly -Scope It
        }
    }

    Context 'GUI session failure after the window opened' {
        It 'logs a failure inside the GUI session as a GUI session failure and closes the session as Failed' {
            Mock -ModuleName KNAT Get-KNATGuiAvailability {
                [pscustomobject]@{ IsAvailable = $true; State = 'Available'; Message = 'Test GUI availability.' }
            }
            Mock -ModuleName KNAT Show-KNATMainWindow { throw 'Simulated GUI session failure.' }
            $logPath = Join-Path $script:ApplicationTestRoot 'gui-session-failure.jsonl'
            {
                Start-KNAT -Mode Gui -LogPath $logPath `
                    -UserConfigurationPath (Join-Path $script:ApplicationTestRoot 'knat.user.json') `
                    -LastValidConfigurationPath (Join-Path $script:ApplicationTestRoot 'knat.last-valid.json')
            } | Should Throw 'Simulated GUI session failure.'

            $events = @(Get-KNATLog -Path $logPath)
            (@($events | ForEach-Object { [string]$_.EventType }) -join ',') |
                Should BeExactly 'ApplicationStarted,ConfigurationLoaded,FunctionFailed,ApplicationClosed'
            $events[2].Function | Should BeExactly 'Show-KNATMainWindow'
            $events[2].Status | Should BeExactly 'Failed'
            $events[2].Message | Should BeExactly 'The KNAT GUI session failed.'
            $events[2].Data.ErrorMessage | Should BeExactly 'Simulated GUI session failure.'
            $events[3].Status | Should BeExactly 'Failed'
            $events[3].Message | Should BeExactly 'KNAT application session ended after a failure.'
            $events[3].Data.ModeState | Should BeExactly 'Failed'
            $events[3].Data.SelectedMode | Should BeExactly 'Gui'
            ($null -eq $events[3].Data.GuiActionCount) | Should Be $true
            Assert-MockCalled -ModuleName KNAT Show-KNATMainWindow -Times 1 -Exactly -Scope It
        }
    }

    Context 'GUI mode failure before the window opened' {
        It 'still logs a failure before the GUI session as a startup failure' {
            Mock -ModuleName KNAT Get-KNATGuiAvailability {
                [pscustomobject]@{ IsAvailable = $true; State = 'Available'; Message = 'Test GUI availability.' }
            }
            Mock -ModuleName KNAT Show-KNATMainWindow { throw 'The GUI session must not start.' }
            Mock -ModuleName KNAT New-KNATLogEvent -ParameterFilter { $EventType -eq 'ConfigurationLoaded' } {
                throw 'Simulated configuration event failure.'
            }
            $logPath = Join-Path $script:ApplicationTestRoot 'gui-startup-failure.jsonl'
            {
                Start-KNAT -Mode Gui -LogPath $logPath `
                    -UserConfigurationPath (Join-Path $script:ApplicationTestRoot 'knat.user.json') `
                    -LastValidConfigurationPath (Join-Path $script:ApplicationTestRoot 'knat.last-valid.json')
            } | Should Throw 'Simulated configuration event failure.'

            $events = @(Get-KNATLog -Path $logPath)
            (@($events | ForEach-Object { [string]$_.EventType }) -join ',') |
                Should BeExactly 'ApplicationStarted,ApplicationStartupFailed,ApplicationClosed'
            $events[1].Function | Should BeExactly 'Start-KNAT'
            $events[1].Message | Should BeExactly 'KNAT application initialization failed.'
            $events[2].Status | Should BeExactly 'Failed'
            $events[2].Data.ModeState | Should BeExactly 'Failed'
            $events[2].Data.GuiActionCount | Should Be 0
            Assert-MockCalled -ModuleName KNAT Show-KNATMainWindow -Times 0 -Exactly -Scope It
        }
    }

    Context 'GUI session that closes normally' {
        It 'logs a GUI session that closes normally with its action count' {
            Mock -ModuleName KNAT Get-KNATGuiAvailability {
                [pscustomobject]@{ IsAvailable = $true; State = 'Available'; Message = 'Test GUI availability.' }
            }
            Mock -ModuleName KNAT Show-KNATMainWindow { [pscustomobject]@{ ActionCount = 3 } }
            $logPath = Join-Path $script:ApplicationTestRoot 'gui-session-normal.jsonl'
            $session = Start-KNAT -Mode Gui -LogPath $logPath `
                -UserConfigurationPath (Join-Path $script:ApplicationTestRoot 'knat.user.json') `
                -LastValidConfigurationPath (Join-Path $script:ApplicationTestRoot 'knat.last-valid.json') `
                -PassThru
            $session.ModeState | Should BeExactly 'Ready'
            $session.ModeMessage | Should BeExactly 'The KNAT read-only WPF shell closed normally.'

            $events = @(Get-KNATLog -Path $logPath)
            (@($events | ForEach-Object { [string]$_.EventType }) -join ',') |
                Should BeExactly 'ApplicationStarted,ConfigurationLoaded,ApplicationClosed'
            $events[2].Status | Should BeExactly 'Initialized'
            $events[2].Message | Should BeExactly 'KNAT application session completed.'
            $events[2].Data.ModeState | Should BeExactly 'Ready'
            $events[2].Data.GuiActionCount | Should Be 3
            Assert-MockCalled -ModuleName KNAT Show-KNATMainWindow -Times 1 -Exactly -Scope It
        }
    }
}

Describe 'KNAT 0.24.0 module loading' {
    AfterAll {
        $env:KNAT_MODULE_LOAD = $null
        Remove-Module KNAT -Force -ErrorAction SilentlyContinue
    }

    It 'loads the same commands combined and file by file, and keeps every source file to function definitions' {
        $env:KNAT_MODULE_LOAD = $null
        $combined = @((Import-Module $moduleManifest -Force -PassThru).ExportedFunctions.Keys | Sort-Object)
        $env:KNAT_MODULE_LOAD = 'PerFile'
        $perFile = @((Import-Module $moduleManifest -Force -PassThru).ExportedFunctions.Keys | Sort-Object)
        $env:KNAT_MODULE_LOAD = $null
        $combined.Count | Should Be 88
        ($combined -join ',') | Should BeExactly ($perFile -join ',')
        $moduleRoot = Join-Path $sourceRoot 'Source\KNAT'
        foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $moduleRoot 'Private'), (Join-Path $moduleRoot 'Public') -Filter '*.ps1' -File -Recurse)) {
            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
            @($ast.UsingStatements).Count | Should Be 0
            $topLevel = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
            if ($topLevel.Count -gt 0) { throw "$($file.Name) has code outside a function." }
        }
    }
}
