function ConvertTo-KNATADGroupSearchResult {
    [CmdletBinding()][OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][object]$Row, [Parameter(Mandatory)][object]$DomainProfile)
    $type=Get-KNATADGroupType (Get-KNATADFirstAttribute $Row 'groupType')
    $result=[pscustomobject]@{
        ObjectType='Group'; DomainProfile=$DomainProfile.Name; Domain=$DomainProfile.Domain
        Name=[string](Get-KNATADFirstAttribute $Row 'cn'); DisplayName=[string](Get-KNATADFirstAttribute $Row 'displayName')
        SamAccountName=[string](Get-KNATADFirstAttribute $Row 'sAMAccountName'); Category=$type.Category; Scope=$type.Scope
        GroupType=$type.Raw; EmailAddress=[string](Get-KNATADFirstAttribute $Row 'mail'); ManagedBy=[string](Get-KNATADFirstAttribute $Row 'managedBy')
        Description=[string](Get-KNATADFirstAttribute $Row 'description'); Created=ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenCreated')
        Modified=ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenChanged'); DistinguishedName=[string](Get-KNATADFirstAttribute $Row 'distinguishedName')
        ObjectGuid=ConvertTo-KNATADGuid (Get-KNATADFirstAttribute $Row 'objectGUID')
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.GroupSearchResult'); return $result
}
