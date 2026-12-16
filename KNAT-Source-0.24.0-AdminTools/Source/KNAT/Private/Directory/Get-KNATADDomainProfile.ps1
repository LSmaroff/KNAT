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

    # The automatic profile uses the domain of the signed-in user, so Active Directory names
    # and searches work without editing the settings. It is used when no profiles are
    # configured at all, and when it is asked for by name ('Automatic', as the AD domain
    # picker does) unless a configured profile has that name.
    $newAutomaticProfile = {
        param ([string]$Reason)
        $automaticDomain = [string](Get-KNATAutomaticADDomain)
        if ([string]::IsNullOrWhiteSpace($automaticDomain)) {
            throw "$Reason, and this computer and user are not in a domain."
        }
        $automaticDomain = $automaticDomain.Trim().TrimEnd('.').ToLowerInvariant()
        if ($automaticDomain -notmatch '^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$') {
            throw "$Reason, and the domain name '$automaticDomain' cannot be used."
        }
        $automatic = [pscustomobject]@{
            SchemaVersion          = '1.0'
            Name                   = 'Automatic'
            Domain                 = $automaticDomain
            Server                 = $automaticDomain
            SearchBase             = (@($automaticDomain.Split('.') | ForEach-Object { 'DC=' + $_ }) -join ',')
            Enabled                = $true
            PreferredProvider      = [string]$effective.ActiveDirectory.defaultProvider
            ResultLimit            = [int]$effective.ActiveDirectory.defaultResultLimit
            MaximumResultLimit     = [int]$effective.ActiveDirectory.maximumResultLimit
            ServerTimeLimitSeconds = [int]$effective.ActiveDirectory.serverTimeLimitSeconds
            ClientTimeoutSeconds   = [int]$effective.ActiveDirectory.clientTimeoutSeconds
        }
        $automatic.PSObject.TypeNames.Insert(0, 'KNAT.AD.DomainProfile')
        return $automatic
    }

    if ([string]::IsNullOrWhiteSpace($Name)) {
        $Name = [string]$effective.ActiveDirectory.defaultDomainProfile
    }
    if ([string]::IsNullOrWhiteSpace($Name)) {
        if ($profiles.Count -eq 0) {
            return (& $newAutomaticProfile 'No Active Directory domain profile was specified or configured as the default')
        }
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
    if ($matches.Count -eq 0 -and [string]::Equals($Name, 'Automatic', [StringComparison]::OrdinalIgnoreCase)) {
        return (& $newAutomaticProfile "The automatic Active Directory domain profile was requested")
    }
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
