function ConvertTo-KNATSafeJsonErrorDetail {
    <#
    .SYNOPSIS
        Returns a ConvertFrom-Json error message that does not repeat the parsed text.

    .DESCRIPTION
        Windows PowerShell 5.1 (JavaScriptSerializer) copies parser input into its messages,
        either as "<reason> (<index>): <entire input>" or as "Invalid JSON primitive: <text>.".
        A configuration file or log line can hold server names, search bases, and share paths,
        so on 5.1 only the reason and a line and column are kept, or a fixed message is returned
        when the reason cannot be separated from the input. PowerShell 7 (Newtonsoft.Json)
        messages give only the reason, the JSON path, the line, and the position, so they are
        returned unchanged.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][AllowEmptyString()][string]$Message,
        [AllowNull()][AllowEmptyString()][string]$Content
    )

    $detail = [string]$Message
    if ($PSVersionTable.ContainsKey('PSEdition') -and [string]$PSVersionTable.PSEdition -eq 'Core') {
        return $detail
    }

    # Trimming by the known input length is safe even when the input itself contains " (n): ".
    $text = [string]$Content
    if ($text.Length -gt 0 -and $detail.EndsWith($text, [StringComparison]::Ordinal)) {
        $head = $detail.Substring(0, $detail.Length - $text.Length)
        $match = [regex]::Match($head, '^(?<reason>[\s\S]*?) \((?<index>\d+)\): $')
        if ($match.Success) {
            $index = 0
            $null = [int]::TryParse($match.Groups['index'].Value, [ref]$index)
            $index = [Math]::Max(0, [Math]::Min($index, $text.Length))
            $before = $text.Substring(0, $index)
            $line = [regex]::Matches($before, "`n").Count + 1
            $column = $index - $before.LastIndexOf([char]10)
            return ('{0} Near line {1}, column {2}.' -f $match.Groups['reason'].Value.Trim(), $line, $column)
        }
    }
    return 'The content is not valid JSON for the Windows PowerShell 5.1 parser.'
}
