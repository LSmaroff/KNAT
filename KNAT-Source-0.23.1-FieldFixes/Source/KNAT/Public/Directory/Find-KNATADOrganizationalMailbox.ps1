function Find-KNATADOrganizationalMailbox {
    <#
    .SYNOPSIS
        Finds organizational mailbox accounts through a configured Active Directory profile.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [string]$DisplayName,
        [string]$SamAccountName,
        [string]$EmailAddress,
        [string]$Base,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith',
        [AllowNull()][Nullable[bool]]$Enabled,
        [string]$DomainProfile,
        [ValidateSet('Auto', 'ActiveDirectoryModule', 'NativeLdap')][string]$Provider = 'Auto',
        [ValidateRange(1, 500)][int]$ResultLimit = 100,
        [AllowNull()][object]$Configuration
    )

    $profile = Get-KNATADDomainProfile -Name $DomainProfile -Configuration $Configuration
    $filter = New-KNATADOrganizationalMailboxFilter -DisplayName $DisplayName -SamAccountName $SamAccountName -EmailAddress $EmailAddress -Base $Base -MatchMode $MatchMode -Enabled $Enabled
    $properties = @('displayName', 'cn', 'sAMAccountName', 'mail', 'targetAddress', 'manager', 'l', 'employeeType', 'userAccountControl', 'msExchDelegateListLink', 'publicDelegates', 'whenCreated', 'whenChanged', 'distinguishedName', 'objectGUID')
    $converter = { param($row, $domainProfile) ConvertTo-KNATADOrganizationalMailboxResult -Row $row -DomainProfile $domainProfile }
    return Invoke-KNATADSearch -DomainProfile $profile -LdapFilter $filter -Properties $properties -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'OrganizationalMailbox'
}
