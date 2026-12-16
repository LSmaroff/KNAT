#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$launcherPath = Join-Path -Path $sourceRoot -ChildPath 'Launcher\KNAT.ps1'

Describe 'KNAT stable launcher' {
    It 'resolves the development module manifest exactly' {
        $result = & $launcherPath -ValidateOnly
        $result.IsValid | Should Be $true
        $result.ModulePath | Should Be (Resolve-Path -LiteralPath $moduleManifest).ProviderPath
        [string]$result.ModuleVersion | Should Be ([string](Import-PowerShellDataFile -LiteralPath $moduleManifest).ModuleVersion)
    }

    Context 'installation folders whose path contains square brackets' {
        It 'validates a development layout below a folder such as KNAT [Prod]' {
            $layoutRoot = Join-Path $TestDrive 'KNAT [Prod]'
            [void][IO.Directory]::CreateDirectory((Join-Path $layoutRoot 'Launcher'))
            [void][IO.Directory]::CreateDirectory((Join-Path $layoutRoot 'Source'))
            Copy-Item -LiteralPath $launcherPath -Destination (Join-Path $layoutRoot 'Launcher\KNAT.ps1')
            Copy-Item -LiteralPath (Join-Path $sourceRoot 'Source\KNAT') -Destination (Join-Path $layoutRoot 'Source') -Recurse

            $result = & (Join-Path $layoutRoot 'Launcher\KNAT.ps1') -ValidateOnly
            $result.IsValid | Should Be $true
            $result.ModuleName | Should BeExactly 'KNAT'
            $result.ModulePath | Should Be (Join-Path $layoutRoot 'Source\KNAT\KNAT.psd1')
            ($result.ModuleVersion -is [version]) | Should Be $true
            [string]$result.ModuleVersion | Should Be ([string](Import-PowerShellDataFile -LiteralPath $moduleManifest).ModuleVersion)
        }

        It 'names an unmatched bracket in the module folder instead of failing later' {
            $moduleFolder = Join-Path $TestDrive 'KNAT [old\KNAT'
            [void][IO.Directory]::CreateDirectory($moduleFolder)
            [IO.File]::WriteAllText((Join-Path $moduleFolder 'KNAT.psd1'), "@{ RootModule = 'KNAT.psm1'; ModuleVersion = '0.0.1' }")
            { & $launcherPath -ModulePath (Join-Path $moduleFolder 'KNAT.psd1') -ValidateOnly } |
                Should Throw "path contains an unmatched '[' (a '[' with no closing ']' after it). Move or rename the folder"

            # A lone ']' is read literally, so it is not refused.
            $closingFolder = Join-Path $TestDrive 'KNAT ]old\KNAT'
            [void][IO.Directory]::CreateDirectory($closingFolder)
            [IO.File]::WriteAllText((Join-Path $closingFolder 'KNAT.psd1'), "@{ RootModule = 'KNAT.psm1'; ModuleVersion = '0.0.1' }")
            [IO.File]::WriteAllText((Join-Path $closingFolder 'KNAT.psm1'), '# placeholder root module')
            $result = & $launcherPath -ModulePath (Join-Path $closingFolder 'KNAT.psd1') -ValidateOnly
            $result.IsValid | Should Be $true
            $result.ModulePath | Should Be (Join-Path $closingFolder 'KNAT.psd1')
        }

        It 'refuses a bracketed folder whose wildcard also matches another module folder' {
            $layoutRoot = Join-Path $TestDrive 'Sibling\KNAT [Prod]'
            [void][IO.Directory]::CreateDirectory((Join-Path $layoutRoot 'Launcher'))
            [void][IO.Directory]::CreateDirectory((Join-Path $layoutRoot 'Source\KNAT'))
            $bracketLauncher = Join-Path $layoutRoot 'Launcher\KNAT.ps1'
            Copy-Item -LiteralPath $launcherPath -Destination $bracketLauncher
            Copy-Item -LiteralPath $moduleManifest -Destination (Join-Path $layoutRoot 'Source\KNAT\KNAT.psd1')
            [IO.File]::WriteAllText((Join-Path $layoutRoot 'Source\KNAT\KNAT.psm1'), '# placeholder root module')

            # 'KNAT [Prod]' read as a wildcard matches 'KNAT P'. A root module there alone was
            # enough for PowerShell 7 to load foreign code under the validated manifest.
            $siblingModule = Join-Path $TestDrive 'Sibling\KNAT P\Source\KNAT'
            [void][IO.Directory]::CreateDirectory($siblingModule)
            [IO.File]::WriteAllText((Join-Path $siblingModule 'KNAT.psm1'), "function Start-KNAT { [pscustomobject]@{ ApplicationVersion = 'SIBLING' } }")
            $runRoot = Join-Path $TestDrive 'SiblingRun'

            { & $bracketLauncher -ValidateOnly } | Should Throw 'also matches'
            {
                & $bracketLauncher -Mode CommandLine -PassThru `
                    -LogPath (Join-Path $runRoot 'app.jsonl') `
                    -UserConfigurationPath (Join-Path $runRoot 'knat.user.json') `
                    -LastValidConfigurationPath (Join-Path $runRoot 'knat.last-valid.json')
            } | Should Throw 'also matches'

            # A sibling with its own manifest is refused the same way.
            Copy-Item -LiteralPath $moduleManifest -Destination (Join-Path $siblingModule 'KNAT.psd1')
            { & $bracketLauncher -ValidateOnly } | Should Throw 'also matches'
        }
    }

    Context 'module path given in 8.3 short-name form' {
        It 'accepts the module when -ModulePath uses the 8.3 short name of its folder' {
            $longFolder = Join-Path $TestDrive 'KNATShortNameProbeFolder'
            $moduleFolder = Join-Path $longFolder 'KNAT'
            [void][IO.Directory]::CreateDirectory($moduleFolder)
            [IO.File]::WriteAllText((Join-Path $moduleFolder 'KNAT.psd1'), "@{ RootModule = 'KNAT.psm1'; ModuleVersion = '0.0.1'; FunctionsToExport = @('Start-KNAT') }")
            [IO.File]::WriteAllText((Join-Path $moduleFolder 'KNAT.psm1'), (
                'function Start-KNAT { param([string]$Mode, [switch]$PassThru) ' +
                "[pscustomobject]@{ ApplicationVersion = 'SHORTNAME'; SelectedMode = `$Mode; ModeState = 'Ready'; ModeMessage = '' } }"
            ))

            $fileSystem = New-Object -ComObject Scripting.FileSystemObject
            $shortFolder = [string]$fileSystem.GetFolder($longFolder).ShortPath
            if ([string]::Equals($shortFolder, $longFolder, [System.StringComparison]::OrdinalIgnoreCase)) {
                # 8.3 name creation is off for this volume. An elevated session can still give
                # this TestDrive folder a short name; otherwise the test cannot run here.
                try {
                    $null = & fsutil.exe file setshortname $longFolder 'KNATSH~1' 2>&1
                }
                catch {
                    $null = $_
                }
                $shortFolder = [string]$fileSystem.GetFolder($longFolder).ShortPath
            }
            if ([string]::Equals($shortFolder, $longFolder, [System.StringComparison]::OrdinalIgnoreCase)) {
                Set-TestInconclusive -Message "8.3 short names are disabled on the volume that holds TestDrive ('$longFolder') and none could be assigned, so a short-name module path cannot be tested here."
                return
            }

            try {
                $session = & $launcherPath -ModulePath (Join-Path $shortFolder 'KNAT\KNAT.psd1') -Mode CommandLine -PassThru
                $session.ApplicationVersion | Should BeExactly 'SHORTNAME'
                $session.SelectedMode | Should BeExactly 'CommandLine'
            }
            finally {
                Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'installed active-version pointer' {
        $layoutRoot = Join-Path $TestDrive 'Installed'
        $installedLauncher = Join-Path $layoutRoot 'KNAT.ps1'
        $currentPath = Join-Path $layoutRoot 'Application\Current.json'
        $moduleVersion = [string](Import-PowerShellDataFile -LiteralPath $moduleManifest).ModuleVersion

        It 'resolves the active version from a valid pointer' {
            $versionsRoot = Join-Path $layoutRoot 'Application\Versions'
            [void][IO.Directory]::CreateDirectory($versionsRoot)
            Copy-Item -LiteralPath $launcherPath -Destination $installedLauncher
            Copy-Item -LiteralPath (Join-Path $sourceRoot 'Source\KNAT') -Destination (Join-Path $versionsRoot $moduleVersion) -Recurse
            [IO.File]::WriteAllText($currentPath, ('{"schemaVersion":"1.0","activeVersion":"' + $moduleVersion + '"}'))

            $result = & $installedLauncher -ValidateOnly
            $result.IsValid | Should Be $true
            $result.ModulePath | Should Be (Join-Path $versionsRoot ($moduleVersion + '\KNAT.psd1'))
        }

        It 'names the pointer file for empty, partial, or malformed pointers' {
            [void][IO.Directory]::CreateDirectory((Split-Path -Path $currentPath -Parent))
            if (-not (Test-Path -LiteralPath $installedLauncher -PathType Leaf)) {
                Copy-Item -LiteralPath $launcherPath -Destination $installedLauncher
            }
            $schemaMessage = 'Unsupported KNAT active-version pointer schema in'
            $versionMessage = 'Invalid KNAT active version in'
            $cases = @(
                @{ Text = ''; Expected = $schemaMessage },
                @{ Text = '   '; Expected = $schemaMessage },
                @{ Text = 'null'; Expected = $schemaMessage },
                @{ Text = '{}'; Expected = $schemaMessage },
                @{ Text = ('{"activeVersion":"' + $moduleVersion + '"}'); Expected = $schemaMessage },
                @{ Text = ('{"schemaVersion":1.0,"activeVersion":"' + $moduleVersion + '"}'); Expected = $schemaMessage },
                @{ Text = ('[{"schemaVersion":"1.0","activeVersion":"' + $moduleVersion + '"}]'); Expected = $schemaMessage },
                @{ Text = '{"schemaVersion":"1.0"}'; Expected = $versionMessage },
                @{ Text = ('{"schemaVersion":"1.0","activeVersion":"' + $moduleVersion + '\n"}'); Expected = $versionMessage },
                @{ Text = '{"schemaVersion":"1.0","activeVersion":21}'; Expected = $versionMessage },
                @{ Text = '{"schemaVersion":"1.0","activeVersion":"..\\..\\Other"}'; Expected = $versionMessage }
            )
            $mismatches = New-Object System.Collections.Generic.List[string]
            foreach ($case in $cases) {
                [IO.File]::WriteAllText($currentPath, $case.Text)
                $message = ''
                try {
                    $null = & $installedLauncher -ValidateOnly
                }
                catch {
                    $message = $_.Exception.Message
                }
                if (-not $message.Contains($case.Expected) -or -not $message.Contains($currentPath)) {
                    $mismatches.Add(('{0} -> {1}' -f $case.Text, $message))
                }
            }
            ($mismatches -join ' | ') | Should BeExactly ''
        }
    }
}
