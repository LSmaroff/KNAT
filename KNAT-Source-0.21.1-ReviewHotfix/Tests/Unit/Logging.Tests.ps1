#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT logging services' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:LoggingTestRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-Pester-Logging-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:LoggingTestRoot -ItemType Directory -Force
        $script:LoggingTestPath = Join-Path -Path $script:LoggingTestRoot -ChildPath 'test.jsonl'
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $script:LoggingTestRoot) {
            Remove-Item -LiteralPath $script:LoggingTestRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'redacts sensitive fields and writes valid JSON Lines' {
        $module = Get-Module -Name KNAT
        $state = & $module {
            param($Path)
            $event = New-KNATLogEvent -EventType 'FunctionStarted' -Data @{ Password = 'hidden'; Value = 7 }
            $write = Write-KNATLogEvent -Event $event -Path $Path -AllowTemporaryFallback $false
            [pscustomobject]@{ Event = $event; Write = $write }
        } $script:LoggingTestPath

        $state.Event.Data.Password | Should Be '[REDACTED]'
        $state.Write.FallbackUsed | Should Be $false
        (Get-Content -LiteralPath $script:LoggingTestPath | ConvertFrom-Json).Data.Password | Should Be '[REDACTED]'
    }

    It 'returns a bounded tail of events' {
        $module = Get-Module -Name KNAT
        & $module {
            param($Path)
            $event = New-KNATLogEvent -EventType 'FunctionCompleted'
            $null = Write-KNATLogEvent -Event $event -Path $Path -AllowTemporaryFallback $false
        } $script:LoggingTestPath

        $events = @(Get-KNATLog -Path $script:LoggingTestPath -Tail 1)
        $events.Count | Should Be 1
        $events[0].EventType | Should Be 'FunctionCompleted'
    }
}
