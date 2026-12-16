function Split-KNATDistinguishedName {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$DistinguishedName
    )

    $parts = New-Object System.Collections.Generic.List[string]
    $builder = New-Object Text.StringBuilder
    $escaped = $false
    foreach ($character in $DistinguishedName.ToCharArray()) {
        if ($escaped) {
            $null = $builder.Append($character)
            $escaped = $false
            continue
        }
        if ($character -eq '\') {
            $null = $builder.Append($character)
            $escaped = $true
            continue
        }
        if ($character -eq ',') {
            $part = $builder.ToString().Trim()
            if ([string]::IsNullOrWhiteSpace($part)) {
                throw "Distinguished name contains an empty component: $DistinguishedName"
            }
            $parts.Add($part)
            $builder = New-Object Text.StringBuilder
            continue
        }
        $null = $builder.Append($character)
    }
    if ($escaped) {
        throw "Distinguished name ends with an incomplete escape: $DistinguishedName"
    }
    $lastPart = $builder.ToString().Trim()
    if ([string]::IsNullOrWhiteSpace($lastPart)) {
        throw "Distinguished name contains an empty final component: $DistinguishedName"
    }
    $parts.Add($lastPart)
    return $parts.ToArray()
}
