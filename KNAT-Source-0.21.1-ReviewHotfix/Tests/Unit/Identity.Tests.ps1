#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
Describe 'KNAT identity context' {
    BeforeAll { Import-Module $moduleManifest -Force }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }
    It 'returns a typed identity context' {
        $context = Get-KNATIdentityContext
        $context.PSObject.TypeNames[0] | Should Be 'KNAT.IdentityContext'
        $context.ProcessIdentity | Should Not BeNullOrEmpty
        $context.AssociationState | Should Not BeNullOrEmpty
    }
}
