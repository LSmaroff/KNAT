function New-KNATADOrganizationalMailboxFilter {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][string]$DisplayName,
        [AllowNull()][string]$SamAccountName,
        [AllowNull()][string]$EmailAddress,
        [AllowNull()][string]$Base,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith',
        [AllowNull()][Nullable[bool]]$Enabled
    )

    $criteria = @($DisplayName, $SamAccountName, $EmailAddress, $Base) |
        Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
    if (@($criteria).Count -eq 0 -and $null -eq $Enabled) {
        throw 'Enter at least one organizational-mailbox search criterion.'
    }

    $clauses = New-Object System.Collections.Generic.List[string]
    $clauses.Add('(objectCategory=person)')
    $clauses.Add('(objectClass=user)')
    $clauses.Add('(employeeType=G)')
    $map = [ordered]@{ displayName=$DisplayName; sAMAccountName=$SamAccountName; mail=$EmailAddress; l=$Base }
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
