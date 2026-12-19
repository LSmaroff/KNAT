function Get-KNATTaniumProvider {
    <#
    .SYNOPSIS
        Reports the local Tanium Gateway API state without contacting Tanium.

    .DESCRIPTION
        Shows whether the Tanium API gate is open (Tanium.enabled and Tanium.api.enabled both
        Boolean true), whether live questions and token persistence are allowed, the configured
        server, the client-certificate mode, the sensor allow-list, and whether a saved API token
        exists and would be used. The saved token is never decrypted: only its envelope metadata is
        read. This command performs no network activity and does not throw when the gate is
        closed; it reports State Disabled.

        State is Disabled (gate closed), NotConfigured (gate open, Tanium.api.serverUrl empty or
        unusable) or Ready.
    .PARAMETER Configuration
        A KNAT.Configuration object or an effective configuration dictionary. Defaults to
        Get-KNATConfiguration.
    .PARAMETER SecretRoot
        Folder of the saved token. Defaults to %LOCALAPPDATA%\KNAT\Secrets. Must be an absolute
        local path.
    .EXAMPLE
        Get-KNATTaniumProvider
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [object]$Configuration,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    if ($null -eq $Configuration) {
        $Configuration = Get-KNATConfiguration
    }
    $settings = Get-KNATTaniumApiSettings -Configuration $Configuration

    $state = 'Ready'
    $reason = 'The Tanium Gateway API is enabled and a server is configured.'
    if (-not $settings.GateOpen) {
        $state = 'Disabled'
        $reason = $settings.DisabledReason
    }
    elseif ($null -ne $settings.ServerUrlProblem) {
        $state = 'NotConfigured'
        $reason = $settings.ServerUrlProblem
    }
    elseif ([string]::IsNullOrEmpty($settings.ServerUrl)) {
        $state = 'NotConfigured'
        $reason = 'Tanium.api.serverUrl is empty.'
    }

    try {
        $savedTokenState = (Get-KNATTaniumSavedTokenState -Settings $settings -SecretRoot $SecretRoot).State
    }
    catch {
        # An invalid -SecretRoot is the caller's input error. Without one, a missing local
        # application data folder must not make the state report fail.
        if (-not [string]::IsNullOrWhiteSpace($SecretRoot)) {
            throw
        }
        $savedTokenState = 'Unreadable'
    }

    $tokenExpiry = $null
    try {
        $tokenExpiry = Get-KNATTaniumApiTokenExpiration -Configuration $Configuration -SecretRoot $SecretRoot
    }
    catch {
        if (-not [string]::IsNullOrWhiteSpace($SecretRoot)) {
            throw
        }
        $tokenExpiry = Get-KNATTaniumTokenExpiryState -ExpiresOn $null -WarningDays $settings.TokenExpiryWarningDays
    }

    $result = [pscustomobject]@{
        SchemaVersion               = '1.0'
        State                       = $state
        Reason                      = $reason
        TaniumEnabled               = $settings.TaniumEnabled
        ApiEnabled                  = $settings.ApiEnabled
        GateOpen                    = $settings.GateOpen
        LiveQuestionsAllowed        = $settings.LiveQuestionsAllowed
        TokenPersistenceAllowed     = $settings.TokenPersistenceAllowed
        ServerUrl                   = $settings.ServerUrl
        ServerHost                  = $settings.ServerHost
        GraphqlUri                  = $settings.GraphqlUri
        ClientCertificateMode       = $settings.ClientCertificateMode
        ClientCertificateThumbprint = $settings.ClientCertificateThumbprint
        SensorAllowList             = @($settings.SensorAllowList)
        SavedTokenState             = $savedTokenState
        TokenExpiryState            = [string]$tokenExpiry.State
        TokenExpiresOn              = $tokenExpiry.ExpiresOn
        TokenDaysRemaining          = $tokenExpiry.DaysRemaining
        TokenExpiryMessage          = [string]$tokenExpiry.Message
        NetworkActivityPerformed    = $false
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.Provider')
    return $result
}
