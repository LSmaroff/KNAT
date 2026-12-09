function ConvertTo-KNATLdapAssertion {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Attribute,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith'
    )

    if ($Attribute -notmatch '^[A-Za-z][A-Za-z0-9-]*$') {
        throw "Invalid LDAP attribute name: $Attribute"
    }
    $escaped = Escape-KNATLdapFilterValue -Value $Value
    $assertionValue = switch ($MatchMode) {
        'Exact' { $escaped }
        'StartsWith' { $escaped + '*' }
        'Contains' { '*' + $escaped + '*' }
    }
    return '({0}={1})' -f $Attribute, $assertionValue
}
