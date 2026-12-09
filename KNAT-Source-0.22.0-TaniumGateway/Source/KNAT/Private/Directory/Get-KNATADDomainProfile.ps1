function Get-KNATADDomainProfile {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()][string]$Name,
        [AllowNull()][object]$Configuration
    )

    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) {
        $Configuration.EffectiveConfiguration
    } else { $Configuration }

    $profiles = @($effective.ActiveDirectory.domainProfiles)
    if ([string]::IsNullOrWhiteSpace($Name)) {
        $Name = [string]$effective.ActiveDirectory.defaultDomainProfile
    }
    if ([string]::IsNullOrWhiteSpace($Name)) {
        throw 'No Active Directory domain profile was specified or configured as the default.'
    }

    # Profiles loaded from JSON are ordered dictionaries; a hand-built -Configuration can
    # use objects. 'server' and 'preferredProvider' are optional, and strict mode throws
    # on dot access to a missing key, so every profile key is read through this reader.
    $readProfileValue = {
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

    $matches = @($profiles | Where-Object {
        [string]::Equals([string](& $readProfileValue $_ 'name'), $Name, [StringComparison]::OrdinalIgnoreCase)
    })
    if ($matches.Count -ne 1) {
        throw "Active Directory domain profile '$Name' was not found uniquely."
    }
    $profile = $matches[0]
    if (-not [bool](& $readProfileValue $profile 'enabled')) {
        throw "Active Directory domain profile '$Name' is disabled."
    }

    $domain = [string](& $readProfileValue $profile 'domain')
    $server = [string](& $readProfileValue $profile 'server')
    if ([string]::IsNullOrWhiteSpace($server)) { $server = $domain }
    $preferredProvider = [string](& $readProfileValue $profile 'preferredProvider')
    if ([string]::IsNullOrWhiteSpace($preferredProvider)) {
        $preferredProvider = [string]$effective.ActiveDirectory.defaultProvider
    }

    $result = [pscustomobject]@{
        SchemaVersion     = '1.0'
        Name              = [string](& $readProfileValue $profile 'name')
        Domain            = $domain
        Server            = $server
        SearchBase        = [string](& $readProfileValue $profile 'searchBase')
        Enabled           = $true
        PreferredProvider = $preferredProvider
        ResultLimit       = [int]$effective.ActiveDirectory.defaultResultLimit
        MaximumResultLimit = [int]$effective.ActiveDirectory.maximumResultLimit
        ServerTimeLimitSeconds = [int]$effective.ActiveDirectory.serverTimeLimitSeconds
        ClientTimeoutSeconds = [int]$effective.ActiveDirectory.clientTimeoutSeconds
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.AD.DomainProfile')
    return $result
}
