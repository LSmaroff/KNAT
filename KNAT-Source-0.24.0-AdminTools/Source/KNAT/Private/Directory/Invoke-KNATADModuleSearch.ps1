function Invoke-KNATADModuleSearch {
    [CmdletBinding()]
    [OutputType([object[]])]
    param (
        [Parameter(Mandatory)][object]$DomainProfile,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$LdapFilter,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$Properties,
        [ValidateRange(1, 501)][int]$SizeLimit
    )

    Import-Module ActiveDirectory -ErrorAction Stop
    return @(Get-ADObject -LDAPFilter $LdapFilter -SearchBase $DomainProfile.SearchBase `
        -Server $DomainProfile.Server -Properties $Properties -ResultSetSize $SizeLimit -ErrorAction Stop)
}
