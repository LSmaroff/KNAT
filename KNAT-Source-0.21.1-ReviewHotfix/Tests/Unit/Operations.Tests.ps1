#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function New-KNATTestOperationFile {
    # Writes $Count target results and progress events with the real KNAT writers.
    param ([string]$Root, [int]$Count)
    $id = [guid]::NewGuid()
    & (Get-Module KNAT) {
        param($Id, $Root, $Count)
        for ($index = 1; $index -le $Count; $index++) {
            $result = New-KNATTargetResult -OperationId $Id -FunctionName 'Test-Operation' -Target ('HOST{0:D2}' -f $index) -ReadOnly -Succeeded $true -Status 'Succeeded'
            $null = Save-KNATTargetResult -TargetResult $result -OperationRoot $Root
            $progress = New-KNATProgressEvent -OperationId $Id -FunctionName 'Test-Operation' -Status 'Running' -TotalCount $Count -CompletedCount $index -SucceededCount $index
            $null = Save-KNATProgressEvent -ProgressEvent $progress -OperationRoot $Root
        }
    } $id $Root $Count
    return $id
}

function Open-KNATTestAppendHandle {
    # Opens a file for appending the way File.AppendAllText does.
    param ([string]$Path)
    return New-Object -TypeName System.IO.FileStream -ArgumentList @($Path, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write, [System.IO.FileShare]::Read)
}

