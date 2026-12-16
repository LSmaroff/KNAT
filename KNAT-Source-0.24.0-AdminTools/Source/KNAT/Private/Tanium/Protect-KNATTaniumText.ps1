function Protect-KNATTaniumText {
    <#
    .SYNOPSIS
        Removes anything that looks like a Tanium API token from a text value.

    .DESCRIPTION
        Pattern scrubbing only: every match of token-<4 or more token characters> becomes
        token-[REDACTED]. KNAT never compares with the real token value, which would need the
        plaintext. Runs on exception messages, HTTP error body excerpts, GraphQL error messages,
        transport messages and every technical message the Tanium code records. With
        -MaximumLength the text is cut to that length before scrubbing, so a token cut in half at
        the end is still matched when at least four of its characters remain.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$MaximumLength = [int]::MaxValue
    )

    if ([string]::IsNullOrEmpty($Text)) {
        return $Text
    }
    if ($Text.Length -gt $MaximumLength) {
        $Text = $Text.Substring(0, $MaximumLength)
    }
    return [regex]::Replace($Text, '(?i)token-[A-Za-z0-9._~+/=-]{4,}', 'token-[REDACTED]')
}
