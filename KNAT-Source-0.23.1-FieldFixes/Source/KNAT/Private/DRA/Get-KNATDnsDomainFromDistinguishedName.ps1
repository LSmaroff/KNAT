function Get-KNATDnsDomainFromDistinguishedName {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$DistinguishedName
    )

    $labels = New-Object System.Collections.Generic.List[string]
    foreach ($part in @(Split-KNATDistinguishedName -DistinguishedName $DistinguishedName)) {
        if ($part -match '^(?i:DC)=(.+)$') {
            $label = $Matches[1].Trim()
            if ($label -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$') {
                throw "Distinguished name contains an invalid DNS-domain component '$part'."
            }
            $labels.Add($label)
        }
    }
    if ($labels.Count -eq 0) {
        throw "Distinguished name does not contain a DNS-domain component: $DistinguishedName"
    }
    return ($labels.ToArray() -join '.').ToLowerInvariant()
}
