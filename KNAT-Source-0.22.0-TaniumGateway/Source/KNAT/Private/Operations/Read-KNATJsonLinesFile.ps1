function Read-KNATJsonLinesFile {
    <#
    .SYNOPSIS
        Streams the records of a JSON Lines file that a running KNAT operation may still be appending to.

    .DESCRIPTION
        Opens the file with ReadWrite and Delete sharing, so reading never makes another session's
        appends fail, and retries a transient open failure. The file is closed even when the caller
        stops early or fails. Lines are read one at a time, so memory stays bounded for large result
        files, and reading stops at the end of the file as it is when the reader gets there.

        Emits one object per non-blank line with LineNumber, Complete, Terminated and Record. A line
        is a record only when it is a JSON object; Complete is $true and Record holds it. Any other
        line is emitted with Complete $false and no Record, and never throws, so the caller can skip
        it with one warning and still return every readable record:
        - Terminated $true: the line ends with a line break but is not a JSON object (for example
          an append that was cut short by a killed process or a power loss, after which the writer
          ended the line and appended the next record).
        - Terminated $false: the final line has no line break yet, because its append is still in
          progress or was interrupted. It is returned as a record when it is already a whole JSON
          object.
        The line content and the parser message are never emitted, because they can hold target
        names and other record content. RecordName is kept for the callers, which name the records
        in their warnings.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$RecordName,
        [ValidateRange(1, 20)][int]$MaximumAttempts = 5
    )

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
        catch [System.IO.IOException] {
            if ($attempt -ge $MaximumAttempts) {
                throw
            }
            Start-Sleep -Milliseconds (50 * $attempt)
        }
    }

    try {
        $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        $reader = New-Object -TypeName System.IO.StreamReader -ArgumentList @($stream, $encoding, $true)
        try {
            $buffer = New-Object -TypeName 'char[]' -ArgumentList 65536
            $lineText = New-Object -TypeName System.Text.StringBuilder
            $lineNumber = 0
            $count = $reader.Read($buffer, 0, $buffer.Length)
            while ($count -gt 0) {
                $start = 0
                while ($start -lt $count) {
                    $lineEnd = [Array]::IndexOf($buffer, [char]10, $start, $count - $start)
                    if ($lineEnd -lt 0) {
                        $null = $lineText.Append($buffer, $start, $count - $start)
                        break
                    }
                    $null = $lineText.Append($buffer, $start, $lineEnd - $start)
                    $start = $lineEnd + 1
                    $lineNumber++
                    $line = $lineText.ToString().TrimEnd([char]13)
                    $null = $lineText.Clear()
                    if ([string]::IsNullOrWhiteSpace($line)) {
                        continue
                    }
                    # A damaged line is skipped rather than ending the read: the writer ends a torn
                    # line before its next append, so only the damaged line is lost. The parser
                    # message is dropped, because Windows PowerShell 5.1 repeats the line in it.
                    $record = $null
                    try {
                        $record = ConvertFrom-Json -InputObject $line -ErrorAction Stop
                    }
                    catch {
                        $record = $null
                    }
                    # PowerShell 7 parses 'null' and a run of NUL bytes to $null without an error,
                    # and a number, string, or array is valid JSON but not a record.
                    if ($record -is [System.Management.Automation.PSCustomObject]) {
                        [pscustomobject]@{ LineNumber = $lineNumber; Complete = $true; Terminated = $true; Record = $record }
                    }
                    else {
                        [pscustomobject]@{ LineNumber = $lineNumber; Complete = $false; Terminated = $true; Record = $null }
                    }
                }
                $count = $reader.Read($buffer, 0, $buffer.Length)
            }

            # Text after the last line break has no terminator yet: the writer is still appending it,
            # or its append was cut short. It is returned only when it is already a whole record.
            $finalLine = $lineText.ToString().TrimEnd([char]13)
            if (-not [string]::IsNullOrWhiteSpace($finalLine)) {
                $lineNumber++
                $finalRecord = $null
                try {
                    $finalRecord = ConvertFrom-Json -InputObject $finalLine -ErrorAction Stop
                }
                catch {
                    $finalRecord = $null
                }
                # A tail of NUL bytes left by a power loss, or 'null', parses to $null on
                # PowerShell 7: it is not a record, so treat it as incomplete.
                if ($finalRecord -is [System.Management.Automation.PSCustomObject]) {
                    [pscustomobject]@{ LineNumber = $lineNumber; Complete = $true; Terminated = $false; Record = $finalRecord }
                }
                else {
                    [pscustomobject]@{ LineNumber = $lineNumber; Complete = $false; Terminated = $false; Record = $null }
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
}
