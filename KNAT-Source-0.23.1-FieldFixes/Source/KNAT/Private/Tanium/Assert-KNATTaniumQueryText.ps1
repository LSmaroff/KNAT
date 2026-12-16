function Assert-KNATTaniumQueryText {
    <#
    .SYNOPSIS
        Refuses any GraphQL document that is not a KNAT read-only query.

    .DESCRIPTION
        Defense in depth: every document already is a constant from Get-KNATTaniumQueryText.
        The text must start with 'query Knat<Name>' and must not contain the words mutation or
        subscription anywhere (case-insensitive). A violation throws KNAT_TANIUM_QUERY_REFUSED
        before anything is sent.
    #>
    [CmdletBinding()]
    param (
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text
    )

    if ([string]::IsNullOrWhiteSpace($Text) -or
        $Text -cnotmatch '^\s*query\s+Knat[A-Za-z]+\b' -or
        $Text -match '(?i)\b(mutation|subscription)\b') {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_QUERY_REFUSED' -Category 'InternalError' `
                -Message 'KNAT refused to send a GraphQL document that is not one of its own read-only queries. Nothing was sent to Tanium.')
    }
}
