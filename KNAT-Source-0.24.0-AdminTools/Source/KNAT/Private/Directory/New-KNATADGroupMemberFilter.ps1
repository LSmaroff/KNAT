function New-KNATADGroupMemberFilter {
    [CmdletBinding()][OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$GroupDistinguishedName,
        [ValidateSet('Direct','Transitive')][string]$Mode='Direct',
        [AllowNull()][object]$PrimaryGroupToken
    )
    $escaped=Escape-KNATLdapFilterValue $GroupDistinguishedName
    $membership = if ($Mode -eq 'Transitive') { '(memberOf:1.2.840.113556.1.4.1941:={0})' -f $escaped } else { '(memberOf={0})' -f $escaped }
    if ($null -ne $PrimaryGroupToken -and [string]$PrimaryGroupToken -match '^\d+$') {
        $membership='(|{0}(primaryGroupID={1}))' -f $membership,[int]$PrimaryGroupToken
    }
    # The membership clause already matches only members. No objectClass restriction, so
    # contacts and foreign security principals (well-known and trusted-forest SIDs) are listed.
    return $membership
}
