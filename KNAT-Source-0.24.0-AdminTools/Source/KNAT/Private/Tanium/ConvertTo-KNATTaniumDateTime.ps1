function ConvertTo-KNATTaniumDateTime {
    <#
    .SYNOPSIS
        Converts a Tanium date value to a UTC [datetimeoffset], or $null.

    .DESCRIPTION
        PowerShell 7 ConvertFrom-Json turns ISO 8601 strings into [datetime]; Windows PowerShell
        5.1 leaves them as strings. Both are accepted, as is [datetimeoffset]. A string is parsed
        with the invariant culture; a value without an offset is taken as UTC. A [datetime] of kind
        Unspecified is taken as UTC as well. Anything else, an empty string or text that is not a
        date (endpoint fields can carry error text) returns $null.
    #>
    [CmdletBinding()]
    [OutputType([datetimeoffset])]
    param (
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [datetimeoffset]) {
        return $Value.ToUniversalTime()
    }
    if ($Value -is [datetime]) {
        if ($Value.Kind -eq [System.DateTimeKind]::Unspecified) {
            return New-Object System.DateTimeOffset([datetime]::SpecifyKind($Value, [System.DateTimeKind]::Utc))
        }
        return ([datetimeoffset]$Value.ToUniversalTime()).ToUniversalTime()
    }
    if ($Value -is [string]) {
        $text = $Value.Trim()
        if ($text.Length -eq 0) {
            return $null
        }
        $parsed = [datetimeoffset]::MinValue
        $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AllowWhiteSpaces
        if ([datetimeoffset]::TryParse($text, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsed)) {
            return $parsed.ToUniversalTime()
        }
    }
    return $null
}
