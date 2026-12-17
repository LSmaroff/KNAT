function ConvertTo-KNATTaniumError {
    <#
    .SYNOPSIS
        Maps a failed HTTP exchange or a GraphQL error to the KNAT_TANIUM_* failure.

    .DESCRIPTION
        Returns (does not throw) the ErrorRecord from New-KNATTaniumFailure. The code table is in
        Documentation\TANIUM-GATEWAY.md, section 10.

        -HttpResponse: transport errors, redirects (only the Location host is named), 401, 403
        (with a clientCertificateMode hint when the mode is None), 404, 502, 503 (busy) and any
        other status. A TLS handshake failure also carries the clientCertificateMode hint.

        -GraphQLError: the first normalized error decides the code. GraphQL codes are compared
        case-insensitively, from extensions.code and argumentErrors[].code. For
        KNAT_TANIUM_FIELD_UNAVAILABLE every error of that kind adds its field to
        Exception.Data['UnavailableFields']. Exception.Data['GraphQLCode'] and ['FieldPath'] keep
        the server's values for callers that need to tell cases apart.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Http')]
    [OutputType([System.Management.Automation.ErrorRecord])]
    param (
        [Parameter(Mandatory, ParameterSetName = 'Http')]
        [object]$HttpResponse,

        [Parameter(Mandatory, ParameterSetName = 'GraphQL')]
        [object[]]$GraphQLError,

        [Parameter(Mandatory)]
        [object]$Settings,

        # The API token came from the saved (DPAPI) file; the 401 message then says how to
        # replace or forget it.
        [switch]$SavedCredential,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$Attempts = 1,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$WaitedSeconds = 0
    )

    $certificateHint = ''
    if ($Settings.ClientCertificateMode -ne 'SmartCard') {
        $certificateHint = ' If the Tanium Server requires a CAC/PIV client certificate, set Tanium.api.clientCertificateMode to SmartCard.'
    }
    $serverHost = [string]$Settings.ServerHost
    $serverPort = 443
    $graphqlUri = $null
    $graphqlUriProperty = $Settings.PSObject.Properties['GraphqlUri']
    if ($null -ne $graphqlUriProperty -and
        [uri]::TryCreate([string]$graphqlUriProperty.Value, [System.UriKind]::Absolute, [ref]$graphqlUri)) {
        $serverPort = $graphqlUri.Port
    }

    if ($PSCmdlet.ParameterSetName -eq 'Http') {
        $status = [int]$HttpResponse.StatusCode
        $bodyExcerpt = Protect-KNATTaniumText -Text ([string]$HttpResponse.Body) -MaximumLength 2000
        $technical = if ($status -gt 0) {
            "HTTP $status from $serverHost. $bodyExcerpt".Trim()
        }
        else {
            ("{0}: {1}" -f $HttpResponse.TransportError, $HttpResponse.TransportMessage).Trim()
        }
        $failure = @{ TechnicalMessage = $technical; Attempt = $Attempts; Target = $serverHost }

        if ([bool]$HttpResponse.BodyTooLarge) {
            return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_RESULT_TOO_LARGE' -Category 'PreconditionFailed' `
                -Message 'The Tanium Gateway response is larger than 10 MB, the documented maximum. Lower Tanium.api.pageSize or ask for fewer results.'
        }

        if ($status -eq 0) {
            switch ([string]$HttpResponse.TransportError) {
                'NameResolution' {
                    return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_UNREACHABLE' -Category 'NameResolution' `
                        -Message "The Tanium server name $serverHost could not be resolved: this PC cannot find a server with that name. Check the address for typing mistakes and use the full name shown in the browser when the Tanium Console is open (Tanium.api.serverUrl)."
                }
                'ConnectFailure' {
                    return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_UNREACHABLE' -Category 'Connectivity' `
                        -Message "KNAT could not connect to the Tanium server $serverHost on port $serverPort. The server was found, but nothing answered on that port from this PC: a firewall may block it, or Tanium listens on another port (add it to the address, for example https://${serverHost}:8443)."
                }
                'ConnectionClosed' {
                    return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_CONNECTION_CLOSED' -Category 'Connectivity' `
                        -Message ("The Tanium server $serverHost was reached on port $serverPort, but the connection was closed before any answer came back. This usually means the server or a device in front of it refused the secure (TLS) connection, or a web proxy cut the request off.{0}" -f $certificateHint)
                }
                'Proxy' {
                    return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_PROXY' -Category 'Connectivity' `
                        -Message "The web proxy set up in Windows for this account stopped the request to the Tanium server $serverHost, or could not be found. The Tanium server normally has to be reached directly: ask for $serverHost to be added to the proxy bypass list."
                }
                'Timeout' {
                    return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_TIMEOUT' -Category 'Timeout' `
                        -Message "The Tanium server $serverHost did not answer within the request timeout (Tanium.api.requestTimeoutSeconds)."
                }
                'TrustFailure' {
                    return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_TLS_TRUST' -Category 'Connectivity' `
                        -Message "The certificate of the Tanium server $serverHost is not trusted by Windows. The server certificate must chain to a certification authority that this computer trusts; KNAT offers no way around certificate validation."
                }
                'SecureChannel' {
                    $handshakeHint = if ($Settings.ClientCertificateMode -eq 'SmartCard') {
                        ' The server did not accept the client certificate, or the PIN prompt was cancelled.'
                    }
                    else {
                        $certificateHint
                    }
                    return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_TLS_HANDSHAKE' -Category 'Connectivity' `
                        -Message ("The secure (TLS) connection to the Tanium server $serverHost could not be established.{0}" -f $handshakeHint)
                }
                default {
                    return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_UNREACHABLE' -Category 'Connectivity' `
                        -Message "The request to the Tanium server $serverHost failed before an HTTP response was received. Windows reported: $(Protect-KNATTaniumText -Text ([string]$HttpResponse.TransportMessage) -MaximumLength 300)"
                }
            }
        }
        if ($status -ge 300 -and $status -lt 400) {
            $redirectText = if ([string]::IsNullOrEmpty([string]$HttpResponse.RedirectHost)) { 'a redirect' } else { "a redirect to $($HttpResponse.RedirectHost)" }
            return New-KNATTaniumFailure -TechnicalMessage "HTTP $status from $serverHost." -Attempt $Attempts -Target $serverHost `
                -Code 'KNAT_TANIUM_REDIRECT_REFUSED' -Category 'Configuration' `
                -Message "The Tanium Server answered with $redirectText. KNAT does not follow redirects. Check Tanium.api.serverUrl."
        }
        switch ($status) {
            401 {
                $next = if ($SavedCredential) {
                    'Create or rotate the token in the Tanium Console, then save the new token, or forget the saved one with Remove-KNATTaniumApiToken.'
                }
                else {
                    'Create or rotate the token in the Tanium Console and try again.'
                }
                return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_TOKEN_REJECTED' -Category 'Authentication' `
                    -Message "Tanium rejected the API token. It may be expired or revoked, the account may be disabled or locked, or this computer's address may not be in the token's trusted IP list. $next"
            }
            403 {
                return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_FORBIDDEN' -Category 'Authorization' `
                    -Message ("The token's persona does not allow this request.{0}" -f $certificateHint)
            }
            404 {
                return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_GATEWAY_NOT_FOUND' -Category 'ProviderUnavailable' `
                    -Message "Tanium Gateway was not found at $serverHost/plugin/products/gateway/graphql. Check Tanium.api.serverUrl and that Gateway is installed."
            }
            502 {
                return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_GATEWAY_UNAVAILABLE' -Category 'ProviderUnavailable' `
                    -Message 'Tanium Gateway did not get a valid response. If every request fails this way, the Tanium System User Service or the Tanium Gateway service may be stopped on the Module Server.'
            }
            503 {
                return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_BUSY' -Category 'ProviderUnavailable' -Retryable $true `
                    -Message ("Tanium Gateway is busy. KNAT waited {0} seconds and tried {1} time(s). Try again later." -f $WaitedSeconds, $Attempts)
            }
            default {
                return New-KNATTaniumFailure @failure -Code 'KNAT_TANIUM_SERVER_ERROR' -Category 'OperationFailed' `
                    -Message "Tanium Gateway returned HTTP $status."
            }
        }
    }

    $errors = @($GraphQLError | Where-Object { $null -ne $_ })
    if ($errors.Count -eq 0) {
        return New-KNATTaniumFailure -Code 'KNAT_TANIUM_INVALID_RESPONSE' -Category 'InvalidResponse' -Target $serverHost `
            -Message 'Tanium Gateway returned neither data nor a usable error.'
    }
    $first = $errors[0]
    $codes = @(@($first.Code) + @($first.ArgumentCodes) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
            ForEach-Object { ([string]$_).ToLowerInvariant() })
    $fieldPathSegments = @($first.FieldPathSegments)
    $technical = ("GraphQL error{0}{1}: {2}" -f $(if ($codes.Count -gt 0) { ' ' + ($codes -join ', ') } else { '' }),
        $(if ($null -ne $first.FieldPath) { " at $($first.FieldPath)" } else { '' }), $first.Message)
    $data = @{
        GraphQLCode = if ($null -ne $first.Code) { [string]$first.Code } elseif (@($first.ArgumentCodes).Count -gt 0) { [string]@($first.ArgumentCodes)[0] } else { $null }
        FieldPath   = $first.FieldPath
    }
    $common = @{ TechnicalMessage = $technical; Target = $serverHost; Data = $data }
    $isEndpointNodeField = {
        param($Segments)
        $list = @($Segments)
        return ($list.Count -ge 3 -and $list[0] -eq 'edges' -and $list[1] -eq 'node' -and $list[$list.Count - 1] -ne 'sensorReadings')
    }

    if (@($codes | Where-Object { $_ -in @('graphql_parse_failed', 'graphql_validation_failed', 'invalid_graphql') }).Count -gt 0) {
        return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_SCHEMA_MISMATCH' -Category 'InternalError' `
            -Message "KNAT's query does not fit this Tanium Gateway version. $($first.Message)"
    }
    if ($codes -contains 'complexity_limit_exceeded' -or $codes -contains 'validation_data_limit' -or
        ($codes -contains 'downstream_service_error' -and [string]$first.Message -match '(?i)ResourceExhausted')) {
        return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_RESULT_TOO_LARGE' -Category 'PreconditionFailed' `
            -Message 'The Tanium Gateway result is too large. Lower Tanium.api.pageSize or ask for fewer results.'
    }
    if ($codes -contains 'validation_exists') {
        if (@($first.ArgumentCodes) -contains 'validation_exists' -and $fieldPathSegments -contains 'sensorReadings') {
            return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_SENSOR_UNKNOWN' -Category 'NotFound' `
                -Message 'The Tanium sensor does not exist on this server.'
        }
        if ([string]$first.Code -eq 'validation_exists' -and (& $isEndpointNodeField $fieldPathSegments)) {
            $unavailable = New-Object System.Collections.Generic.List[string]
            foreach ($candidate in $errors) {
                $candidateSegments = @($candidate.FieldPathSegments)
                if ([string]$candidate.Code -eq 'validation_exists' -and (& $isEndpointNodeField $candidateSegments)) {
                    $fieldName = (@($candidateSegments | Select-Object -Skip 2) -join '.')
                    if (-not $unavailable.Contains($fieldName)) {
                        $unavailable.Add($fieldName)
                    }
                }
            }
            $data['UnavailableFields'] = $unavailable.ToArray()
            return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_FIELD_UNAVAILABLE' -Category 'CapabilityUnavailable' `
                -Message ("This Tanium server has no data for the endpoint field(s): {0}." -f ($unavailable.ToArray() -join ', '))
        }
    }
    if ($codes -contains 'validation_unregistered') {
        return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_SENSOR_NOT_REGISTERED' -Category 'CapabilityUnavailable' `
            -Message 'The Tanium sensor is not registered with Tanium Data Service. KNAT does not register sensors.'
    }
    if ($codes -contains 'validation_param_missing' -or $codes -contains 'validation_param_unexpected') {
        return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_SENSOR_PARAMETERS_REQUIRED' -Category 'Validation' `
            -Message 'The Tanium sensor needs parameters. KNAT 0.22.0 supports only sensors without parameters.'
    }
    if ($codes -contains 'validation_deadline_exceeded') {
        return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_DEADLINE_EXCEEDED' -Category 'Timeout' `
            -Message 'Tanium Gateway stopped the request because it took too long.'
    }
    if ($codes -contains 'incompatible_solution') {
        return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_SOLUTION_MISSING' -Category 'CapabilityUnavailable' `
            -Message "A Tanium solution that this request needs is not installed at the required version. $($first.Message)"
    }
    if ($codes -contains 'insufficient_permissions') {
        return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_FORBIDDEN' -Category 'Authorization' `
            -Message ("The token's persona does not allow this request.{0}" -f $certificateHint)
    }
    return New-KNATTaniumFailure @common -Code 'KNAT_TANIUM_GRAPHQL_ERROR' -Category 'OperationFailed' `
        -Message ("Tanium Gateway returned an error: {0}" -f $(if ([string]::IsNullOrWhiteSpace($first.Message)) { 'no message' } else { $first.Message }))
}
