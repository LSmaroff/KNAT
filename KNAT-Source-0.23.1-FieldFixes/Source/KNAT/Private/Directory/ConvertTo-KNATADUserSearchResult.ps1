function ConvertTo-KNATADUserSearchResult {
    [CmdletBinding()][OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][object]$Row, [Parameter(Mandatory)][object]$DomainProfile)
    $state = Get-KNATADAccountState (Get-KNATADFirstAttribute $Row 'userAccountControl')
    $result = [pscustomobject]@{
        ObjectType='User'; DomainProfile=$DomainProfile.Name; Domain=$DomainProfile.Domain
        DisplayName=[string](Get-KNATADFirstAttribute $Row 'displayName'); CommonName=[string](Get-KNATADFirstAttribute $Row 'cn')
        SamAccountName=[string](Get-KNATADFirstAttribute $Row 'sAMAccountName'); UserPrincipalName=[string](Get-KNATADFirstAttribute $Row 'userPrincipalName')
        GivenName=[string](Get-KNATADFirstAttribute $Row 'givenName'); Surname=[string](Get-KNATADFirstAttribute $Row 'sn')
        Rank=[string](Get-KNATADFirstAttribute $Row 'personalTitle'); DutyTitle=[string](Get-KNATADFirstAttribute $Row 'title')
        Organization=[string](Get-KNATADFirstAttribute $Row 'o'); Office=[string](Get-KNATADFirstAttribute $Row 'physicalDeliveryOfficeName')
        OfficePhone=[string](Get-KNATADFirstAttribute $Row 'telephoneNumber'); EmailAddress=[string](Get-KNATADFirstAttribute $Row 'mail')
        Base=[string](Get-KNATADFirstAttribute $Row 'l'); Enabled=$state.Enabled; SmartCardRequired=$state.SmartCardRequired
        PasswordNeverExpires=$state.PasswordNeverExpires; LastLogonDate=ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'lastLogonTimestamp')
        Created=ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenCreated'); Modified=ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenChanged')
        DistinguishedName=[string](Get-KNATADFirstAttribute $Row 'distinguishedName'); ObjectGuid=ConvertTo-KNATADGuid (Get-KNATADFirstAttribute $Row 'objectGUID')
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.UserSearchResult'); return $result
}
