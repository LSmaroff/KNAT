function Find-KNATADUser {
    <#
    .SYNOPSIS
        Searches users through a configured read-only Active Directory profile.
    #>
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [string]$DomainProfile, [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [string]$SamAccountName, [string]$DisplayName, [string]$GivenName, [string]$Surname,
        [string]$Organization, [string]$Office, [string]$OfficePhone, [string]$DutyTitle,
        [string]$EmailAddress, [string]$Base, [string]$Rank,
        [ValidateSet('Exact','StartsWith','Contains')][string]$MatchMode='StartsWith',
        [Nullable[bool]]$Enabled, [ValidateRange(1,500)][int]$ResultLimit=100,
        [AllowNull()][object]$Configuration
    )
    $profile=Get-KNATADDomainProfile -Name $DomainProfile -Configuration $Configuration
    $filter=New-KNATADUserFilter -SamAccountName $SamAccountName -DisplayName $DisplayName -GivenName $GivenName -Surname $Surname -Organization $Organization -Office $Office -OfficePhone $OfficePhone -DutyTitle $DutyTitle -EmailAddress $EmailAddress -Base $Base -Rank $Rank -MatchMode $MatchMode -Enabled $Enabled
    $properties=@('distinguishedName','objectGUID','displayName','cn','sAMAccountName','userPrincipalName','givenName','sn','personalTitle','title','o','physicalDeliveryOfficeName','telephoneNumber','mail','l','userAccountControl','whenCreated','whenChanged','lastLogonTimestamp')
    $converter={ param($row,$domainProfile) ConvertTo-KNATADUserSearchResult -Row $row -DomainProfile $domainProfile }
    return Invoke-KNATADSearch -DomainProfile $profile -LdapFilter $filter -Properties $properties -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'User'
}
