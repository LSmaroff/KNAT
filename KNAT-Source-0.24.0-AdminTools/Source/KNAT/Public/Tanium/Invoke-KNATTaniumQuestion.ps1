function Invoke-KNATTaniumQuestion {
    <#
    .SYNOPSIS
        Asks a live Tanium question: the named endpoints run one allowed sensor and answer.

    .DESCRIPTION
        Unlike the cached reads, a live question makes endpoints do work: the Tanium Server issues
        a question and the endpoints run the sensor. KNAT therefore:
        - needs the Tanium API gate and Tanium.api.allowLiveQuestions (shipped false) to be the
          Boolean value true (KNAT_TANIUM_LIVE_QUESTIONS_DISABLED);
        - accepts only a sensor on Tanium.api.liveQuestion.sensorAllowList (shipped empty;
          KNAT_TANIUM_SENSOR_NOT_ALLOWED) and only sensors without parameters;
        - accepts at most Tanium.api.liveQuestion.maximumTargets computers, never more than 25
          (KNAT_TANIUM_TOO_MANY_NAMES);
        - asks for confirmation (ConfirmImpact High): with the default $ConfirmPreference the
          prompt appears unless -Confirm:$false is passed. -WhatIf sends nothing and writes no
          record;
        - records the question as its own operation category, TaniumLiveQuestion, marked
          StateChanging (nothing is changed on the endpoints; every result has Changed = $false).

        The question is issued once and never retried. It cannot be cancelled once issued: only
        KNAT's waiting can be stopped (Stop-KNATOperation, Ctrl+C), and the question continues on
        the Tanium Server until it expires.

        Waiting is bounded three ways: the documented source.ts options expectedCount (the number
        of computers), stableWaitTime (-StableWaitSeconds) and maxWaitTime (sent no longer than
        the time left and within the request timeout), and KNAT's own deadline
        (-MaximumWaitSeconds) as the safety net. KNAT polls the same collection with the refresh
        cursor every Tanium.api.liveQuestion.pollIntervalSeconds and reports the collection
        progress (collectionInfo) in the operation's progress records. The exact meaning of
        expectedCount, stableWaitTime and maxWaitTime is not described in the Tanium Gateway User
        Guide and was not verified against a real Tanium server.

        Output: KNAT.Tanium.QuestionResult rows, one per computer (one per answering endpoint
        when a short name matches several), with Status Responded, NoResponse or Cancelled.
    .PARAMETER ComputerName
        The computers to ask (host names or FQDNs). Blank entries and duplicates are ignored.
    .PARAMETER Sensor
        The sensor name; it must be on Tanium.api.liveQuestion.sensorAllowList.
    .PARAMETER StableWaitSeconds
        Seconds without new answers after which Tanium may consider the collection stable;
        defaults to (and cannot exceed) Tanium.api.liveQuestion.stableWaitSeconds.
    .PARAMETER MaximumWaitSeconds
        KNAT's deadline for the whole wait; defaults to (and cannot exceed)
        Tanium.api.liveQuestion.maximumWaitSeconds.
    .PARAMETER ApiToken
        The Tanium API token (token-...) as a SecureString. When omitted, a token saved with
        Save-KNATTaniumApiToken is used if Tanium.api.allowTokenPersistence is true.
    .PARAMETER ClientCertificate
        The client certificate to present (SmartCard mode only).
    .PARAMETER TimeoutSeconds
        Timeout of each request; defaults to Tanium.api.requestTimeoutSeconds.
    .PARAMETER SecretRoot
        Folder of the saved token. Defaults to %LOCALAPPDATA%\KNAT\Secrets.
    .PARAMETER OperationRoot
        Folder of the operation records. Defaults to the KNAT Operations folder.
    .EXAMPLE
        # Only when allowLiveQuestions is true and 'Computer Name' is on the allow-list:
        Invoke-KNATTaniumQuestion -ComputerName 'PC1' -Sensor 'Computer Name' -ApiToken $token
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyString()]
        [string[]]$ComputerName,

        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyString()]
        [string]$Sensor,

        [ValidateRange(1, 120)]
        [int]$StableWaitSeconds,

        [ValidateRange(10, 600)]
        [int]$MaximumWaitSeconds,

        [AllowNull()]
        [object]$Configuration,

        [AllowNull()]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate,

        [ValidateRange(5, 300)]
        [int]$TimeoutSeconds = 60,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$OperationRoot
    )

    if ($null -eq $Configuration) {
        $Configuration = Get-KNATConfiguration
    }
    $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
    Assert-KNATTaniumApiGate -Settings $settings -LiveQuestion
    if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) {
        $TimeoutSeconds = [int]$settings.RequestTimeoutSeconds
    }
    $stable = if ($PSBoundParameters.ContainsKey('StableWaitSeconds')) { $StableWaitSeconds } else { 0 }
    $maximum = if ($PSBoundParameters.ContainsKey('MaximumWaitSeconds')) { $MaximumWaitSeconds } else { 0 }
    $question = Resolve-KNATTaniumQuestionRequest -Settings $settings -ComputerName $ComputerName -Sensor $Sensor `
        -StableWaitSeconds $stable -MaximumWaitSeconds $maximum
    $requestContext = New-KNATTaniumRequestContext -Settings $settings -ApiToken $ApiToken `
        -ClientCertificate $ClientCertificate -TimeoutSeconds $TimeoutSeconds -SecretRoot $SecretRoot

    $targetText = '{0} endpoint(s) on {1}' -f @($question.Targets).Count, $settings.ServerHost
    $actionText = "Ask a live Tanium question with sensor '{0}'. Endpoints run the sensor; the question cannot be cancelled once it is issued." -f $question.Sensor
    if (-not $PSCmdlet.ShouldProcess($targetText, $actionText)) {
        return
    }

    $connection = @{
        Settings        = $settings
        ApiToken        = $requestContext.Request.ApiToken
        TimeoutSeconds  = $TimeoutSeconds
        SavedCredential = ($requestContext.TokenSource -eq 'Saved')
    }
    if ($null -ne $requestContext.ClientCertificate) {
        $connection['ClientCertificate'] = $requestContext.ClientCertificate
    }
    $state = Start-KNATTaniumQuestion @connection -ComputerName $question.Targets -Sensor $question.Sensor `
        -StableWaitSeconds $question.StableWaitSeconds -MaximumWaitSeconds $question.MaximumWaitSeconds -OperationRoot $OperationRoot
    return (Wait-KNATTaniumQuestion @connection -State $state)
}
