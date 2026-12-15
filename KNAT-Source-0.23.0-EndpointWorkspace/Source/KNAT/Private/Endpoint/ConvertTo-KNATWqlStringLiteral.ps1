function ConvertTo-KNATWqlStringLiteral {
    <#
    .SYNOPSIS
        Quotes text for use as a string literal in a WQL filter.

    .DESCRIPTION
        Escapes backslashes and single quotes and wraps the text in single quotes, so a
        service, process, or printer name can never change the meaning of the filter.
        Control characters are rejected.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value
    )

    if ($Value -match '[\x00-\x1F\x7F]') {
        throw 'The name contains a control character.'
    }
    $escaped = $Value.Replace('\', '\\').Replace("'", "\'")
    return ("'{0}'" -f $escaped)
}
