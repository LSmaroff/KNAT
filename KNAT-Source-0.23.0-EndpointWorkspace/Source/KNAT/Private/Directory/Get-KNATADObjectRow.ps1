function Get-KNATADObjectRow {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateSet('User','Computer','Group')][string]$ObjectType,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Identity,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$Properties,
        [string]$DomainProfile,
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider = 'Auto',
        [AllowNull()][object]$Configuration
    )

    $profile = Get-KNATADDomainProfile -Name $DomainProfile -Configuration $Configuration
    $filter = New-KNATADIdentityFilter -ObjectType $ObjectType -Identity $Identity
    $converter = { param($row,$domainProfile) $row }
    $response = Invoke-KNATADSearch -DomainProfile $profile -LdapFilter $filter -Properties $Properties -Converter $converter -Provider $Provider -ResultLimit 2 -ObjectType $ObjectType
    $items = @($response.Items)
    if ($items.Count -eq 0) { throw "$ObjectType identity '$Identity' was not found." }
    if ($items.Count -ne 1 -or $response.Truncated) { throw "$ObjectType identity '$Identity' was not resolved uniquely." }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'; ObjectType = $ObjectType; Identity = $Identity
        Row = $items[0]; DomainProfile = $profile; Provider = $response.Provider
        LdapFilter = $filter; CollectedAt = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.ObjectResolution')
    return $result
}
