function ConvertTo-KNATADAdministrativeAccountResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Row,
        [Parameter(Mandatory)][object]$DomainProfile,
        [AllowNull()][string]$AdministrativeSuffix,
        [Parameter(Mandatory)][string]$PersonalTitle
    )

    $result = ConvertTo-KNATADUserSearchResult -Row $Row -DomainProfile $DomainProfile
    $reasons = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($AdministrativeSuffix) -and
        $result.SamAccountName.EndsWith($AdministrativeSuffix, [StringComparison]::OrdinalIgnoreCase)) {
        $reasons.Add('ConfiguredAccountSuffix')
    }
    if ([string]::Equals($result.Rank, $PersonalTitle, [StringComparison]::OrdinalIgnoreCase)) {
        $reasons.Add('PersonalTitle')
    }
    $result.ObjectType = 'AdministrativeAccount'
    $result | Add-Member -MemberType NoteProperty -Name DetectionReasons -Value $reasons.ToArray()
    $result.PSObject.TypeNames.Insert(0, 'KNAT.AD.AdministrativeAccountResult')
    return $result
}
