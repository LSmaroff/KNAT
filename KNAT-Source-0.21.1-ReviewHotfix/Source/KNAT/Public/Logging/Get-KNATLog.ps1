function Get-KNATLog {
    <#
    .SYNOPSIS
        Reads a bounded set of KNAT application-log events.

    .DESCRIPTION
        Reads JSON Lines events from an explicit log file or the KNAT application
        log for a selected date. Results are returned in chronological order.
        Lines that are not valid events, for example a line damaged by an interrupted
        write, are skipped with a warning. Event timestamps are returned as local times.
        This command performs no remote or administrative operations.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [string]$Path,
        [datetime]$Date = [datetime]::Now,

        [ValidateRange(1, 5000)]
        [int]$Tail = 100,

        [AllowNull()][string]$EventType
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        $Path = Get-KNATLogPath -Date $Date
    }
    elseif (-not [IO.Path]::IsPathRooted($Path)) {
        throw "Log path must be absolute: $Path"
    }
    else {
        $Path = Resolve-KNATFileSystemPath -Path $Path
    }

    if (-not [IO.File]::Exists($Path)) {
        return
    }

    # Read with ReadWrite and Delete sharing, so reading never makes a KNAT writer fail, and
    # always close the file, even when a line is invalid or the pipeline is stopped.
    $share = [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
    $stream = $null
    for ($attempt = 1; $null -eq $stream; $attempt++) {
        try {
            $stream = New-Object -TypeName System.IO.FileStream -ArgumentList @(
                $Path,
                [System.IO.FileMode]::Open,
                [System.IO.FileAccess]::Read,
                $share
            )
        }
        catch [System.IO.FileNotFoundException], [System.IO.DirectoryNotFoundException] {
            return
        }
        catch [System.IO.IOException] {
            if ($attempt -ge 5) {
                throw
            }
            Start-Sleep -Milliseconds (50 * $attempt)
        }
    }

    $events = New-Object 'System.Collections.Generic.Queue[object]'
    $lineNumber = 0
    $skippedLineCount = 0
    $firstSkippedLine = 0
    try {
        $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        $reader = New-Object -TypeName System.IO.StreamReader -ArgumentList @($stream, $encoding, $true)
        try {
            while ($null -ne ($line = $reader.ReadLine())) {
                $lineNumber++
                # NUL bytes are what a power loss can leave behind; both PowerShell editions then
                # read the rest of the line the same way, and a line of only NULs counts as damaged.
                $text = $line.Trim([char]0)
                if ([string]::IsNullOrWhiteSpace($text)) {
                    if ($text.Length -ne $line.Length) {
                        $skippedLineCount++
                        if ($firstSkippedLine -eq 0) {
                            $firstSkippedLine = $lineNumber
                        }
                    }
                    continue
                }

                $event = $null
                if ($text.TrimStart().StartsWith('{', [StringComparison]::Ordinal)) {
                    try {
                        $event = ConvertFrom-Json -InputObject $text -ErrorAction Stop
                    }
                    catch {
                        $event = $null
                    }
                }
                if ($event -isnot [System.Management.Automation.PSCustomObject]) {
                    # The parser message is not kept: on Windows PowerShell 5.1 it repeats the line.
                    $skippedLineCount++
                    if ($firstSkippedLine -eq 0) {
                        $firstSkippedLine = $lineNumber
                    }
                    continue
                }

                if (-not [string]::IsNullOrWhiteSpace($EventType)) {
                    $eventTypeProperty = $event.PSObject.Properties['EventType']
                    if ($null -eq $eventTypeProperty -or [string]$eventTypeProperty.Value -ne $EventType) {
                        continue
                    }
                }

                # Windows PowerShell 5.1 wrote "\/Date(ms)\/" (read back as UTC) and PowerShell 7
                # writes ISO 8601 text (read back as text by 5.1), so every timestamp is returned
                # as the same type: a local DateTime.
                $timestampProperty = $event.PSObject.Properties['Timestamp']
                if ($null -ne $timestampProperty) {
                    $timestampValue = $timestampProperty.Value
                    if ($timestampValue -is [datetime]) {
                        $timestampProperty.Value = ([datetimeoffset]$timestampValue).LocalDateTime
                    }
                    elseif ($timestampValue -is [string]) {
                        $parsedTimestamp = [datetimeoffset]::MinValue
                        if ([datetimeoffset]::TryParse(
                                $timestampValue,
                                [System.Globalization.CultureInfo]::InvariantCulture,
                                [System.Globalization.DateTimeStyles]::None,
                                [ref]$parsedTimestamp)) {
                            $timestampProperty.Value = $parsedTimestamp.LocalDateTime
                        }
                    }
                }

                $event.PSObject.TypeNames.Insert(0, 'KNAT.LogEventRecord')
                $events.Enqueue($event)
                while ($events.Count -gt $Tail) {
                    $null = $events.Dequeue()
                }
            }
        }
        finally {
            $reader.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }

    if ($skippedLineCount -gt 0) {
        Write-Warning ("Skipped {0} line(s) in '{1}' that are not valid KNAT log events, first at line {2}. A line can be damaged by an interrupted write, or still be in the middle of being written." -f $skippedLineCount, $Path, $firstSkippedLine)
    }
    return $events.ToArray()
}
