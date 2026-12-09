function ConvertTo-KNATADObjectDetail {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Resolution,
        [Parameter(Mandatory)][ValidateSet('Summary','Standard','Advanced')][string]$DetailLevel,
        [Parameter(Mandatory)][string[]]$Properties
    )

    $attributes = [ordered]@{}
    foreach ($name in $Properties) {
        $values = @(Get-KNATADAttributeValues -InputObject $Resolution.Row -Name $name)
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
        SchemaVersion = '1.0'; ObjectType = $Resolution.ObjectType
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
        GroupCategory = $groupType.Category; GroupScope = $groupType.Scope
        Attributes = $attributes; CollectedAt = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.ObjectDetail')
    return $result
}
