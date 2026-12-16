function ConvertTo-KNATCsvSafeValue {
    <#
    .SYNOPSIS
        Stops a CSV cell from being read as a spreadsheet formula.
    .DESCRIPTION
        Text that starts with =, +, -, @, a tab, a carriage return or a line feed gets a leading
        apostrophe, so spreadsheet programs show it as text instead of evaluating it. Text that is
        only a number (for example -5, +1.5 or -1,234.50) and every value that is not text are
        returned unchanged.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param (
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -isnot [string] -and $Value -isnot [char]) {
        return $Value
    }

    $text = [string]$Value
    if ($text.Length -gt 0 -and $text -match '^[=+\-@\t\r\n]' -and $text -notmatch '^[+-]?[0-9.,]*$') {
        return ("'" + $text)
    }
    return $text
}
