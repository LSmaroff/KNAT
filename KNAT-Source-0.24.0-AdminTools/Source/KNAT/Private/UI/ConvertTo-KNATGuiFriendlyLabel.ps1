function ConvertTo-KNATGuiFriendlyLabel {
    <#
    .SYNOPSIS
        Turns a property name into a short label for the results table and details cards.
    .DESCRIPTION
        Splits PascalCase into words and drops a unit suffix that the formatted value already
        shows: TotalPhysicalMemoryBytes becomes "Total physical memory", LastLogonDate
        becomes "Last logon date". Abbreviations such as IP, OS, and SID stay upper case.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param ([AllowNull()][string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
    $text = $Name -replace '(Bytes|KB|MB)$', ''
    if ([string]::IsNullOrWhiteSpace($text)) { $text = $Name }
    # Word breaks: lower-to-upper (lastLogon), acronym-to-word (IPAddress), and letter-to-digit.
    $text = [regex]::Replace($text, '(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])|(?<=[A-Za-z])(?=[0-9])', ' ')
    $words = @($text -split '[\s_]+' | Where-Object { $_ -ne '' })
    for ($index = 0; $index -lt $words.Count; $index++) {
        $word = $words[$index]
        if ($word.Length -gt 1 -and $word -ceq $word.ToUpperInvariant()) { continue }
        $words[$index] = if ($index -eq 0) { $word.Substring(0, 1).ToUpperInvariant() + $word.Substring(1).ToLowerInvariant() } else { $word.ToLowerInvariant() }
    }
    return ($words -join ' ')
}
