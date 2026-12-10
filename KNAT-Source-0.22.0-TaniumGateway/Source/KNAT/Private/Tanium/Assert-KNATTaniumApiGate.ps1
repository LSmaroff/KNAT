function Assert-KNATTaniumApiGate {
    <#
    .SYNOPSIS
        Throws the KNAT failure for a closed Tanium gate or a missing server URL.

    .DESCRIPTION
        Checks, in this order: the API gate (KNAT_TANIUM_DISABLED), then the live-question gate
        (-LiveQuestion, KNAT_TANIUM_LIVE_QUESTIONS_DISABLED) or the token-persistence gate
        (-TokenPersistence, KNAT_TANIUM_TOKEN_PERSISTENCE_DISABLED), then a usable serverUrl
        (KNAT_TANIUM_NOT_CONFIGURED). It runs before any network activity, token handling or
        operation record.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [switch]$LiveQuestion,

        [switch]$TokenPersistence
    )

    if (-not $Settings.GateOpen) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_DISABLED' -Category 'Configuration' `
                -Message ("Tanium Gateway integration is disabled in the effective configuration: {0} The API needs both Tanium.enabled and Tanium.api.enabled set to true." -f $Settings.DisabledReason))
    }
    if ($LiveQuestion -and -not $Settings.LiveQuestionsAllowed) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_LIVE_QUESTIONS_DISABLED' -Category 'Configuration' `
                -Message 'Live Tanium questions are disabled: Tanium.api.allowLiveQuestions is not the Boolean value true.')
    }
    if ($TokenPersistence -and -not $Settings.TokenPersistenceAllowed) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_TOKEN_PERSISTENCE_DISABLED' -Category 'Configuration' `
                -Message 'Saving a Tanium API token is disabled: Tanium.api.allowTokenPersistence is not the Boolean value true.')
    }
    if ($null -ne $Settings.ServerUrlProblem) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_NOT_CONFIGURED' -Category 'Configuration' `
                -Message ("The Tanium server is not configured correctly. {0}" -f $Settings.ServerUrlProblem))
    }
    if ([string]::IsNullOrEmpty($Settings.ServerUrl)) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_NOT_CONFIGURED' -Category 'Configuration' `
                -Message 'The Tanium server is not configured. Set Tanium.api.serverUrl to https://<Tanium Server FQDN> in the user configuration.')
    }
}
