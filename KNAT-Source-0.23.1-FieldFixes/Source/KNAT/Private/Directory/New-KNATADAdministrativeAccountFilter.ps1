function New-KNATADAdministrativeAccountFilter {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateSet('Suffix', 'PersonalTitle', 'Either')][string]$DetectionMode,
        [AllowNull()][string]$AdministrativeSuffix,
        [ValidateNotNullOrEmpty()][string]$PersonalTitle = 'Resource',
        [AllowNull()][string]$SearchText,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith',
        [AllowNull()][Nullable[bool]]$Enabled
    )

    if ($DetectionMode -in @('Suffix', 'Either') -and [string]::IsNullOrWhiteSpace($AdministrativeSuffix)) {
        throw 'An administrative-account suffix is required for the selected detection mode.'
    }

    $clauses = New-Object System.Collections.Generic.List[string]
    $clauses.Add('(objectCategory=person)')
    $clauses.Add('(objectClass=user)')
    $clauses.Add('(!(objectClass=computer))')

    $detection = New-Object System.Collections.Generic.List[string]
    if ($DetectionMode -in @('Suffix', 'Either')) {
        $detection.Add('(sAMAccountName=*{0})' -f (Escape-KNATLdapFilterValue -Value $AdministrativeSuffix))
    }
    if ($DetectionMode -in @('PersonalTitle', 'Either')) {
        $detection.Add((ConvertTo-KNATLdapAssertion -Attribute 'personalTitle' -Value $PersonalTitle -MatchMode Exact))
    }
    if ($detection.Count -eq 1) { $clauses.Add($detection[0]) }
    else { $clauses.Add('(|{0})' -f ($detection -join '')) }

    if (-not [string]::IsNullOrWhiteSpace($SearchText)) {
        $nameClauses = @(
            (ConvertTo-KNATLdapAssertion -Attribute 'displayName' -Value $SearchText -MatchMode $MatchMode),
            (ConvertTo-KNATLdapAssertion -Attribute 'sAMAccountName' -Value $SearchText -MatchMode $MatchMode)
        )
        $clauses.Add('(|{0})' -f ($nameClauses -join ''))
    }
    if ($null -ne $Enabled) {
        if ([bool]$Enabled) { $clauses.Add('(!(userAccountControl:1.2.840.113556.1.4.803:=2))') }
        else { $clauses.Add('(userAccountControl:1.2.840.113556.1.4.803:=2)') }
    }
    return '(&{0})' -f ($clauses -join '')
}
