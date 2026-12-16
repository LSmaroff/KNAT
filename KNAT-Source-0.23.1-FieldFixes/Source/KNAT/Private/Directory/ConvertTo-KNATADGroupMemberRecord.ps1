function ConvertTo-KNATADGroupMemberRecord {
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Row,
        [Parameter(Mandatory)][object]$DomainProfile,
        [ValidateSet('Direct','Nested','Primary')][string]$MembershipType='Direct'
    )
    # Native LDAP returns the whole objectClass chain; the AD module returns only the most
    # specific class (for example 'msDS-GroupManagedServiceAccount'), so test both forms.
    $classes=@(Get-KNATADAttributeValues $Row 'objectClass' | ForEach-Object {[string]$_})
    $objectType=if($classes -contains 'computer' -or $classes -contains 'msDS-ManagedServiceAccount' -or $classes -contains 'msDS-GroupManagedServiceAccount' -or $classes -contains 'msDS-DelegatedManagedServiceAccount'){'Computer'}
        elseif($classes -contains 'group'){'Group'}
        elseif($classes -contains 'user' -or $classes -contains 'inetOrgPerson'){'User'}
        elseif($classes -contains 'contact'){'Contact'}
        elseif($classes -contains 'foreignSecurityPrincipal'){'ForeignSecurityPrincipal'}
        elseif($classes.Count -gt 0){[string]$classes[$classes.Count-1]}
        else{'Unknown'}
    $state=Get-KNATADAccountState (Get-KNATADFirstAttribute $Row 'userAccountControl')
    $primaryGroupIdValue=Get-KNATADFirstAttribute $Row 'primaryGroupID'
    $primaryGroupId=if($null -eq $primaryGroupIdValue){$null}else{[int]$primaryGroupIdValue}
    $result=[pscustomobject]@{
        ObjectType=$objectType; DomainProfile=$DomainProfile.Name; Domain=$DomainProfile.Domain
        Name=[string](Get-KNATADFirstAttribute $Row 'name')
        DisplayName=[string](Get-KNATADFirstAttribute $Row 'displayName')
        SamAccountName=[string](Get-KNATADFirstAttribute $Row 'sAMAccountName')
        DistinguishedName=[string](Get-KNATADFirstAttribute $Row 'distinguishedName')
        ObjectGuid=ConvertTo-KNATADGuid (Get-KNATADFirstAttribute $Row 'objectGUID')
        Enabled=$state.Enabled; PrimaryGroupId=$primaryGroupId; MembershipType=$MembershipType
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.GroupMemberRecord')
    return $result
}
