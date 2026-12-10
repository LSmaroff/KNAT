function Get-KNATCsvRecordLineNumber {
    <#
    .SYNOPSIS
        Returns the file line on which each data record of a CSV file starts.

    .DESCRIPTION
        Follows the Import-Csv rules that make record positions differ from file lines: comment
        lines (such as the #TYPE line Windows PowerShell 5.1 Export-Csv writes) before the header
        are skipped, a quoted field can span several lines, and a record that is blank or is a
        single empty quoted value ("") is dropped. Returns one 1-based line number per record that
        Import-Csv returns. Callers compare the count with the imported rows and keep their
        previous numbering when the two differ.
    #>
    [CmdletBinding()]
    [OutputType([int[]])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$LiteralPath,
        [char]$Delimiter = ','
    )

    $lines = [IO.File]::ReadAllLines($LiteralPath)
    $numbers = New-Object System.Collections.Generic.List[int]
    $headerSeen = $false
    $inQuotes = $false
    $recordStart = 0
    $recordText = New-Object System.Text.StringBuilder
    for ($index = 0; $index -lt $lines.Length; $index++) {
        $line = $lines[$index]
        if (-not $inQuotes) {
            if (-not $headerSeen -and $line.Length -gt 0 -and $line[0] -eq [char]'#') {
                continue
            }
            $recordStart = $index + 1
            $null = $recordText.Clear()
        }
        else {
            $null = $recordText.Append([char]10)
        }
        $null = $recordText.Append($line)
        foreach ($character in $line.ToCharArray()) {
            if ($character -eq [char]'"') {
                $inQuotes = -not $inQuotes
            }
        }
        if ($inQuotes) {
            continue
        }
        if (-not $headerSeen) {
            $headerSeen = $true
            continue
        }

        $text = $recordText.ToString()
        $hasDelimiter = $false
        $quoted = $false
        foreach ($character in $text.ToCharArray()) {
            if ($character -eq [char]'"') {
                $quoted = -not $quoted
            }
            elseif ($character -eq $Delimiter -and -not $quoted) {
                $hasDelimiter = $true
                break
            }
        }
        $trimmed = $text.Trim()
        if (-not $hasDelimiter -and ($trimmed.Length -eq 0 -or $trimmed -eq '""')) {
            continue
        }
        $numbers.Add($recordStart)
    }
    return $numbers.ToArray()
}
