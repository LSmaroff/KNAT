function ConvertTo-KNATTaniumNameList {
    <#
    .SYNOPSIS
        Trims, de-duplicates, validates and caps a list of computer or group names.

    .DESCRIPTION
        Names are trimmed; blank entries and case-insensitive duplicates are removed (the first
        spelling is kept). Then:
        - Computer: each name must match ^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$ (a host name or an
          FQDN). Names are sent to Tanium only as GraphQL variables, never in query text.
        - Group: each name must be 1-256 characters without control characters.
        An invalid name, or an empty list, throws KNAT_TANIUM_INVALID_NAME. More names than
        -Maximum throws KNAT_TANIUM_TOO_MANY_NAMES, naming -LimitName (the configuration key or
        rule that sets the limit). Runs before any network activity.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Name,

        [Parameter(Mandatory)]
        [ValidateSet('Computer', 'Group')]
        [string]$Kind,

        [Parameter(Mandatory)]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$Maximum,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$LimitName
    )

    $label = if ($Kind -eq 'Computer') { 'computer name' } else { 'computer group name' }
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($entry in @($Name)) {
        if ($null -eq $entry) {
            continue
        }
        $text = ([string]$entry).Trim()
        if ($text.Length -eq 0) {
            continue
        }
        $valid = if ($Kind -eq 'Computer') {
            $text -match '^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$'
        }
        else {
            $text.Length -le 256 -and $text -notmatch '\p{Cc}'
        }
        if (-not $valid) {
            $shown = if ($text.Length -gt 64) { $text.Substring(0, 64) + '...' } else { $text }
            $shown = $shown -replace '\p{Cc}', '?'
            $rule = if ($Kind -eq 'Computer') {
                'Use a host name or a fully qualified name: letters, digits, dots, hyphens and underscores, starting with a letter or digit, at most 255 characters.'
            }
            else {
                'Use 1 to 256 characters without control characters.'
            }
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_INVALID_NAME' -Category 'Validation' `
                    -Message ("'{0}' is not a valid {1}. {2}" -f $shown, $label, $rule))
        }
        if ($seen.Add($text)) {
            $names.Add($text)
        }
    }

    if ($names.Count -eq 0) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_INVALID_NAME' -Category 'Validation' `
                -Message ("No {0} was given." -f $label))
    }
    if ($names.Count -gt $Maximum) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_TOO_MANY_NAMES' -Category 'Validation' `
                -Message ("{0} {1}s were given; at most {2} are allowed ({3})." -f $names.Count, $label, $Maximum, $LimitName))
    }
    # Never empty here, so the names unroll into the caller's @(...) as separate strings.
    return $names.ToArray()
}
