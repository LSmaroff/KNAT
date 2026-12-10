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

    It 'returns a typed local diagnostic snapshot without remote activity' {
        $snapshot = Get-KNATDiagnosticSnapshot
        $snapshot.PSObject.TypeNames[0] | Should Be 'KNAT.DiagnosticSnapshot'
        $snapshot.NetworkActivityPerformed | Should Be $false
        $snapshot.RemoteActivityPerformed | Should Be $false
        $snapshot.DRA.ModuleDiscoveryPerformed | Should Be $false
        $snapshot.ModuleIntegrity.IsComplete | Should Be $true
    }

    It 'ships with DRA parked and installation prompts disabled' {
        $configuration = Get-KNATConfiguration -DoNotUpdateLastValid
        $configuration.EffectiveConfiguration.DRA.enabled | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowInstallPrompt | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowGroupMove | Should Be $false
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

    It 'creates a minimal local support ZIP containing diagnostics and a description' {
        $path = Join-Path -Path $TestDrive -ChildPath 'support.zip'
        $artifact = Export-KNATSupportBundle -Path $path -Confirm:$false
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
}
