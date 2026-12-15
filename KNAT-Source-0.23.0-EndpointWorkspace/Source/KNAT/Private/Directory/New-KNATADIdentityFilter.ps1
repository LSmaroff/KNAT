function New-KNATADIdentityFilter {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateSet('User','Computer','Group')][string]$ObjectType,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Identity
    )

    $value = $Identity.Trim()
    if ([string]::IsNullOrWhiteSpace($value)) { throw 'Identity cannot be empty.' }
    $isDistinguishedName = ($value -match '^(?i)(CN|OU|DC)=')

    # Windows identity APIs normally return DOMAIN\username. Active Directory
    # identity filters match the sAMAccountName rather than that down-level logon
    # form, so remove the domain prefix for user lookups.
    if (-not $isDistinguishedName -and $ObjectType -eq 'User') {
        $separatorIndex = $value.LastIndexOf('\')
        if ($separatorIndex -ge 0 -and $separatorIndex -lt ($value.Length - 1)) {
            $value = $value.Substring($separatorIndex + 1).Trim()
        }
    }
    if ([string]::IsNullOrWhiteSpace($value)) { throw 'Identity cannot be empty.' }

    $escaped = Escape-KNATLdapFilterValue -Value $value
    if ($isDistinguishedName) {
        $identityClause = '(distinguishedName={0})' -f $escaped
    }
    else {
        switch ($ObjectType) {
            'User' { $identityClause = '(|(sAMAccountName={0})(userPrincipalName={0}))' -f $escaped }
            'Computer' { $identityClause = '(|(cn={0})(dNSHostName={0}))' -f $escaped }
            'Group' { $identityClause = '(|(cn={0})(sAMAccountName={0}))' -f $escaped }
        }
    }

    $classClause = switch ($ObjectType) {
        'User' { '(&(objectCategory=person)(objectClass=user))' }
        'Computer' { '(objectClass=computer)' }
        'Group' { '(objectClass=group)' }
    }
    return '(&{0}{1})' -f $classClause, $identityClause
}
