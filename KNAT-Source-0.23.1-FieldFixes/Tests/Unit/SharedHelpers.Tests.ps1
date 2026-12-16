#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

Describe 'KNAT shared file and CSV helpers' {
    BeforeAll {
        $script:Module = Import-Module -Name $moduleManifest -Force -PassThru
    }

    AfterAll {
        Remove-Module -Name $script:Module.Name -Force -ErrorAction SilentlyContinue
    }

    Context 'CSV cell safety' {
        It 'prefixes text that a spreadsheet would run as a formula' {
            foreach ($text in @('=1+1', '+cmd', '-1+2', '--5', '@SUM(A1:A2)', "`t=1", "`r=1", "`n=1")) {
                $safe = & $script:Module { param($Value) ConvertTo-KNATCsvSafeValue -Value $Value } $text
                $safe | Should BeExactly ("'" + $text)
            }
        }

        It 'leaves numbers written as text and ordinary text unchanged' {
            foreach ($text in @('-5', '+1.5', '-1,234.50', '-', 'Server01', 'a=b', '')) {
                $safe = & $script:Module { param($Value) ConvertTo-KNATCsvSafeValue -Value $Value } $text
                $safe | Should BeExactly $text
            }
        }

        It 'returns values that are not text unchanged' {
            $number = & $script:Module { ConvertTo-KNATCsvSafeValue -Value (-5) }
            $number | Should Be -5
            $number.GetType().FullName | Should Be 'System.Int32'
            $date = [datetime]'2026-12-09T10:00:00'
            (& $script:Module { param($Value) ConvertTo-KNATCsvSafeValue -Value $Value } $date) | Should Be $date
            $nullValue = & $script:Module { ConvertTo-KNATCsvSafeValue -Value $null }
            $null -eq $nullValue | Should Be $true
            (& $script:Module { ConvertTo-KNATCsvSafeValue -Value ([char]'=') }) | Should BeExactly "'="
        }
    }

    Context 'Shared text reads' {
        It 'reads a file while another handle is still writing to it' {
            $path = Join-Path -Path $TestDrive -ChildPath 'open-writer.jsonl'
            [IO.File]::WriteAllText($path, "{`"a`":1}`r`n", (New-Object Text.UTF8Encoding($false)))
            $writer = [IO.File]::Open($path, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::Read)
            try {
                $text = & $script:Module { param($Path) Read-KNATSharedTextFile -Path $Path } $path
                $text | Should BeExactly "{`"a`":1}`r`n"
            }
            finally {
                $writer.Dispose()
            }
        }

        It 'lets a writer append while the file is being read' {
            $path = Join-Path -Path $TestDrive -ChildPath 'reader-open.jsonl'
            [IO.File]::WriteAllText($path, "one`r`n", (New-Object Text.UTF8Encoding($false)))
            $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
            $reader = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
            try {
                [IO.File]::AppendAllText($path, "two`r`n", (New-Object Text.UTF8Encoding($false)))
            }
            finally {
                $reader.Dispose()
            }
            (& $script:Module { param($Path) Read-KNATSharedTextFile -Path $Path } $path) | Should BeExactly "one`r`ntwo`r`n"
        }

        It 'drops a UTF-8 byte-order mark' {
            $path = Join-Path -Path $TestDrive -ChildPath 'bom.json'
            [IO.File]::WriteAllText($path, '{"b":2}', (New-Object Text.UTF8Encoding($true)))
            (& $script:Module { param($Path) Read-KNATSharedTextFile -Path $Path } $path) | Should BeExactly '{"b":2}'
        }

        It 'throws after its retries when the file does not exist' {
            $path = Join-Path -Path $TestDrive -ChildPath 'missing.json'
            { & $script:Module { param($Path) Read-KNATSharedTextFile -Path $Path -MaximumAttempts 2 } $path } |
                Should Throw 'missing.json'
        }
    }
}
