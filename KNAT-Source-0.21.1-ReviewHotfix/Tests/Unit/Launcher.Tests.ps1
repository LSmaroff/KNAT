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
}
