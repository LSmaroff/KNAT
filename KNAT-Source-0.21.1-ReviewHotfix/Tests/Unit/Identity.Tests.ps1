#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
Describe 'KNAT identity context' {
    BeforeAll { Import-Module $moduleManifest -Force }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    Context 'with a test configuration' {
        # The operator's Documents\KNAT folder must never be read or written by a unit test.
        Mock -ModuleName KNAT Get-KNATDataRoot { throw 'The identity unit tests must not use the operator data root.' }

        It 'returns a typed identity context without using the operator data root' {
            $configuration = Get-KNATConfiguration `
                -UserConfigurationPath (Join-Path -Path $TestDrive -ChildPath 'knat.user.json') `
                -LastValidConfigurationPath (Join-Path -Path $TestDrive -ChildPath 'knat.last-valid.json')
            $context = Get-KNATIdentityContext -Configuration $configuration
            $context.PSObject.TypeNames[0] | Should Be 'KNAT.IdentityContext'
            $context.ProcessIdentity | Should Not BeNullOrEmpty
            $context.AssociationState | Should Not BeNullOrEmpty
            $context.MappingMode | Should Be ([string]$configuration.EffectiveConfiguration.Identity.mappingMode)
            Assert-MockCalled Get-KNATDataRoot -ModuleName KNAT -Times 0 -Exactly -Scope It
        }
    }

    Context 'without a configuration' {
        Mock -ModuleName KNAT Get-KNATDataRoot { $TestDrive }

        It 'loads the configuration below the data root, which the test redirects to TestDrive' {
            $context = Get-KNATIdentityContext
            $context.PSObject.TypeNames[0] | Should Be 'KNAT.IdentityContext'
            $context.AssociationState | Should Not BeNullOrEmpty
            Assert-MockCalled Get-KNATDataRoot -ModuleName KNAT -Times 1 -Exactly -Scope It
        }
    }
}
