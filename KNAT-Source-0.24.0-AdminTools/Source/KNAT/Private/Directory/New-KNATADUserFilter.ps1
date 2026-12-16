function New-KNATADUserFilter {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][string]$SamAccountName, [AllowNull()][string]$DisplayName,
        [AllowNull()][string]$GivenName, [AllowNull()][string]$Surname,
        [AllowNull()][string]$Organization, [AllowNull()][string]$Office,
        [AllowNull()][string]$OfficePhone, [AllowNull()][string]$DutyTitle,
        [AllowNull()][string]$EmailAddress, [AllowNull()][string]$Base,
        [AllowNull()][string]$Rank,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith',
        [AllowNull()][Nullable[bool]]$Enabled
    )
    $criteria = @(
        @($SamAccountName,$DisplayName,$GivenName,$Surname,$Organization,$Office,$OfficePhone,$DutyTitle,$EmailAddress,$Base,$Rank) |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
    )
    if ($criteria.Count -eq 0 -and $null -eq $Enabled) { throw 'Enter at least one user search criterion.' }
    $clauses = New-Object System.Collections.Generic.List[string]
    $clauses.Add('(objectCategory=person)'); $clauses.Add('(objectClass=user)')
    $map = [ordered]@{ sAMAccountName=$SamAccountName; displayName=$DisplayName; givenName=$GivenName; sn=$Surname; o=$Organization; physicalDeliveryOfficeName=$Office; telephoneNumber=$OfficePhone; title=$DutyTitle; mail=$EmailAddress; l=$Base }
    # Rank (personalTitle) is a short fixed value, so it always matches exactly.
    if (-not [string]::IsNullOrWhiteSpace($Rank)) {
        $clauses.Add((ConvertTo-KNATLdapAssertion -Attribute 'personalTitle' -Value $Rank.Trim() -MatchMode Exact))
    }
    foreach ($attribute in $map.Keys) {
        if (-not [string]::IsNullOrWhiteSpace([string]$map[$attribute])) {
            $clauses.Add((ConvertTo-KNATLdapAssertion -Attribute $attribute -Value ([string]$map[$attribute]) -MatchMode $MatchMode))
        }
    }
    if ($null -ne $Enabled) {
        if ([bool]$Enabled) { $clauses.Add('(!(userAccountControl:1.2.840.113556.1.4.803:=2))') }
        else { $clauses.Add('(userAccountControl:1.2.840.113556.1.4.803:=2)') }
    }
    return '(&{0})' -f ($clauses -join '')
}
