function Get-KNATADOrganizationalUnit {
    <#
    .SYNOPSIS
        Returns bounded organizational-unit records from a configured Active Directory profile.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [string]$DomainProfile,
        [ValidateSet('Auto', 'ActiveDirectoryModule', 'NativeLdap')][string]$Provider = 'Auto',
        [string]$Name,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith',
        [ValidateRange(1, 500)][int]$ResultLimit = 100,
        [AllowNull()][object]$Configuration
    )

    $profile = Get-KNATADDomainProfile -Name $DomainProfile -Configuration $Configuration
    $filter = New-KNATADOrganizationalUnitFilter -Name $Name -MatchMode $MatchMode
    $properties = @('name', 'ou', 'description', 'managedBy', 'distinguishedName', 'objectGUID', 'whenCreated', 'whenChanged')
    $converter = { param($row, $domainProfile) ConvertTo-KNATADOrganizationalUnitResult -Row $row -DomainProfile $domainProfile }
    return Invoke-KNATADSearch -DomainProfile $profile -LdapFilter $filter -Properties $properties -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'OrganizationalUnit'
}
