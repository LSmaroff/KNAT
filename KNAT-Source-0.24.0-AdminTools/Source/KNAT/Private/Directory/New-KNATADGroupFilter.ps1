function New-KNATADGroupFilter {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][string]$Name, [AllowNull()][string]$SamAccountName,
        [ValidateSet('Any', 'Security', 'Distribution')][string]$Category = 'Any',
        [ValidateSet('Any', 'Global', 'DomainLocal', 'Universal')][string]$Scope = 'Any',
        [AllowNull()][Nullable[bool]]$MailEnabled,
        [ValidateSet('Exact', 'StartsWith', 'Contains')][string]$MatchMode = 'StartsWith'
    )
    if ([string]::IsNullOrWhiteSpace($Name) -and [string]::IsNullOrWhiteSpace($SamAccountName)) {
        throw 'Enter a group name or sAMAccountName.'
    }
    $clauses = New-Object System.Collections.Generic.List[string]
    $clauses.Add('(objectClass=group)')
    if (-not [string]::IsNullOrWhiteSpace($Name)) { $clauses.Add((ConvertTo-KNATLdapAssertion -Attribute 'cn' -Value $Name -MatchMode $MatchMode)) }
    if (-not [string]::IsNullOrWhiteSpace($SamAccountName)) { $clauses.Add((ConvertTo-KNATLdapAssertion -Attribute 'sAMAccountName' -Value $SamAccountName -MatchMode $MatchMode)) }
    if ($Category -eq 'Security') { $clauses.Add('(groupType:1.2.840.113556.1.4.803:=2147483648)') }
    elseif ($Category -eq 'Distribution') { $clauses.Add('(!(groupType:1.2.840.113556.1.4.803:=2147483648))') }
    $scopeBit = @{ Global=2; DomainLocal=4; Universal=8 }
    if ($Scope -ne 'Any') { $clauses.Add(('(groupType:1.2.840.113556.1.4.803:={0})' -f $scopeBit[$Scope])) }
    if ($null -ne $MailEnabled) {
        if ([bool]$MailEnabled) { $clauses.Add('(mail=*)') } else { $clauses.Add('(!(mail=*))') }
    }
    return '(&{0})' -f ($clauses -join '')
}
