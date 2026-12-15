function Get-KNATIdentityContext {
    <#
    .SYNOPSIS
        Returns the current KNAT process and interactive-session identity context.

    .DESCRIPTION
        Compares the current PowerShell process identity with the interactive
        Windows identity associated with the process session. Direct elevated
        sessions can be identified immediately. Mapping an elevated adw account
        to a different standard-user identity remains unavailable until an
        organization-approved mapping rule is configured.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()][object]$Configuration
    )

    $isWindows = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)
    $processSessionId = [Diagnostics.Process]::GetCurrentProcess().SessionId
    $processIdentity = [Environment]::UserName
    $isElevated = $false

    if ($isWindows) {
        try {
            $windowsIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
            $processIdentity = $windowsIdentity.Name
            $principal = New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList $windowsIdentity
            $isElevated = $principal.IsInRole(
                [Security.Principal.WindowsBuiltInRole]::Administrator
            )
        }
        catch {
            $isElevated = $false
        }
    }

    if ($null -eq $Configuration) {
        $Configuration = Get-KNATConfiguration
    }
    $effectiveConfiguration = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) {
        $Configuration.EffectiveConfiguration
    }
    else {
        $Configuration
    }

    $mappingMode = [string]$effectiveConfiguration.Identity.mappingMode
    $administrativeSuffix = [string]$effectiveConfiguration.Identity.administrativeAccountSuffix
    $allowDirect = [bool]$effectiveConfiguration.Identity.allowDirectAdministrativeSession
    $requireVerified = [bool]$effectiveConfiguration.Identity.requireVerifiedAssociationForPrivilegedActions

    $interactive = Get-KNATInteractiveIdentity -SessionId $processSessionId
    $interactiveIdentity = [string]$interactive.IdentityName
    $sameIdentity = (
        -not [string]::IsNullOrWhiteSpace($interactiveIdentity) -and
        [string]::Equals(
            $processIdentity,
            $interactiveIdentity,
            [StringComparison]::OrdinalIgnoreCase
        )
    )

    $accountName = ($processIdentity -split '\\')[-1]
    $administrativeSuffixMatch = (
        -not [string]::IsNullOrWhiteSpace($administrativeSuffix) -and
        $accountName.EndsWith($administrativeSuffix, [StringComparison]::OrdinalIgnoreCase)
    )

    $associationState = 'AssociationUnknown'
    $reason = 'The relationship between the process and interactive identities could not be verified.'
    $privilegedOperationsAllowed = $false

    if (-not $isWindows) {
        $associationState = 'UnsupportedPlatform'
        $reason = 'Identity association is supported only on Windows.'
    }
    elseif ([string]::IsNullOrWhiteSpace($interactiveIdentity)) {
        $associationState = 'NoInteractiveSession'
        $reason = 'No interactive Windows identity could be resolved for this process session.'
    }
    elseif ($sameIdentity -and $isElevated) {
        $associationState = 'DirectAdministrativeSession'
        $reason = 'The elevated process identity matches the interactive session identity.'
        $privilegedOperationsAllowed = ($allowDirect -and $administrativeSuffixMatch)
        if (-not $administrativeSuffixMatch) {
            $reason = 'The direct elevated identity does not match the configured administrative-account suffix.'
        }
    }
    elseif ($sameIdentity) {
        $associationState = 'StandardUserOnly'
        $reason = 'The process identity matches the interactive session but is not elevated.'
    }
    elseif ($isElevated -and $mappingMode -eq 'NotConfigured') {
        $associationState = 'AssociationUnknown'
        $reason = 'An elevated alternate identity is present, but the standard-user-to-adw mapping rule is not configured.'
    }
    elseif (-not $isElevated) {
        $associationState = 'AssociationMismatch'
        $reason = 'The process identity differs from the interactive identity and is not elevated.'
    }

    $result = [pscustomobject]@{
        SchemaVersion               = '1.0'
        ProcessIdentity             = $processIdentity
        InteractiveIdentity         = if ([string]::IsNullOrWhiteSpace($interactiveIdentity)) { $null } else { $interactiveIdentity }
        InteractiveIdentitySource   = $interactive.Source
        ProcessSessionId            = $processSessionId
        InteractiveSessionId        = $interactive.SessionId
        IsWindows                   = $isWindows
        IsElevated                  = $isElevated
        MappingMode                 = $mappingMode
        AdministrativeAccountSuffix = $administrativeSuffix
        AdministrativeSuffixMatch  = $administrativeSuffixMatch
        AssociationState            = $associationState
        SmartCardEvidenceState      = 'NotEvaluated'
        PrivilegedOperationsAllowed = $privilegedOperationsAllowed
        Reason                      = $reason
        DetectionWarnings           = @($interactive.Errors)
        CollectedAt                 = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.IdentityContext')
    return $result
}
