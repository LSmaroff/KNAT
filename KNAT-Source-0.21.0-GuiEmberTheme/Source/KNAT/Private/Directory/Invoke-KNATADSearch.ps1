function Invoke-KNATADSearch {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$DomainProfile,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$LdapFilter,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$Properties,
        [Parameter(Mandatory)][scriptblock]$Converter,
        [AllowEmptyCollection()][object[]]$ConverterArguments = @(),
        [ValidateSet('Auto', 'ActiveDirectoryModule', 'NativeLdap')][string]$Provider = 'Auto',
        [ValidateRange(1, 500)][int]$ResultLimit = 100,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ObjectType
    )

    if ($ResultLimit -gt $DomainProfile.MaximumResultLimit) {
        throw "ResultLimit $ResultLimit exceeds the configured maximum of $($DomainProfile.MaximumResultLimit)."
    }
    $providers = @(Select-KNATADProvider -Provider $Provider -PreferredProvider $DomainProfile.PreferredProvider)
    $warnings = New-Object System.Collections.Generic.List[string]
    $raw = $null; $usedProvider = $null
    foreach ($candidate in $providers) {
        try {
            $sizeLimit = $ResultLimit + 1
            if ($candidate -eq 'ActiveDirectoryModule') {
                $raw = @(Invoke-KNATADModuleSearch -DomainProfile $DomainProfile -LdapFilter $LdapFilter -Properties $Properties -SizeLimit $sizeLimit)
            }
            else {
                $raw = @(Invoke-KNATNativeLdapSearch -DomainProfile $DomainProfile -LdapFilter $LdapFilter -Properties $Properties -SizeLimit $sizeLimit)
            }
            $usedProvider = $candidate
            break
        }
        catch {
            if ($Provider -ne 'Auto') { throw }
            $warnings.Add("Provider $candidate failed. $($_.Exception.Message)")
        }
    }
    if ($null -eq $usedProvider) { throw ('All Active Directory providers failed. ' + ($warnings -join ' ')) }

    $truncated = ($raw.Count -gt $ResultLimit)
    $selected = @($raw | Select-Object -First $ResultLimit)
    $items = New-Object System.Collections.Generic.List[object]
    foreach ($row in $selected) { $items.Add((& $Converter $row $DomainProfile @ConverterArguments)) }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'; ObjectType = $ObjectType
        DomainProfile = $DomainProfile.Name; Domain = $DomainProfile.Domain
        Server = $DomainProfile.Server; SearchBase = $DomainProfile.SearchBase
        Provider = $usedProvider; LdapFilter = $LdapFilter
        ResultLimit = $ResultLimit; ResultCount = $items.Count; Truncated = $truncated
        Items = $items.ToArray(); Warnings = $warnings.ToArray(); CollectedAt = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.AD.SearchResponse')
    return $result
}
