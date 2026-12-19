function Get-KNATTaniumApiSettings {
    <#
    .SYNOPSIS
        Reads the Tanium Gateway API settings from an effective configuration.

    .DESCRIPTION
        Accepts the KNAT.Configuration wrapper (with EffectiveConfiguration) or the effective
        dictionary itself, as Get-KNATDRAObject does. Values are read through dictionary
        indexers, so a missing key or section never throws under strict mode; a missing or
        non-object Tanium.api section closes the gate. Gates follow the KNAT idiom: only the
        Boolean value true opens a gate.

        Gates:
        - API gate: Tanium.enabled and Tanium.api.enabled are both Boolean true.
        - Live questions: the API gate and Tanium.api.allowLiveQuestions.
        - Token persistence: the API gate and Tanium.api.allowTokenPersistence.

        The serverUrl is checked again here (Test-KNATTaniumServerUrl), because a configuration
        object can be changed in memory after validation. A value that fails the check is
        reported in ServerUrlProblem and never becomes a request URI.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Configuration
    )

    $effective = $Configuration
    if ($null -ne $Configuration -and $Configuration -isnot [System.Collections.IDictionary] -and
        $null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) {
        $effective = $Configuration.EffectiveConfiguration
    }

    $tanium = $null
    if ($effective -is [System.Collections.IDictionary]) {
        $tanium = $effective['Tanium']
    }
    $api = $null
    if ($tanium -is [System.Collections.IDictionary]) {
        $api = $tanium['api']
    }
    $apiIsObject = $api -is [System.Collections.IDictionary]
    $liveQuestion = $null
    if ($apiIsObject) {
        $liveQuestion = $api['liveQuestion']
    }
    $liveQuestionIsObject = $liveQuestion -is [System.Collections.IDictionary]

    # Integer values fall back to the shipped defaults when a key is missing or not a number, so
    # a hand-built configuration object cannot produce a zero timeout or page size.
    $readInteger = {
        param($Section, [string]$Key, [int]$Default, [int]$Minimum, [int]$Maximum)
        $value = 0
        if ($Section -is [System.Collections.IDictionary]) {
            $raw = $Section[$Key]
            if ($null -ne $raw -and ($raw -is [string] -or $raw -isnot [System.Collections.IEnumerable]) -and
                [int]::TryParse([string]$raw, [ref]$value) -and $value -ge $Minimum -and $value -le $Maximum) {
                return $value
            }
        }
        return $Default
    }
    $readBoolean = {
        param($Section, [string]$Key)
        if ($Section -isnot [System.Collections.IDictionary]) {
            return $false
        }
        $raw = $Section[$Key]
        return ($raw -is [bool] -and $raw)
    }

    $taniumEnabled = & $readBoolean $tanium 'enabled'
    $apiEnabled = & $readBoolean $api 'enabled'
    $gateOpen = $taniumEnabled -and $apiEnabled
    $liveQuestionsAllowed = $gateOpen -and (& $readBoolean $api 'allowLiveQuestions')
    $tokenPersistenceAllowed = $gateOpen -and (& $readBoolean $api 'allowTokenPersistence')

    $disabledReason = $null
    if (-not $taniumEnabled) {
        $disabledReason = 'Tanium.enabled is not the Boolean value true.'
    }
    elseif (-not $apiIsObject) {
        $disabledReason = 'Tanium.api is missing or is not an object.'
    }
    elseif (-not $apiEnabled) {
        $disabledReason = 'Tanium.api.enabled is not the Boolean value true.'
    }

    $serverUrl = ''
    $serverHost = ''
    $graphqlUri = ''
    $serverUrlProblem = $null
    if ($apiIsObject) {
        $rawServerUrl = $api['serverUrl']
        $serverUrlProblem = Test-KNATTaniumServerUrl -Value $rawServerUrl
        if ($null -eq $serverUrlProblem -and -not [string]::IsNullOrEmpty([string]$rawServerUrl)) {
            # Normalized form: lower-case scheme, no trailing slash. The host keeps its spelling.
            $serverUrl = 'https://' + ([string]$rawServerUrl).Substring(8).TrimEnd('/')
            $serverHost = ([uri]$serverUrl).Host
            $graphqlUri = $serverUrl + '/plugin/products/gateway/graphql'
        }
    }

    $clientCertificateMode = 'None'
    $clientCertificateThumbprint = ''
    $sensorAllowList = @()
    if ($apiIsObject) {
        if ([string]$api['clientCertificateMode'] -eq 'SmartCard') {
            $clientCertificateMode = 'SmartCard'
        }
        $thumbprintText = [string]$api['clientCertificateThumbprint']
        if ($thumbprintText -match '^[0-9A-Fa-f]{40}$') {
            $clientCertificateThumbprint = $thumbprintText.ToUpperInvariant()
        }
    }
    if ($liveQuestionIsObject -and $liveQuestion['sensorAllowList'] -is [System.Collections.IList]) {
        $sensorAllowList = @(
            foreach ($sensorName in $liveQuestion['sensorAllowList']) {
                if ($sensorName -is [string] -and -not [string]::IsNullOrWhiteSpace($sensorName)) {
                    $sensorName
                }
            }
        )
    }

    $result = [pscustomobject]@{
        SchemaVersion               = '1.0'
        TaniumEnabled               = [bool]$taniumEnabled
        ApiEnabled                  = [bool]$apiEnabled
        GateOpen                    = [bool]$gateOpen
        LiveQuestionsAllowed        = [bool]$liveQuestionsAllowed
        TokenPersistenceAllowed     = [bool]$tokenPersistenceAllowed
        DisabledReason              = $disabledReason
        ServerUrl                   = $serverUrl
        ServerHost                  = $serverHost
        GraphqlUri                  = $graphqlUri
        ServerUrlProblem            = $serverUrlProblem
        RequestTimeoutSeconds       = & $readInteger $api 'requestTimeoutSeconds' 60 5 300
        PageSize                    = & $readInteger $api 'pageSize' 100 1 500
        MaximumResults              = & $readInteger $api 'maximumResults' 500 1 5000
        MaximumLookupNames          = & $readInteger $api 'maximumLookupNames' 25 1 100
        MaximumMembershipGroups     = & $readInteger $api 'maximumMembershipGroups' 100 1 500
        BusyRetryCount              = & $readInteger $api 'busyRetryCount' 1 0 2
        BusyRetryDelaySeconds       = & $readInteger $api 'busyRetryDelaySeconds' 60 10 120
        TokenExpiryWarningDays      = & $readInteger $api 'tokenExpiryWarningDays' 2 0 30
        ClientCertificateMode       = $clientCertificateMode
        ClientCertificateThumbprint = $clientCertificateThumbprint
        LiveQuestionMaximumTargets  = & $readInteger $liveQuestion 'maximumTargets' 25 1 25
        SensorAllowList             = $sensorAllowList
        StableWaitSeconds           = & $readInteger $liveQuestion 'stableWaitSeconds' 10 1 120
        MaximumWaitSeconds          = & $readInteger $liveQuestion 'maximumWaitSeconds' 120 10 600
        PollIntervalSeconds         = & $readInteger $liveQuestion 'pollIntervalSeconds' 5 2 60
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ApiSettings')
    return $result
}
