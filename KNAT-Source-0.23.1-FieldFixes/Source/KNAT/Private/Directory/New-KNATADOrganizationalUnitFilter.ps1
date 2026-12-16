function New-KNATADOrganizationalUnitFilter {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][string]$Name,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith'
    )

    $clauses = New-Object System.Collections.Generic.List[string]
    $clauses.Add('(objectClass=organizationalUnit)')
    if ([string]::IsNullOrWhiteSpace($Name)) {
        $clauses.Add('(name=*)')
    }
    else {
        $clauses.Add((ConvertTo-KNATLdapAssertion -Attribute 'name' -Value $Name -MatchMode $MatchMode))
    }
    return '(&{0})' -f ($clauses -join '')
}
