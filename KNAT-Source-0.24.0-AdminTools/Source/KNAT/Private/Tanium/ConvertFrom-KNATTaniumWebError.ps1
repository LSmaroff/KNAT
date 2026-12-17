function ConvertFrom-KNATTaniumWebError {
    <#
    .SYNOPSIS
        Turns an Invoke-WebRequest failure into the fields of a KNAT.Tanium.HttpResponse.

    .DESCRIPTION
        Pure helper, so both host shapes can be tested with synthetic objects:
        - Windows PowerShell 5.1: System.Net.WebException. Status NameResolutionFailure,
          ConnectFailure, Timeout, TrustFailure and SecureChannelFailure are transport errors;
          SendFailure, ReceiveFailure, ConnectionClosed, KeepAliveFailure and PipelineFailure mean
          the connection was made and then dropped (ConnectionClosed);
          ProxyNameResolutionFailure and RequestProhibitedByProxy point at the web proxy (Proxy);
          ProtocolError carries an HttpWebResponse with the status code, the Location header and
          the body stream.
        - PowerShell 7: Microsoft.PowerShell.Commands.HttpResponseException with an
          HttpResponseMessage (status, Headers.Location) and the body in ErrorDetails.Message;
          System.Net.Http.HttpRequestException (HttpRequestError, inner SocketException or
          AuthenticationException); TaskCanceledException or TimeoutException for timeouts.
        A reset or aborted socket (SocketException ConnectionReset, ConnectionAborted, Shutdown)
        is ConnectionClosed on both hosts: the server was reached, so it is not a connect failure.
        Every member is read through PSObject.Properties, so a missing member never throws under
        strict mode. Messages and bodies are scrubbed with Protect-KNATTaniumText. Only the host
        of a redirect Location is returned.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [System.Management.Automation.ErrorRecord]$ErrorRecord,

        [AllowNull()]
        [uri]$RequestUri,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$MaximumBodyBytes = 10485760
    )

    $getMember = {
        param($InputObject, [string]$Name)
        if ($null -eq $InputObject) {
            return $null
        }
        $property = $InputObject.PSObject.Properties[$Name]
        if ($null -eq $property) {
            return $null
        }
        try {
            # The comma keeps a header collection (enumerable) from being unrolled into its keys.
            return , $property.Value
        }
        catch {
            return $null
        }
    }
    $hostFromLocation = {
        param($Location)
        if ($null -eq $Location) {
            return $null
        }
        if ($Location -is [System.Array]) {
            $Location = @($Location)[0]
        }
        $parsed = $null
        if ($Location -is [uri]) {
            $parsed = $Location
        }
        elseif (-not [uri]::TryCreate([string]$Location, [System.UriKind]::RelativeOrAbsolute, [ref]$parsed)) {
            return ''
        }
        if ($parsed.IsAbsoluteUri) {
            return $parsed.Host
        }
        if ($null -ne $RequestUri -and $RequestUri.IsAbsoluteUri) {
            return $RequestUri.Host
        }
        return ''
    }

    $statusCode = 0
    $body = $null
    $bodyTooLarge = $false
    $redirectHost = $null
    $isTrust = $false
    $isSecureChannel = $false
    $isTimeout = $false
    $isNameResolution = $false
    $isConnect = $false
    $isClosed = $false
    $isProxy = $false
    $isRedirectLimit = ([string]$ErrorRecord.FullyQualifiedErrorId) -like 'MaximumRedirectExceeded*'
    if (([string]$ErrorRecord.FullyQualifiedErrorId) -like 'ConnectionTimeoutReached*') {
        $isTimeout = $true
    }

    $chain = New-Object System.Collections.Generic.List[object]
    $current = $ErrorRecord.Exception
    while ($null -ne $current -and $chain.Count -lt 10) {
        $chain.Add($current)
        $current = & $getMember $current 'InnerException'
    }

    foreach ($exception in $chain) {
        $typeName = $exception.GetType().FullName
        if ($exception -is [System.Net.WebException]) {
            switch ([string](& $getMember $exception 'Status')) {
                'NameResolutionFailure' { $isNameResolution = $true }
                'ProxyNameResolutionFailure' { $isProxy = $true }
                'RequestProhibitedByProxy' { $isProxy = $true }
                'ConnectFailure' { $isConnect = $true }
                'SendFailure' { $isClosed = $true }
                'ReceiveFailure' { $isClosed = $true }
                'ConnectionClosed' { $isClosed = $true }
                'KeepAliveFailure' { $isClosed = $true }
                'PipelineFailure' { $isClosed = $true }
                'Timeout' { $isTimeout = $true }
                'TrustFailure' { $isTrust = $true }
                'SecureChannelFailure' { $isSecureChannel = $true }
                'ProtocolError' {
                    $response = & $getMember $exception 'Response'
                    $responseStatus = & $getMember $response 'StatusCode'
                    if ($null -ne $responseStatus) {
                        $statusCode = [int]$responseStatus
                    }
                    $headers = & $getMember $response 'Headers'
                    if ($null -ne $headers) {
                        try {
                            $redirectHost = & $hostFromLocation $headers['Location']
                        }
                        catch {
                            $redirectHost = $null
                        }
                    }
                    if ($null -ne $response -and $null -ne $response.PSObject.Methods['GetResponseStream']) {
                        try {
                            $stream = $response.GetResponseStream()
                            if ($null -ne $stream) {
                                $buffer = New-Object System.IO.MemoryStream
                                try {
                                    $chunk = New-Object byte[] 65536
                                    while (($read = $stream.Read($chunk, 0, $chunk.Length)) -gt 0) {
                                        $buffer.Write($chunk, 0, $read)
                                        if ($buffer.Length -gt $MaximumBodyBytes) {
                                            $bodyTooLarge = $true
                                            break
                                        }
                                    }
                                    if (-not $bodyTooLarge) {
                                        $body = (New-Object System.Text.UTF8Encoding($false)).GetString($buffer.ToArray())
                                    }
                                }
                                finally {
                                    $buffer.Dispose()
                                    $stream.Dispose()
                                }
                            }
                        }
                        catch {
                            $body = $null
                        }
                    }
                }
            }
            continue
        }
        if ($typeName -eq 'Microsoft.PowerShell.Commands.HttpResponseException') {
            $response = & $getMember $exception 'Response'
            $responseStatus = & $getMember $response 'StatusCode'
            if ($null -ne $responseStatus) {
                $statusCode = [int]$responseStatus
            }
            $headers = & $getMember $response 'Headers'
            $redirectHost = & $hostFromLocation (& $getMember $headers 'Location')
            continue
        }
        if ($exception -is [System.Security.Authentication.AuthenticationException]) {
            if ([string]$exception.Message -match '(?i)remote certificate') {
                $isTrust = $true
            }
            else {
                $isSecureChannel = $true
            }
            continue
        }
        if ($exception -is [System.Threading.Tasks.TaskCanceledException] -or
            $exception -is [System.TimeoutException]) {
            $isTimeout = $true
            continue
        }
        if ($typeName -eq 'System.Net.Http.HttpRequestException') {
            switch ([string](& $getMember $exception 'HttpRequestError')) {
                'NameResolutionError' { $isNameResolution = $true }
                'ConnectionError' { $isConnect = $true }
                'SecureConnectionError' { $isSecureChannel = $true }
                'ProxyTunnelError' { $isProxy = $true }
                'ResponseEnded' { $isClosed = $true }
            }
            continue
        }
        if ($exception -is [System.Net.Sockets.SocketException]) {
            switch ([string](& $getMember $exception 'SocketErrorCode')) {
                'HostNotFound' { $isNameResolution = $true }
                'NoData' { $isNameResolution = $true }
                'TryAgain' { $isNameResolution = $true }
                'TimedOut' { $isTimeout = $true }
                'ConnectionReset' { $isClosed = $true }
                'ConnectionAborted' { $isClosed = $true }
                'Shutdown' { $isClosed = $true }
                default { $isConnect = $true }
            }
        }
    }

    # Windows PowerShell 5.1 has already read the error body into ErrorDetails.Message, so the
    # response stream is empty by now; an empty stream counts as no body.
    if ($statusCode -ne 0 -and [string]::IsNullOrEmpty($body) -and -not $bodyTooLarge -and $null -ne $ErrorRecord.ErrorDetails) {
        $body = [string]$ErrorRecord.ErrorDetails.Message
    }
    if ($statusCode -eq 0 -and $isRedirectLimit) {
        # Windows PowerShell 5.1 under -ErrorAction Stop: the redirect response itself is lost.
        $statusCode = 300
        $redirectHost = ''
    }

    $transportError = 'None'
    if ($statusCode -eq 0) {
        # Order matters: a timeout in PowerShell 7 also carries an aborted SocketException, a
        # trust failure is also a secure-channel failure, and a proxy name that cannot be resolved
        # is a proxy problem, not a wrong Tanium address. A dropped connection (ConnectionClosed)
        # wins over ConnectFailure: the server answered the connect and then hung up.
        $transportError = if ($isTrust) { 'TrustFailure' }
        elseif ($isSecureChannel) { 'SecureChannel' }
        elseif ($isTimeout) { 'Timeout' }
        elseif ($isProxy) { 'Proxy' }
        elseif ($isNameResolution) { 'NameResolution' }
        elseif ($isClosed) { 'ConnectionClosed' }
        elseif ($isConnect) { 'ConnectFailure' }
        else { 'Other' }
    }

    $messages = New-Object System.Collections.Generic.List[string]
    foreach ($exception in $chain) {
        $text = [string]$exception.Message
        if (-not [string]::IsNullOrWhiteSpace($text) -and -not $messages.Contains($text)) {
            $messages.Add($text)
        }
    }
    $transportMessage = Protect-KNATTaniumText -Text ($messages.ToArray() -join ' ') -MaximumLength 1000

    $result = [pscustomobject]@{
        StatusCode       = $statusCode
        Body             = if ($null -ne $body) { Protect-KNATTaniumText -Text $body } else { $null }
        BodyTooLarge     = $bodyTooLarge
        RedirectHost     = $redirectHost
        TransportError   = $transportError
        TransportMessage = $transportMessage
        ExceptionType    = if ($chain.Count -gt 0) { $chain[0].GetType().FullName } else { $null }
    }
    return $result
}
