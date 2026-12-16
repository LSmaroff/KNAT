function Assert-KNATAdministrativeSession {
    <#
    .SYNOPSIS
        Stops a state-changing command unless KNAT runs elevated under an administrative account.

    .DESCRIPTION
        Throws an error record with the FullyQualifiedErrorId KNAT_ADMIN_ACCOUNT_REQUIRED when
        the process account does not end with a configured administrative suffix, and
        KNAT_ELEVATION_REQUIRED when it does but the process is not elevated. Returns the
        identity context otherwise. Performs no network activity.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][AllowNull()][object]$Configuration,
        [AllowNull()][object]$IdentityContext
    )

    # The gate only reads the local identity. A caller's -WhatIf must not reach the read-only
    # CIM method calls of the identity check, which would then be skipped with a What if line.
    $WhatIfPreference = $false

    if ($null -eq $Configuration) {
        $Configuration = Get-KNATConfiguration
    }
    if ($null -eq $IdentityContext) {
        $IdentityContext = Get-KNATIdentityContext -Configuration $Configuration
    }

    $processIdentity = [string](Get-KNATObjectPropertyValue -InputObject $IdentityContext -Name 'ProcessIdentity')
    $match = Get-KNATAdministrativeAccountMatch -AccountName $processIdentity -Configuration $Configuration
    $isAdministrativeAccount = $match.IsAdministrativeAccount
    $administrativeProperty = $IdentityContext.PSObject.Properties['IsAdministrativeAccount']
    if ($null -ne $administrativeProperty) {
        # Only the Boolean value true passes: text such as 'false' must never open the gate.
        $isAdministrativeAccount = ($administrativeProperty.Value -is [bool] -and $administrativeProperty.Value)
    }
    $elevatedValue = Get-KNATObjectPropertyValue -InputObject $IdentityContext -Name 'IsElevated'
    $isElevated = ($elevatedValue -is [bool] -and $elevatedValue)

    $suffixText = if ($match.Suffixes.Count -gt 0) { $match.Suffixes -join ' or ' } else { '(none configured)' }
    $accountText = if ([string]::IsNullOrWhiteSpace($processIdentity)) { 'the current account' } else { $processIdentity }

    if (-not $isAdministrativeAccount) {
        $message = 'This action needs an administrative account. KNAT is running as {0}, and administrative account names end with {1}. Sign in with your administrative account and start KNAT again.' -f $accountText, $suffixText
        $exception = New-Object System.UnauthorizedAccessException -ArgumentList $message
        throw (New-Object System.Management.Automation.ErrorRecord -ArgumentList @(
                $exception, 'KNAT_ADMIN_ACCOUNT_REQUIRED',
                [System.Management.Automation.ErrorCategory]::PermissionDenied, $accountText))
    }
    if (-not $isElevated) {
        $message = 'This action needs an elevated session. KNAT is running as the administrative account {0} (names ending with {1}) but is not elevated. Close KNAT and start it with Run as administrator.' -f $accountText, $suffixText
        $exception = New-Object System.UnauthorizedAccessException -ArgumentList $message
        throw (New-Object System.Management.Automation.ErrorRecord -ArgumentList @(
                $exception, 'KNAT_ELEVATION_REQUIRED',
                [System.Management.Automation.ErrorCategory]::PermissionDenied, $accountText))
    }

    return $IdentityContext
}
