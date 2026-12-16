function ConvertTo-KNATADObjectDetail {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Resolution,
        [Parameter(Mandatory)][ValidateSet('Summary','Standard','Advanced')][string]$DetailLevel,
        [Parameter(Mandatory)][string[]]$Properties
    )

    # Multi-valued attributes are bounded by ActiveDirectory.maximumResultLimit, exposed as
    # DomainProfile.MaximumResultLimit (500 when absent). The AD module returns every value of a large attribute, and
    # native LDAP returns only the first range of one, so both are reported as truncated.
    $valueLimit = 500
    $limitProperty = $Resolution.DomainProfile.PSObject.Properties['MaximumResultLimit']
    $configuredLimit = 0
    if ($null -ne $limitProperty -and [int]::TryParse([string]$limitProperty.Value, [ref]$configuredLimit) -and $configuredLimit -gt 0) {
        $valueLimit = $configuredLimit
    }
    $partialAttributes = @(Get-KNATADAttributeValues -InputObject $Resolution.Row -Name 'KNAT.PartialAttributes' | ForEach-Object { [string]$_ })
    $truncatedAttributes = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]

    $attributes = [ordered]@{}
    foreach ($name in $Properties) {
        $values = @(Get-KNATADAttributeValues -InputObject $Resolution.Row -Name $name)
        $isPartial = ($partialAttributes -contains $name)
        $isCapped = ($values.Count -gt $valueLimit)
        if ($isCapped) { $values = @($values[0..($valueLimit - 1)]) }
        if ($isPartial -or $isCapped) {
            $truncatedAttributes.Add($name)
            $warnings.Add("Attribute '$name' has more values than were returned; only the first $($values.Count) are included.")
        }
        $converted = @(
            foreach ($value in $values) { ConvertTo-KNATADDisplayValue -Name $name -Value $value }
        )
        if ($converted.Count -eq 0) { $attributes[$name] = $null }
        elseif ($converted.Count -eq 1) { $attributes[$name] = $converted[0] }
        else { $attributes[$name] = $converted }
    }

    $uac = Get-KNATADAccountState -UserAccountControl (Get-KNATADFirstAttribute $Resolution.Row 'userAccountControl')
    $groupType = Get-KNATADGroupType -Value (Get-KNATADFirstAttribute $Resolution.Row 'groupType')
    $result = [pscustomobject]@{
        SchemaVersion = '1.1'; ObjectType = $Resolution.ObjectType
        Identity = $Resolution.Identity; DomainProfile = $Resolution.DomainProfile.Name
        Domain = $Resolution.DomainProfile.Domain; Provider = $Resolution.Provider
        DetailLevel = $DetailLevel
        Name = [string](Get-KNATADFirstAttribute $Resolution.Row 'cn')
        DisplayName = [string](Get-KNATADFirstAttribute $Resolution.Row 'displayName')
        SamAccountName = [string](Get-KNATADFirstAttribute $Resolution.Row 'sAMAccountName')
        DistinguishedName = [string](Get-KNATADFirstAttribute $Resolution.Row 'distinguishedName')
        ObjectGuid = ConvertTo-KNATADGuid -Value (Get-KNATADFirstAttribute $Resolution.Row 'objectGUID')
        Enabled = $uac.Enabled; SmartCardRequired = $uac.SmartCardRequired
        PasswordNeverExpires = $uac.PasswordNeverExpires
        LockoutRecorded = ($null -ne (ConvertTo-KNATADDateTime -Value (Get-KNATADFirstAttribute $Resolution.Row 'lockoutTime')))
        GroupCategory = $groupType.Category; GroupScope = $groupType.Scope
        Attributes = $attributes; TruncatedAttributes = $truncatedAttributes.ToArray()
        Warnings = $warnings.ToArray(); CollectedAt = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.ObjectDetail')
    return $result
}
