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

    It 'logs a complete command-line lifecycle' {
        $logPath = Join-Path $script:ApplicationTestRoot 'application.jsonl'
        $session = Start-KNAT -Mode CommandLine -LogPath $logPath -PassThru
        $session.PSObject.TypeNames[0] | Should Be 'KNAT.ApplicationSession'
        $session.ModeState | Should Be 'Ready'
        $eventTypes = @((Get-KNATLog -Path $logPath).EventType)
        ($eventTypes -contains 'ApplicationStarted') | Should Be $true
        ($eventTypes -contains 'ApplicationClosed') | Should Be $true
    }
}
