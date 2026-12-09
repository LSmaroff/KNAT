#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT operation history' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:OperationRoot = Join-Path ([IO.Path]::GetTempPath()) ('KNAT-Pester-Ops-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:OperationRoot -ItemType Directory -Force
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $script:OperationRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'round-trips an operation record' {
        $id = [guid]::NewGuid()
        $module = Get-Module KNAT
        & $module {
            param($Id, $Root)
            $operation = New-KNATOperation -FunctionName 'Test-Operation' -Category Test -ReadOnly -OperationId $Id -TargetCount 1
            $null = Save-KNATOperationRecord -Operation $operation -OperationRoot $Root
        } $id $script:OperationRoot

        $result = Get-KNATOperation -OperationRoot $script:OperationRoot -OperationId $id
        $result.OperationId | Should Be $id
        $result.PSObject.TypeNames[0] | Should Be 'KNAT.Operation'
    }
}
