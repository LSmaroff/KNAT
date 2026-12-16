function New-KNATADComputerFilter {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][string]$Name, [AllowNull()][string]$OperatingSystem,
        [AllowNull()][string]$OperatingSystemVersion, [AllowNull()][string]$Location,
        [AllowNull()][string]$Description,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith',
        [AllowNull()][Nullable[bool]]$Enabled
    )
    $criteria = @(
        @($Name,$OperatingSystem,$OperatingSystemVersion,$Location,$Description) |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
    )
    if ($criteria.Count -eq 0 -and $null -eq $Enabled) { throw 'Enter at least one computer search criterion.' }
    $clauses = New-Object System.Collections.Generic.List[string]
    $clauses.Add('(objectClass=computer)')
    $map = [ordered]@{ cn=$Name; operatingSystem=$OperatingSystem; operatingSystemVersion=$OperatingSystemVersion; location=$Location; description=$Description }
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
