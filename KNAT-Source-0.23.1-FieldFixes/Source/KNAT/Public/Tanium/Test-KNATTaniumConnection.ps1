function Test-KNATTaniumConnection {
    <#
    .SYNOPSIS
        Tests the connection to Tanium Gateway and shows who the API token belongs to.

    .DESCRIPTION
        Sends the read-only query KnatConnectionTest (now, currentUserContext) to
        https://<server>/plugin/products/gateway/graphql and reports the server time, the user and
        the persona of the token. Writes no operation record.

        Before any network activity the command checks, and throws for: the Tanium API gate
        (KNAT_TANIUM_DISABLED), Tanium.api.serverUrl (KNAT_TANIUM_NOT_CONFIGURED), the token
        (KNAT_TANIUM_TOKEN_REQUIRED, KNAT_TANIUM_TOKEN_FORMAT, saved-token errors) and the client
        certificate (KNAT_TANIUM_CLIENT_CERT_*). A failure reported by the server or the network
        does not throw: the result has Succeeded = $false, a State and the KNAT error code.

        When the token uses the default persona, a warning recommends a persona limited to
        submitting only query requests. KNAT cannot prove that a persona is read-only without
        sending a change request, and it never sends one.

        Smart-card (CAC/PIV) client certificates: Windows shows the PIN prompt during the TLS
        handshake. This was not tested against a real Tanium Server.
    .PARAMETER ApiToken
        The Tanium API token (token-...) as a SecureString. When omitted, a token saved with
        Save-KNATTaniumApiToken is used if Tanium.api.allowTokenPersistence is true.
    .PARAMETER ClientCertificate
        The client certificate to present (SmartCard mode only). See
        Get-KNATTaniumClientCertificate.
    .PARAMETER TimeoutSeconds
        Request timeout; defaults to Tanium.api.requestTimeoutSeconds.
    .PARAMETER SecretRoot
        Folder of the saved token. Defaults to %LOCALAPPDATA%\KNAT\Secrets.
    .EXAMPLE
        $token = Read-Host -AsSecureString -Prompt 'Tanium API token'
        Test-KNATTaniumConnection -ApiToken $token
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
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
        [string]$SecretRoot
    )

    if ($null -eq $Configuration) {
        $Configuration = Get-KNATConfiguration
    }
    $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
    Assert-KNATTaniumApiGate -Settings $settings
    if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) {
        $TimeoutSeconds = [int]$settings.RequestTimeoutSeconds
    }
    $token = Resolve-KNATTaniumApiToken -Settings $settings -ApiToken $ApiToken -SecretRoot $SecretRoot
    $certificate = Resolve-KNATTaniumClientCertificate -Settings $settings -ClientCertificate $ClientCertificate

    $stateByCode = @{
        KNAT_TANIUM_TOKEN_REJECTED      = 'TokenRejected'
        KNAT_TANIUM_FORBIDDEN           = 'Forbidden'
        KNAT_TANIUM_GATEWAY_NOT_FOUND   = 'GatewayNotFound'
        KNAT_TANIUM_GATEWAY_UNAVAILABLE = 'GatewayUnavailable'
        KNAT_TANIUM_BUSY                = 'Busy'
        KNAT_TANIUM_TLS_TRUST           = 'TlsTrustFailure'
        KNAT_TANIUM_TLS_HANDSHAKE       = 'TlsHandshakeFailure'
        KNAT_TANIUM_REDIRECT_REFUSED    = 'RedirectRefused'
        KNAT_TANIUM_UNREACHABLE         = 'Unreachable'
        KNAT_TANIUM_TIMEOUT             = 'Timeout'
        KNAT_TANIUM_INVALID_RESPONSE    = 'InvalidResponse'
        KNAT_TANIUM_RESULT_TOO_LARGE    = 'InvalidResponse'
        KNAT_TANIUM_SCHEMA_MISMATCH     = 'SchemaMismatch'
    }

    $warnings = New-Object System.Collections.Generic.List[string]
    $succeeded = $false
    $state = 'Failed'
    $errorCode = $null
    $errorMessage = $null
    $serverTime = $null
    $latencyMs = $null
    $userId = $null
    $userName = $null
    $displayName = $null
    $personaId = $null
    $personaName = $null
    $defaultPersona = $null

    $request = @{
        Settings        = $settings
        QueryName       = 'KnatConnectionTest'
        ApiToken        = $token.ApiToken
        TimeoutSeconds  = $TimeoutSeconds
        SavedCredential = ($token.TokenSource -eq 'Saved')
    }
    if ($null -ne $certificate) {
        $request['ClientCertificate'] = $certificate
    }
    try {
        $response = Invoke-KNATTaniumGraphQL @request
        $latencyMs = $response.DurationMs
        foreach ($warning in @($response.Warnings)) {
            $warnings.Add([string]$warning)
        }
        $context = Get-KNATTaniumJsonValue -InputObject $response.Data -Path 'currentUserContext'
        $serverTime = ConvertTo-KNATTaniumDateTime -Value (Get-KNATTaniumJsonValue -InputObject $response.Data -Path 'now')
        if ($null -eq $context) {
            $state = 'InvalidResponse'
            $errorCode = 'KNAT_TANIUM_INVALID_RESPONSE'
            $errorMessage = 'Tanium Gateway answered, but did not return the current user context.'
        }
        else {
            $readText = {
                param($Value)
                if ($null -eq $Value) { return $null }
                return Protect-KNATTaniumText -Text ([string]$Value)
            }
            $userId = & $readText (Get-KNATTaniumJsonValue -InputObject $context -Path 'user.id')
            $userName = & $readText (Get-KNATTaniumJsonValue -InputObject $context -Path 'user.username')
            $displayName = & $readText (Get-KNATTaniumJsonValue -InputObject $context -Path 'user.displayName')
            $personaId = & $readText (Get-KNATTaniumJsonValue -InputObject $context -Path 'persona.id')
            $personaName = & $readText (Get-KNATTaniumJsonValue -InputObject $context -Path 'persona.name')
            # A null persona, or a persona with a null id, is the default persona.
            $defaultPersona = [string]::IsNullOrEmpty($personaId)
            $succeeded = $true
            $state = 'Connected'
            if ($defaultPersona) {
                $warnings.Add("The token uses the default persona. Tanium recommends a persona limited to submitting only query requests for integrations such as KNAT (Tanium Gateway User Guide, 'Create a persona limited to submitting only query requests').")
            }
        }
    }
    catch {
        $failure = $_
        $code = [string]$failure.FullyQualifiedErrorId
        if ($code -notlike 'KNAT_TANIUM_*' -or $code -eq 'KNAT_TANIUM_QUERY_REFUSED') {
            throw
        }
        $errorCode = $code
        $errorMessage = Protect-KNATTaniumText -Text ([string]$failure.Exception.Message)
        $state = if ($stateByCode.ContainsKey($code)) { $stateByCode[$code] } else { 'Failed' }
    }

    foreach ($warning in $warnings) {
        Write-Warning $warning
    }

    $result = [pscustomobject]@{
        SchemaVersion               = '1.0'
        Succeeded                   = [bool]$succeeded
        State                       = $state
        Server                      = $settings.ServerHost
        ServerTime                  = $serverTime
        LatencyMs                   = $latencyMs
        UserId                      = $userId
        UserName                    = $userName
        DisplayName                 = $displayName
        PersonaId                   = $personaId
        PersonaName                 = $personaName
        DefaultPersona              = $defaultPersona
        TokenSource                 = $token.TokenSource
        ClientCertificateThumbprint = if ($null -ne $certificate) { $certificate.Thumbprint } else { $null }
        ErrorCode                   = $errorCode
        ErrorMessage                = $errorMessage
        Warnings                    = $warnings.ToArray()
        RetrievedAt                 = [datetimeoffset]::UtcNow
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ConnectionTest')
    return $result
}
