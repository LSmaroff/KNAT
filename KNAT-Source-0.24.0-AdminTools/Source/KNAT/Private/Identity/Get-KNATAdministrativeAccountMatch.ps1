function Get-KNATAdministrativeAccountMatch {
    <#
    .SYNOPSIS
        Tests an account name against the configured administrative-account suffixes.

    .DESCRIPTION
        Reads Identity.administrativeAccountSuffixes and the older single
        Identity.administrativeAccountSuffix from the configuration, and reports whether the
        account name (with or without a domain prefix) ends with one of them. The comparison
        ignores case. Performs no network activity.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()][AllowEmptyString()][string]$AccountName,
        [Parameter(Mandatory)][object]$Configuration
    )

    $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) {
        $Configuration.EffectiveConfiguration
    }
    else {
        $Configuration
    }

    # The configuration is a dictionary when it comes from JSON and can be an object when a
    # caller builds it by hand. Dot access to a missing key throws under strict mode.
    $readValue = {
        param ([AllowNull()][object]$Source, [string]$Key)
        if ($null -eq $Source) { return $null }
        if ($Source -is [System.Collections.IDictionary]) {
            if ($Source.Contains($Key)) { return ,$Source[$Key] }
            return $null
        }
        $property = $Source.PSObject.Properties[$Key]
        if ($null -ne $property) { return ,$property.Value }
        return $null
    }

    $identitySection = & $readValue $effective 'Identity'
    $suffixes = New-Object System.Collections.Generic.List[string]
    $candidates = New-Object System.Collections.Generic.List[object]
    $configuredList = & $readValue $identitySection 'administrativeAccountSuffixes'
    if ($null -ne $configuredList) {
        if ($configuredList -is [string]) {
            $candidates.Add($configuredList)
        }
        elseif ($configuredList -is [System.Collections.IEnumerable]) {
            foreach ($item in $configuredList) { $candidates.Add($item) }
        }
    }
    $candidates.Add((& $readValue $identitySection 'administrativeAccountSuffix'))
    foreach ($candidate in $candidates) {
        if ($candidate -isnot [string]) { continue }
        $suffix = $candidate.Trim()
        if ([string]::IsNullOrWhiteSpace($suffix)) { continue }
        $known = $false
        foreach ($existing in $suffixes) {
            if ([string]::Equals($existing, $suffix, [StringComparison]::OrdinalIgnoreCase)) { $known = $true; break }
        }
        if (-not $known) { $suffixes.Add($suffix) }
    }

    $shortName = ''
    if (-not [string]::IsNullOrWhiteSpace($AccountName)) {
        $shortName = ([string]$AccountName -split '\\')[-1].Trim()
        # A user principal name carries the suffix before the '@'.
        $atIndex = $shortName.IndexOf('@')
        if ($atIndex -gt 0) { $shortName = $shortName.Substring(0, $atIndex) }
    }
    $matchedSuffix = $null
    if (-not [string]::IsNullOrWhiteSpace($shortName)) {
        foreach ($suffix in $suffixes) {
            if ($shortName.Length -gt $suffix.Length -and
                $shortName.EndsWith($suffix, [StringComparison]::OrdinalIgnoreCase)) {
                $matchedSuffix = $suffix
                break
            }
        }
    }

    return [pscustomobject]@{
        AccountName             = $shortName
        Suffixes                = [string[]]$suffixes.ToArray()
        IsAdministrativeAccount = ($null -ne $matchedSuffix)
        MatchedSuffix           = $matchedSuffix
    }
}
