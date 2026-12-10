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

}
