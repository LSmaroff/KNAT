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
                # Native rows are always dictionaries. Any other object is stray pipeline
                # output and would become a blank result and a wrong count, so fail loudly.
                if (@($raw | Where-Object { $_ -isnot [System.Collections.IDictionary] }).Count -gt 0) {
                    throw 'Native LDAP search returned an object that is not a directory row.'
                }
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

    # Native LDAP marks attributes whose values the server returned only in part
    # (more values than its MaxValRange). Lists and counts built from them are low.
    $partialAttributes = New-Object System.Collections.Generic.List[string]
    foreach ($row in $selected) {
        if ($row -is [System.Collections.IDictionary] -and $row.Contains('KNAT.PartialAttributes')) {
            foreach ($name in @($row['KNAT.PartialAttributes'])) {
                if (-not $partialAttributes.Contains([string]$name)) { $partialAttributes.Add([string]$name) }
            }
        }
    }
    if ($partialAttributes.Count -gt 0) {
        $warnings.Add('The directory returned only part of the values of ' + ($partialAttributes -join ', ') + ' because they exceed its per-attribute value limit. Lists and counts built from them are incomplete.')
    }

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
