function ConvertTo-KNATTaniumExpiryDate {
    <#
    .SYNOPSIS
        Reads the expiry of a Tanium API token as the operator typed it.

    .DESCRIPTION
        Accepts a date (2026-12-23, 12/23/2026, 23 Dec 2026, Dec 23, 2026) or the number of
        days the token lasts from today (7, 7d, 7 days), which is what the Tanium Console asks
        for when a token is created. Returns the date at midnight. Anything else, a number of
        days outside 1 through 3650, or a date more than ten years ahead throws
        KNAT_TANIUM_EXPIRY_INVALID. A date in the past is returned as it is; the caller
        decides whether to accept it.
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param (
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text,

        [datetime]$Now = [datetime]::Now
    )

    $value = ([string]$Text).Trim()
    if ($value.Length -eq 0) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_EXPIRY_INVALID' -Category 'Validation' `
                -Message 'Enter the date the API key expires, such as 2026-12-23, or the number of days it lasts, such as 7.')
    }
    $dayMatch = [regex]::Match($value, '^(\d{1,5})\s*(d|day|days)?$', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($dayMatch.Success) {
        $days = [int]$dayMatch.Groups[1].Value
        if ($days -lt 1 -or $days -gt 3650) {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_EXPIRY_INVALID' -Category 'Validation' `
                    -Message 'The number of days must be 1 through 3650.')
        }
        return $Now.Date.AddDays($days)
    }
    $formats = [string[]]@('yyyy-MM-dd', 'yyyy/MM/dd', 'M/d/yyyy', 'd MMM yyyy', 'd MMMM yyyy', 'MMM d, yyyy', 'MMMM d, yyyy', 'MMM d yyyy')
    $parsed = [datetime]::MinValue
    $isDate = [datetime]::TryParseExact($value, $formats, [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::AllowWhiteSpaces, [ref]$parsed)
    if (-not $isDate) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_EXPIRY_INVALID' -Category 'Validation' `
                -Message 'That is not a date KNAT can read. Enter it as 2026-12-23 or 12/23/2026, or enter the number of days the key lasts, such as 7.')
    }
    if ($parsed.Date -gt $Now.Date.AddDays(3650)) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_EXPIRY_INVALID' -Category 'Validation' `
                -Message 'That date is more than ten years away. Check the year.')
    }
    return $parsed.Date
}
