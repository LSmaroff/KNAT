#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$module = Import-Module -Name $moduleManifest -Force -PassThru -ErrorAction Stop

Describe 'KNAT path services' {
    It 'resolves the application root to the loaded module directory' {
        $actual = & $module { Get-KNATApplicationRoot }
        $actual | Should Be $module.ModuleBase
    }

    It 'resolves the data root beneath the current identity Documents folder' {
        $documentsPath = [Environment]::GetFolderPath(
            [Environment+SpecialFolder]::MyDocuments
        )
        $expected = [IO.Path]::GetFullPath(
            (Join-Path -Path $documentsPath -ChildPath 'KNAT')
        )

        $actual = & $module { Get-KNATDataRoot }
        $actual | Should Be $expected
    }

    It 'builds an operation path beneath the KNAT temporary root' {
        $operationId = [guid]::NewGuid()
        $expectedBase = [IO.Path]::GetFullPath(
            (Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath 'KNAT')
        )
        $expected = [IO.Path]::GetFullPath(
            (Join-Path -Path $expectedBase -ChildPath $operationId.ToString('D'))
        )

        $actual = & $module {
            param([guid]$Id)
            Get-KNATTemporaryRoot -OperationId $Id
        } $operationId

        $actual | Should Be $expected
    }

    It 'rejects an explicitly supplied empty operation identifier' {
        $rejected = $false
        try {
            $null = & $module {
                Get-KNATTemporaryRoot -OperationId ([guid]::Empty)
            }
        }
        catch {
            $rejected = $true
        }
        $rejected | Should Be $true
    }
}

Remove-Module -Name $module.Name -Force -ErrorAction SilentlyContinue
