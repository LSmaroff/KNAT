function ConvertTo-KNATADGroupMemberRecord {
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Row,
        [Parameter(Mandatory)][object]$DomainProfile,
        [ValidateSet('Direct','Nested','Primary')][string]$MembershipType='Direct'
    )
    $classes=@(Get-KNATADAttributeValues $Row 'objectClass' | ForEach-Object {[string]$_})
    $objectType=if($classes -contains 'computer'){'Computer'}elseif($classes -contains 'group'){'Group'}else{'User'}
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
