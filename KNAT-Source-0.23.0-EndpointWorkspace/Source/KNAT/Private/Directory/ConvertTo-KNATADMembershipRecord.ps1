function ConvertTo-KNATADMembershipRecord {
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Group,
        [Parameter(Mandatory)][ValidateSet('Direct','Nested','Primary')][string]$MembershipType
    )
    $result=[pscustomobject]@{
        GroupName=$Group.Name; SamAccountName=$Group.SamAccountName
        DistinguishedName=$Group.DistinguishedName; ObjectGuid=$Group.ObjectGuid
        Category=$Group.Category; Scope=$Group.Scope; MembershipType=$MembershipType
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.GroupMembershipRecord')
    return $result
}
