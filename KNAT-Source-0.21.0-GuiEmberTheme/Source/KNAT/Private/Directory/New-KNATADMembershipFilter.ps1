function New-KNATADMembershipFilter {
    [CmdletBinding()][OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$MemberDistinguishedName,
        [ValidateSet('Direct','Transitive')][string]$Mode='Direct'
    )
    $escaped=Escape-KNATLdapFilterValue $MemberDistinguishedName
    if ($Mode -eq 'Transitive') { return '(&(objectClass=group)(member:1.2.840.113556.1.4.1941:={0}))' -f $escaped }
    return '(&(objectClass=group)(member={0}))' -f $escaped
}
