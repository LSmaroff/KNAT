function Find-KNATADAdministrativeAccount {
    <#
    .SYNOPSIS
        Finds administrative accounts using configured suffix and directory-title indicators.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [ValidateSet('Suffix', 'PersonalTitle', 'Either')][string]$DetectionMode = 'Either',
        [string]$AdministrativeSuffix,
        [ValidateNotNullOrEmpty()][string]$PersonalTitle = 'Resource',
        [string]$SearchText,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith',
        [AllowNull()][Nullable[bool]]$Enabled,
        [string]$DomainProfile,
        [ValidateSet('Auto', 'ActiveDirectoryModule', 'NativeLdap')][string]$Provider = 'Auto',
        [ValidateRange(1, 500)][int]$ResultLimit = 100,
        [AllowNull()][object]$Configuration
    )

    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration } else { $Configuration }
    if ([string]::IsNullOrWhiteSpace($AdministrativeSuffix)) {
        $AdministrativeSuffix = [string]$effective.Identity.administrativeAccountSuffix
    }
    $profile = Get-KNATADDomainProfile -Name $DomainProfile -Configuration $Configuration
    $filter = New-KNATADAdministrativeAccountFilter -DetectionMode $DetectionMode -AdministrativeSuffix $AdministrativeSuffix -PersonalTitle $PersonalTitle -SearchText $SearchText -MatchMode $MatchMode -Enabled $Enabled
    $properties = @('distinguishedName', 'objectGUID', 'displayName', 'cn', 'sAMAccountName', 'userPrincipalName', 'givenName', 'sn', 'personalTitle', 'title', 'o', 'physicalDeliveryOfficeName', 'telephoneNumber', 'mail', 'l', 'userAccountControl', 'whenCreated', 'whenChanged', 'lastLogonTimestamp')
    $converter = {
        param($row, $domainProfile, $administrativeSuffixArgument, $personalTitleArgument)
        ConvertTo-KNATADAdministrativeAccountResult -Row $row -DomainProfile $domainProfile -AdministrativeSuffix $administrativeSuffixArgument -PersonalTitle $personalTitleArgument
    }
    $converterArguments = @($AdministrativeSuffix, $PersonalTitle)
    return Invoke-KNATADSearch -DomainProfile $profile -LdapFilter $filter -Properties $properties -Converter $converter -ConverterArguments $converterArguments -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'AdministrativeAccount'
}
