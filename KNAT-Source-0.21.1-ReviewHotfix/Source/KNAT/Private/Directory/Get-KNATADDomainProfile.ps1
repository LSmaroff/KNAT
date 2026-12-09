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

    $matches = @($profiles | Where-Object {
        [string]::Equals([string]$_.name, $Name, [StringComparison]::OrdinalIgnoreCase)
    })
    if ($matches.Count -ne 1) {
        throw "Active Directory domain profile '$Name' was not found uniquely."
    }
    $profile = $matches[0]
    if (-not [bool]$profile.enabled) {
        throw "Active Directory domain profile '$Name' is disabled."
    }

    $server = if ([string]::IsNullOrWhiteSpace([string]$profile.server)) {
        [string]$profile.domain
    } else { [string]$profile.server }
    $preferredProvider = if ([string]::IsNullOrWhiteSpace([string]$profile.preferredProvider)) {
        [string]$effective.ActiveDirectory.defaultProvider
    } else { [string]$profile.preferredProvider }

    $result = [pscustomobject]@{
        SchemaVersion     = '1.0'
        Name              = [string]$profile.name
        Domain            = [string]$profile.domain
        Server            = $server
        SearchBase        = [string]$profile.searchBase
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