function Test-KNATTestFileClosed {
    # True when nothing else holds the file open.
    param ([string]$Path)
    try {
        $stream = New-Object -TypeName System.IO.FileStream -ArgumentList @($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        $stream.Dispose()
        return $true
    }
    catch {
        return $false
    }
}

function Find-KNATTestFallBackInstant {
    # Returns a UTC instant just before local clocks go back an hour, or $null when the local time
    # zone has no such change in 2026.
    $start = New-Object -TypeName DateTime -ArgumentList @(2026, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
    for ($step = 0; $step -lt (366 * 48); $step++) {
        $candidate = $start.AddMinutes(30 * $step)
        if ($candidate.AddMinutes(30).ToLocalTime() -lt $candidate.ToLocalTime()) {
            return $candidate
        }
    }
    return $null
}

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

    Context 'Reading files that a run is still writing' {
        It 'reads complete result and progress files without warnings' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 3
            $resultWarnings = $null
            $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
            $historyWarnings = $null
            $history = @(Get-KNATOperationProgress -OperationId $id -OperationRoot $script:OperationRoot -History -WarningVariable historyWarnings -WarningAction SilentlyContinue)

            $results.Count | Should Be 3
            @($resultWarnings).Count | Should Be 0
            (@($results | ForEach-Object { $_.Target }) -join ',') | Should Be 'HOST01,HOST02,HOST03'
            (@(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -Tail 2 | ForEach-Object { $_.Target }) -join ',') | Should Be 'HOST02,HOST03'
            $history.Count | Should Be 3
            @($historyWarnings).Count | Should Be 0
            $history[2].CompletedCount | Should Be 3
        }

        It 'reads while a writer holds the files open and skips the unfinished final line with a warning' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 2
            $directory = Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')
            $partial = [Text.Encoding]::UTF8.GetBytes('{"SchemaVersion":"1.0","OperationId":"')
            $resultsWriter = Open-KNATTestAppendHandle -Path (Join-Path -Path $directory -ChildPath 'results.jsonl')
            $historyWriter = Open-KNATTestAppendHandle -Path (Join-Path -Path $directory -ChildPath 'progress.jsonl')
            try {
                $resultsWriter.Write($partial, 0, $partial.Length)
                $resultsWriter.Flush()
                $historyWriter.Write($partial, 0, $partial.Length)
                $historyWriter.Flush()

                $resultWarnings = $null
                $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
                $historyWarnings = $null
                $history = @(Get-KNATOperationProgress -OperationId $id -OperationRoot $script:OperationRoot -History -WarningVariable historyWarnings -WarningAction SilentlyContinue)
            }
            finally {
                $resultsWriter.Dispose()
                $historyWriter.Dispose()
            }

            $results.Count | Should Be 2
            @($resultWarnings).Count | Should Be 1
            @($resultWarnings)[0].Message | Should Match 'incomplete final target-result record at line 3'
            $history.Count | Should Be 2
            @($historyWarnings).Count | Should Be 1
            @($historyWarnings)[0].Message | Should Match 'incomplete final progress record at line 3'
        }

        It 'returns a final record that is complete but has no line break yet' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 2
            $resultsPath = Join-Path -Path (Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')) -ChildPath 'results.jsonl'
            $lines = @([IO.File]::ReadAllLines($resultsPath))
            [IO.File]::AppendAllText($resultsPath, $lines[0], (New-Object -TypeName Text.UTF8Encoding -ArgumentList $false))

            $resultWarnings = $null
            $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
            $results.Count | Should Be 3
            @($resultWarnings).Count | Should Be 0
        }

        It 'skips a final tail of NUL bytes or null with a warning and keeps every complete record' {
            $tails = @((([string][char]0) * 4096), 'null')
            foreach ($tail in $tails) {
                $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 2
                $directory = Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')
                foreach ($name in @('results.jsonl', 'progress.jsonl')) {
                    [IO.File]::AppendAllText((Join-Path -Path $directory -ChildPath $name), $tail, (New-Object -TypeName Text.UTF8Encoding -ArgumentList $false))
                }

                $resultWarnings = $null
                $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
                $historyWarnings = $null
                $history = @(Get-KNATOperationProgress -OperationId $id -OperationRoot $script:OperationRoot -History -WarningVariable historyWarnings -WarningAction SilentlyContinue)

                $results.Count | Should Be 2
                @($resultWarnings).Count | Should Be 1
                @($resultWarnings)[0].Message | Should Match 'incomplete final target-result record at line 3'
                $history.Count | Should Be 2
                @($historyWarnings).Count | Should Be 1
                @($historyWarnings)[0].Message | Should Match 'incomplete final progress record at line 3'
            }
        }

        It 'skips a complete null or non-object result line with one warning and releases the file' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 1
            $resultsPath = Join-Path -Path (Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')) -ChildPath 'results.jsonl'
            [IO.File]::AppendAllText($resultsPath, "null`r`n42`r`n[1,2]`r`n")

            $resultWarnings = $null
            $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
            $results.Count | Should Be 1
            $results[0].Target | Should Be 'HOST01'
            @($resultWarnings).Count | Should Be 1
            @($resultWarnings)[0].Message | Should Match 'Skipped 3 damaged target-result record\(s\) .* first at line 2\.'
            Test-KNATTestFileClosed -Path $resultsPath | Should Be $true
        }

        It 'skips a complete malformed result line with one warning and releases the file' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 1
            $resultsPath = Join-Path -Path (Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')) -ChildPath 'results.jsonl'
            [IO.File]::AppendAllText($resultsPath, "{ broken`r`n")
            & (Get-Module KNAT) {
                param($Id, $Root)
                $result = New-KNATTargetResult -OperationId $Id -FunctionName 'Test-Operation' -Target 'HOST09' -ReadOnly -Succeeded $true -Status 'Succeeded'
                $null = Save-KNATTargetResult -TargetResult $result -OperationRoot $Root
            } $id $script:OperationRoot

            $resultWarnings = $null
            $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
            (@($results | ForEach-Object { $_.Target }) -join ',') | Should Be 'HOST01,HOST09'
            @($resultWarnings).Count | Should Be 1
            @($resultWarnings)[0].Message | Should Match 'Skipped 1 damaged target-result record\(s\) .* first at line 2\.'
            Test-KNATTestFileClosed -Path $resultsPath | Should Be $true
        }

        It 'skips a complete malformed progress line with one warning and releases the file' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 1
            $historyPath = Join-Path -Path (Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')) -ChildPath 'progress.jsonl'
            [IO.File]::AppendAllText($historyPath, "{ broken`r`n")
            & (Get-Module KNAT) {
                param($Id, $Root)
                $progress = New-KNATProgressEvent -OperationId $Id -FunctionName 'Test-Operation' -Status 'Running' -TotalCount 2 -CompletedCount 2 -SucceededCount 2
                $null = Save-KNATProgressEvent -ProgressEvent $progress -OperationRoot $Root
            } $id $script:OperationRoot

            $historyWarnings = $null
            $history = @(Get-KNATOperationProgress -OperationId $id -OperationRoot $script:OperationRoot -History -WarningVariable historyWarnings -WarningAction SilentlyContinue)
            (@($history | ForEach-Object { $_.CompletedCount }) -join ',') | Should Be '1,2'
            @($historyWarnings).Count | Should Be 1
            @($historyWarnings)[0].Message | Should Match 'Skipped 1 damaged progress record\(s\) .* first at line 2\.'
            Test-KNATTestFileClosed -Path $historyPath | Should Be $true
        }

        It 'does not repeat the content of a malformed line in the warning' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 1
            $resultsPath = Join-Path -Path (Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')) -ChildPath 'results.jsonl'
            [IO.File]::AppendAllText($resultsPath, ('{"Target":"PRIVATEHOST42", broken}' + "`r`n"))

            $resultWarnings = $null
            $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
            $results.Count | Should Be 1
            @($resultWarnings).Count | Should Be 1
            @($resultWarnings)[0].Message | Should Match 'first at line 2'
            @($resultWarnings)[0].Message | Should Not Match 'PRIVATEHOST42'
            Test-KNATTestFileClosed -Path $resultsPath | Should Be $true
        }

        It 'reads every record after a torn write that the next append ended with a line break' {
            # One record, an append cut short (a killed process or a power loss), then one more
            # record written with Write-KNATJsonLine, which ends the torn line first.
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 1
            $directory = Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')
            $encoding = New-Object -TypeName Text.UTF8Encoding -ArgumentList $false
            foreach ($name in @('results.jsonl', 'progress.jsonl')) {
                [IO.File]::AppendAllText((Join-Path -Path $directory -ChildPath $name), '{"SchemaVersion":"1.0","OperationId":"', $encoding)
            }
            & (Get-Module KNAT) {
                param($Id, $Root)
                $result = New-KNATTargetResult -OperationId $Id -FunctionName 'Test-Operation' -Target 'HOST02' -ReadOnly -Succeeded $true -Status 'Succeeded'
                $null = Save-KNATTargetResult -TargetResult $result -OperationRoot $Root
                $progress = New-KNATProgressEvent -OperationId $Id -FunctionName 'Test-Operation' -Status 'Running' -TotalCount 2 -CompletedCount 2 -SucceededCount 2
                $null = Save-KNATProgressEvent -ProgressEvent $progress -OperationRoot $Root
            } $id $script:OperationRoot
            @([IO.File]::ReadAllLines((Join-Path -Path $directory -ChildPath 'results.jsonl'))).Count | Should Be 3

            $resultWarnings = $null
            $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
            $historyWarnings = $null
            $history = @(Get-KNATOperationProgress -OperationId $id -OperationRoot $script:OperationRoot -History -WarningVariable historyWarnings -WarningAction SilentlyContinue)

            (@($results | ForEach-Object { $_.Target }) -join ',') | Should Be 'HOST01,HOST02'
            @($resultWarnings).Count | Should Be 1
            @($resultWarnings)[0].Message | Should Match 'Skipped 1 damaged target-result record\(s\) .* first at line 2\.'
            (@($history | ForEach-Object { $_.CompletedCount }) -join ',') | Should Be '1,2'
            @($historyWarnings).Count | Should Be 1
            @($historyWarnings)[0].Message | Should Match 'Skipped 1 damaged progress record\(s\) .* first at line 2\.'
        }

        It 'reports damaged lines and an incomplete final line in one warning' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 2
            $resultsPath = Join-Path -Path (Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')) -ChildPath 'results.jsonl'
            $lines = @([IO.File]::ReadAllLines($resultsPath))
            $text = "{ broken`r`n" + $lines[0] + "`r`n`r`n{ broken again`r`n" + '{"Target":"HOST'
            [IO.File]::AppendAllText($resultsPath, $text, (New-Object -TypeName Text.UTF8Encoding -ArgumentList $false))

            $resultWarnings = $null
            $results = @(Get-KNATOperationResult -OperationId $id -OperationRoot $script:OperationRoot -WarningVariable resultWarnings -WarningAction SilentlyContinue)
            $results.Count | Should Be 3
            @($resultWarnings).Count | Should Be 1
            @($resultWarnings)[0].Message | Should Match 'Skipped 2 damaged target-result record\(s\) .* first at line 3\.'
            @($resultWarnings)[0].Message | Should Match 'incomplete final target-result record at line 7'
            @($resultWarnings)[0].Message | Should Not Match 'broken'
            Test-KNATTestFileClosed -Path $resultsPath | Should Be $true
        }
    }

    Context 'Explicit result and progress paths' {
        It 'reads a drive-relative path against the PowerShell location, as Test-Path does' {
            $id = New-KNATTestOperationFile -Root $script:OperationRoot -Count 2
            $directory = Join-Path -Path $script:OperationRoot -ChildPath $id.ToString('D')
            & (Get-Module KNAT) {
                param($Id, $Root)
                $progress = New-KNATProgressEvent -OperationId $Id -FunctionName 'Test-Operation' -Status 'Running' -TotalCount 2 -CompletedCount 2 -SucceededCount 2
                $null = Save-KNATProgressEvent -ProgressEvent $progress -OperationRoot $Root
            } $id $script:OperationRoot
            $drive = $directory.Substring(0, 2)
            # The .NET working directory stays where it is: only the PowerShell location moves.
            $processDirectory = [Environment]::CurrentDirectory
            Push-Location -LiteralPath $directory
            try {
                [Environment]::CurrentDirectory = [IO.Path]::GetPathRoot($directory)
                $results = @(Get-KNATOperationResult -Path ($drive + 'results.jsonl'))
                $current = Get-KNATOperationProgress -Path ($drive + 'progress.json')
                $history = @(Get-KNATOperationProgress -Path ($drive + 'progress.jsonl') -History)
            }
            finally {
                [Environment]::CurrentDirectory = $processDirectory
                Pop-Location
            }
            $results.Count | Should Be 2
            $current.CompletedCount | Should Be 2
            $history.Count | Should Be 3
        }

        It 'still rejects a relative path' {
            { Get-KNATOperationResult -Path 'results.jsonl' } | Should Throw 'must be absolute'
            { Get-KNATOperationProgress -Path 'progress.json' } | Should Throw 'must be absolute'
        }
    }

    Context 'Stop-KNATOperation help' {
        It 'describes how a DRA group-move batch handles a stop request' {
            $description = [string](Get-Help -Name Stop-KNATOperation -Full).Description.Text
            ($description -replace '\s+', ' ') | Should Match 'Invoke-KNATDRAGroupMove reads the request between rows: the row being submitted or verified finishes and keeps its outcome, and every later row is recorded as Cancelled and is not submitted\.'
        }
    }

    Context 'Operation list order' {
        It 'lists operations newest first' {
            $root = Join-Path -Path $script:OperationRoot -ChildPath 'order'
            $first = [guid]::NewGuid()
            $second = [guid]::NewGuid()
            $start = [datetime]::Now.AddHours(-2)
            & (Get-Module KNAT) {
                param($Root, $First, $Second, $Start)
                $null = Save-KNATOperationRecord -OperationRoot $Root -Operation (New-KNATOperation -FunctionName 'Test-Operation' -Category Test -ReadOnly -OperationId $First -StartTime $Start -TargetCount 1)
                $null = Save-KNATOperationRecord -OperationRoot $Root -Operation (New-KNATOperation -FunctionName 'Test-Operation' -Category Test -ReadOnly -OperationId $Second -StartTime $Start.AddMinutes(5) -TargetCount 1)
            } $root $first $second $start

            (@(Get-KNATOperation -OperationRoot $root | ForEach-Object { $_.OperationId.ToString() }) -join ',') | Should Be ('{0},{1}' -f $second, $first)
        }

        It 'orders operations by real start time across the hour that repeats when daylight saving time ends' {
            $fallBack = Find-KNATTestFallBackInstant
            if ($null -eq $fallBack) {
                Set-TestInconclusive -Message 'The local time zone has no daylight-saving fall-back in 2026.'
                return
            }
            $root = Join-Path -Path $script:OperationRoot -ChildPath 'dst-order'
            $earlier = [guid]::NewGuid()
            $later = [guid]::NewGuid()
            # The later operation starts 30 real minutes after the earlier one, but its local
            # wall-clock start time is earlier because the clock went back an hour in between.
            $earlierStart = $fallBack.ToLocalTime()
            $laterStart = $fallBack.AddMinutes(30).ToLocalTime()
            ($laterStart -lt $earlierStart) | Should Be $true
            & (Get-Module KNAT) {
                param($Root, $Earlier, $Later, $EarlierStart, $LaterStart)
                $null = Save-KNATOperationRecord -OperationRoot $Root -Operation (New-KNATOperation -FunctionName 'Test-Operation' -Category Test -ReadOnly -OperationId $Earlier -StartTime $EarlierStart -TargetCount 1)
                $null = Save-KNATOperationRecord -OperationRoot $Root -Operation (New-KNATOperation -FunctionName 'Test-Operation' -Category Test -ReadOnly -OperationId $Later -StartTime $LaterStart -TargetCount 1)
            } $root $earlier $later $earlierStart $laterStart

            (@(Get-KNATOperation -OperationRoot $root | ForEach-Object { $_.OperationId.ToString() }) -join ',') | Should Be ('{0},{1}' -f $later, $earlier)
        }
    }
}
