function Get-KNATADDomainChoice {
    <#
    .SYNOPSIS
        Lists the Active Directory domains the AD domain picker offers.
    .DESCRIPTION
        Returns this computer's own domain first (profile name 'Automatic'), when the
        signed-in user is in a domain, then every enabled profile in
        ActiveDirectory.domainProfiles. Each choice has Name (the -DomainProfile value),
        Domain, Label, and IsDefault. The default is the configured defaultDomainProfile,
        or else the first choice. A configured profile named 'Automatic' replaces the
        automatic choice.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([AllowNull()][object]$Configuration)

    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) {
        $Configuration.EffectiveConfiguration
    } else { $Configuration }

    $readValue = {
        param ([AllowNull()][object]$Source, [string]$Key)
        if ($null -eq $Source) { return $null }
        if ($Source -is [System.Collections.IDictionary]) {
            if ($Source.Contains($Key)) { return $Source[$Key] }
            return $null
        }
        $property = $Source.PSObject.Properties[$Key]
        if ($null -ne $property) { return $property.Value }
        return $null
    }

    $choices = New-Object System.Collections.Generic.List[object]
    $configured = New-Object System.Collections.Generic.List[object]
    foreach ($profile in @($effective.ActiveDirectory.domainProfiles)) {
        if ($null -eq $profile -or -not [bool](& $readValue $profile 'enabled')) { continue }
        $name = [string](& $readValue $profile 'name')
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        $domain = [string](& $readValue $profile 'domain')
        $configured.Add([pscustomobject]@{ Name = $name; Domain = $domain; Label = ('{0} ({1})' -f $name, $domain); IsDefault = $false })
    }

    $hasAutomaticName = @($configured | Where-Object { [string]::Equals($_.Name, 'Automatic', [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
    if (-not $hasAutomaticName) {
        $automaticDomain = [string](Get-KNATAutomaticADDomain)
        if (-not [string]::IsNullOrWhiteSpace($automaticDomain)) {
            $automaticDomain = $automaticDomain.Trim().TrimEnd('.').ToLowerInvariant()
            $choices.Add([pscustomobject]@{ Name = 'Automatic'; Domain = $automaticDomain; Label = ('{0} (this computer)' -f $automaticDomain); IsDefault = $false })
        }
    }
    foreach ($choice in $configured) { $choices.Add($choice) }
    if ($choices.Count -eq 0) { return @() }

    $defaultName = [string]$effective.ActiveDirectory.defaultDomainProfile
    $default = $null
    if (-not [string]::IsNullOrWhiteSpace($defaultName)) {
        $default = @($choices | Where-Object { [string]::Equals($_.Name, $defaultName, [StringComparison]::OrdinalIgnoreCase) }) | Select-Object -First 1
    }
    if ($null -eq $default) { $default = $choices[0] }
    $default.IsDefault = $true
    foreach ($choice in $choices) { $choice.PSObject.TypeNames.Insert(0, 'KNAT.AD.DomainChoice') }
    return $choices.ToArray()
}
