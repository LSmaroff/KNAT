function Test-KNATTaniumNetworkPath {
    <#
    .SYNOPSIS
        Checks, one step at a time, how far this PC gets toward the Tanium server.

    .DESCRIPTION
        Run after a request failed without an HTTP answer, to say where it stopped. The steps are:
        1. Address: the host and port KNAT calls.
        2. Find the server name: a DNS lookup of the host.
        3. Web proxy: whether Windows sends this address through a proxy for this account.
        4. Connect to the port: a plain TCP connection, made directly (not through the proxy).
        5. Secure connection: a TLS handshake on that connection, with the normal Windows
           certificate validation. No client certificate is presented, so no PIN prompt appears;
           the step says when the server asked for one (CAC/PIV).
        6. Answer without an API key: one small test request on that connection, to the same
           path, with no key and no query. Any HTTP answer, even a refusal, shows that requests
           from this PC get through; a closed connection shows that they do not.
        7. KNAT's request (only with -FailureCode): what the real request reported.
        8. What this means: one plain sentence about the first thing that went wrong.

        The API key is never used here, and no query is sent. Certificate validation is never
        changed or skipped; a certificate that Windows does not trust fails step 5, and then
        nothing is sent at all.

        Returns one KNAT.Tanium.NetworkCheck per step: Step, Check, Outcome (Passed, Failed,
        Warning or Skipped) and Detail. Never throws for a network failure.
    .PARAMETER Settings
        The object from Get-KNATTaniumApiSettings. GraphqlUri gives the host and port.
    .PARAMETER StepTimeoutSeconds
        The longest each of the lookup, connect, handshake and test-request steps may take.
    .PARAMETER FailureCode
        The KNAT_TANIUM_* code of the request that failed. Adds the "KNAT's request" step.
    .PARAMETER FailureDetail
        What Windows reported for that request (already scrubbed).
    .PARAMETER RequestTimeoutSeconds
        The timeout the failed request used, for the sentence about a timeout.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [ValidateRange(1, 60)]
        [int]$StepTimeoutSeconds = 8,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$FailureCode,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$FailureDetail,

        [ValidateRange(0, 3600)]
        [int]$RequestTimeoutSeconds = 0
    )

    $rows = New-Object System.Collections.Generic.List[object]
    $addRow = {
        param([string]$Check, [string]$Outcome, [string]$Detail)
        # "Outcome", not "Status": the results table groups rows by a Status column, and these
        # rows have to stay in step order.
        $row = [pscustomobject]@{
            Step    = $rows.Count + 1
            Check   = $Check
            Outcome = $Outcome
            Detail  = Protect-KNATTaniumText -Text $Detail -MaximumLength 900
        }
        $row.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.NetworkCheck')
        $rows.Add($row)
    }
    # The exceptions of a failure, outermost first. Task and method-call wrappers come first, so
    # the last entry is the one Windows raised.
    $readChain = {
        param($Failure)
        $chain = New-Object System.Collections.Generic.List[object]
        $current = $Failure.Exception
        while ($null -ne $current -and $chain.Count -lt 10) {
            $chain.Add($current)
            $current = $current.InnerException
        }
        return , $chain
    }

    $target = $null
    if (-not [uri]::TryCreate([string]$Settings.GraphqlUri, [System.UriKind]::Absolute, [ref]$target)) {
        & $addRow 'Address' 'Failed' 'No Tanium Server address is saved, so there is nothing to check.'
        return $rows.ToArray()
    }
    $serverHost = $target.Host
    $serverPort = $target.Port
    $timeoutMs = $StepTimeoutSeconds * 1000
    & $addRow 'Address' 'Passed' ('KNAT calls {0} on port {1} (https://{0}:{1}{2}).' -f $serverHost, $serverPort, $target.AbsolutePath)

    # Step 2: the name.
    $addresses = @()
    $nameFound = $false
    $literalAddress = $null
    if ([System.Net.IPAddress]::TryParse($serverHost, [ref]$literalAddress)) {
        $nameFound = $true
        $addresses = @($literalAddress)
        & $addRow 'Find the server name' 'Skipped' 'The address is an IP address, so there is no name to look up.'
    }
    else {
        try {
            $lookup = [System.Net.Dns]::GetHostAddressesAsync($serverHost)
            if ($lookup.Wait($timeoutMs)) {
                $addresses = @($lookup.Result)
                if ($addresses.Count -gt 0) {
                    $nameFound = $true
                    $shown = @($addresses | Select-Object -First 4 | ForEach-Object { $_.ToString() }) -join ', '
                    & $addRow 'Find the server name' 'Passed' ('Windows found {0} at {1}.' -f $serverHost, $shown)
                }
                else {
                    & $addRow 'Find the server name' 'Failed' ('Windows found the name {0} but it has no address.' -f $serverHost)
                }
            }
            else {
                & $addRow 'Find the server name' 'Failed' ('The name lookup for {0} did not finish within {1} seconds.' -f $serverHost, $StepTimeoutSeconds)
            }
        }
        catch {
            $chain = & $readChain $_
            & $addRow 'Find the server name' 'Failed' ('Windows cannot find a server named {0}: {1}' -f $serverHost, [string]$chain[$chain.Count - 1].Message)
        }
    }

    # Step 3: the proxy Windows would use for this address.
    $proxied = $false
    $proxyText = ''
    try {
        $proxyTarget = [uri]('https://{0}:{1}/' -f $serverHost, $serverPort)
        $proxy = [System.Net.WebRequest]::GetSystemWebProxy()
        if ($null -ne $proxy -and -not $proxy.IsBypassed($proxyTarget)) {
            $proxyUri = $proxy.GetProxy($proxyTarget)
            if ($null -ne $proxyUri -and $proxyUri.Host -ne $proxyTarget.Host) {
                $proxied = $true
                $proxyText = '{0}:{1}' -f $proxyUri.Host, $proxyUri.Port
            }
        }
        if ($proxied) {
            & $addRow 'Web proxy' 'Warning' ('Windows sends this address through the web proxy {0} for this account. The Tanium server normally has to be reached directly.' -f $proxyText)
        }
        else {
            & $addRow 'Web proxy' 'Passed' 'Windows sends this address directly, without a web proxy.'
        }
    }
    catch {
        $chain = & $readChain $_
        & $addRow 'Web proxy' 'Skipped' ('Windows did not say whether a web proxy is used: {0}' -f [string]$chain[$chain.Count - 1].Message)
    }

    # Step 4: the port, connecting directly to each address until one answers.
    $portCheck = 'Connect to port {0}' -f $serverPort
    $directNote = if ($proxied) { ' This check goes directly to the server, not through the proxy.' } else { '' }
    $client = $null
    $connected = $false
    $handshake = 'Skipped'
    $certificateAsked = $false
    $probe = 'Skipped'
    $probeAnswer = ''
    $smartCardMode = ([string]$Settings.ClientCertificateMode -eq 'SmartCard')
    try {
        if (-not $nameFound) {
            & $addRow $portCheck 'Skipped' 'Not checked, because the server name was not found.'
        }
        else {
            $connectProblem = ''
            foreach ($address in @($addresses | Select-Object -First 4)) {
                $attempt = New-Object System.Net.Sockets.TcpClient -ArgumentList $address.AddressFamily
                try {
                    $connect = $attempt.ConnectAsync($address, $serverPort)
                    if ($connect.Wait($timeoutMs) -and $attempt.Connected) {
                        $client = $attempt
                        $attempt = $null
                        $connected = $true
                        & $addRow $portCheck 'Passed' ('{0} answered on port {1}.{2}' -f $address.ToString(), $serverPort, $directNote)
                        break
                    }
                    $connectProblem = '{0} did not answer on port {1} within {2} seconds. A firewall may be blocking it, or the server cannot be reached from this network.' -f $address.ToString(), $serverPort, $StepTimeoutSeconds
                }
                catch {
                    $chain = & $readChain $_
                    $socketCode = ''
                    foreach ($exception in $chain) {
                        if ($exception -is [System.Net.Sockets.SocketException]) { $socketCode = [string]$exception.SocketErrorCode }
                    }
                    $connectProblem = if ($socketCode -eq 'ConnectionRefused') {
                        '{0} refused the connection: nothing is listening on port {1}. Tanium may use another port.' -f $address.ToString(), $serverPort
                    }
                    else {
                        '{0} could not be reached on port {1}: {2}' -f $address.ToString(), $serverPort, [string]$chain[$chain.Count - 1].Message
                    }
                }
                finally {
                    if ($null -ne $attempt) { $attempt.Close() }
                }
            }
            if (-not $connected) {
                & $addRow $portCheck 'Failed' ($connectProblem + $directNote)
            }
        }

        # Step 5: the TLS handshake. Windows validates the certificate; nothing is sent afterwards.
        if (-not $connected) {
            & $addRow 'Secure connection (TLS)' 'Skipped' 'Not checked, because the port did not answer.'
        }
        else {
            $secureStream = $null
            try {
                $client.ReceiveTimeout = $timeoutMs
                $client.SendTimeout = $timeoutMs
                # Windows asks which client certificate to present once when the handshake
                # starts, and a second time when the server requests one. The answer is always
                # "none"; the second question is how KNAT learns that the server wants a CAC/PIV
                # certificate. The server certificate is still validated by Windows ($null).
                $selection = @{ Calls = 0 }
                $chooseNone = [System.Net.Security.LocalCertificateSelectionCallback] {
                    param($Source, $TargetHost, $LocalCertificates, $RemoteCertificate, $AcceptableIssuers)
                    $selection.Calls = $selection.Calls + 1
                    return $null
                }.GetNewClosure()
                $secureStream = New-Object System.Net.Security.SslStream -ArgumentList $client.GetStream(), $false, $null, $chooseNone
                # Windows PowerShell 5.1 would offer TLS 1.0 here by default; KNAT requests use
                # TLS 1.2. PowerShell 7 lets Windows choose.
                $protocols = if ($PSVersionTable.PSEdition -eq 'Core') {
                    [System.Security.Authentication.SslProtocols]::None
                }
                else {
                    [System.Security.Authentication.SslProtocols]::Tls12
                }
                $secureStream.AuthenticateAsClient($serverHost, $null, $protocols, $false)
                $handshake = 'Passed'
                $certificateAsked = ($selection.Calls -gt 1)
                $certificateText = ''
                if ($null -ne $secureStream.RemoteCertificate) {
                    $certificateText = ' The server certificate ({0}) is trusted and valid until {1}.' -f $secureStream.RemoteCertificate.Subject, $secureStream.RemoteCertificate.GetExpirationDateString()
                }
                $askedText = if ($certificateAsked) { ' The server asked for a client certificate (CAC/PIV); this check presented none.' } else { '' }
                & $addRow 'Secure connection (TLS)' 'Passed' ('The secure connection works ({0}).{1}{2}' -f $secureStream.SslProtocol, $certificateText, $askedText)

                # Step 6: one test request with no API key and no query, to see whether the
                # server answers requests from this PC at all. Only the first line is read.
                $probeCheck = 'Answer without an API key'
                try {
                    $hostHeader = if ($serverHost.Contains(':')) { '[{0}]' -f $serverHost } else { $serverHost }
                    if (-not $target.IsDefaultPort) { $hostHeader = '{0}:{1}' -f $hostHeader, $serverPort }
                    $requestText = "POST {0} HTTP/1.1`r`nHost: {1}`r`nUser-Agent: KNAT-ConnectionCheck`r`nAccept: application/json`r`nContent-Type: application/json`r`nContent-Length: 2`r`nConnection: close`r`n`r`n{{}}" -f $target.AbsolutePath, $hostHeader
                    $requestBytes = [System.Text.Encoding]::ASCII.GetBytes($requestText)
                    $secureStream.Write($requestBytes, 0, $requestBytes.Length)
                    $secureStream.Flush()
                    $buffer = New-Object byte[] 512
                    $received = New-Object System.Text.StringBuilder
                    while ($received.Length -lt 512) {
                        $count = $secureStream.Read($buffer, 0, $buffer.Length)
                        if ($count -le 0) { break }
                        $null = $received.Append([System.Text.Encoding]::ASCII.GetString($buffer, 0, $count))
                        if ($received.ToString().IndexOf("`n") -ge 0) { break }
                    }
                    if ($selection.Calls -gt 1) { $certificateAsked = $true }
                    $firstLine = (($received.ToString() -split "`n")[0]).Trim()
                    if ($firstLine -match '^HTTP/\d(?:\.\d)?\s+(\d{3})\b\s*(.*)$') {
                        $probe = 'Answered'
                        $probeAnswer = ('HTTP {0} {1}' -f $Matches[1], $Matches[2]).Trim()
                        $expected = if ($Matches[1] -in @('400', '401', '403', '405')) { ' A refusal is the expected answer without a key.' } else { '' }
                        & $addRow $probeCheck 'Passed' ('The server answered a test request that carried no API key: {0}.{1} So requests from this PC reach the server and are answered.' -f $probeAnswer, $expected)
                    }
                    elseif ($received.Length -eq 0) {
                        $probe = 'NoAnswer'
                        & $addRow $probeCheck 'Failed' 'The server closed the connection without answering a test request (no API key was sent).'
                    }
                    else {
                        $probe = 'NoAnswer'
                        & $addRow $probeCheck 'Failed' 'The server answered a test request (no API key was sent) with something that is not HTTP, so this may not be a Tanium server.'
                    }
                }
                catch {
                    if ($selection.Calls -gt 1) { $certificateAsked = $true }
                    $probe = 'NoAnswer'
                    $probeChain = & $readChain $_
                    $timedOut = $false
                    foreach ($exception in $probeChain) {
                        if ($exception -is [System.Net.Sockets.SocketException] -and [string]$exception.SocketErrorCode -eq 'TimedOut') { $timedOut = $true }
                    }
                    if ($timedOut) {
                        & $addRow $probeCheck 'Failed' ('The server did not answer a test request (no API key was sent) within {0} seconds.' -f $StepTimeoutSeconds)
                    }
                    else {
                        & $addRow $probeCheck 'Failed' ('The server closed the connection without answering a test request (no API key was sent): {0}' -f [string]$probeChain[$probeChain.Count - 1].Message)
                    }
                }
            }
            catch {
                $chain = & $readChain $_
                $lastMessage = [string]$chain[$chain.Count - 1].Message
                $isAuthentication = $false
                $isTrust = $false
                foreach ($exception in $chain) {
                    if ($exception -is [System.Security.Authentication.AuthenticationException]) {
                        $isAuthentication = $true
                        if ([string]$exception.Message -match '(?i)remote certificate') { $isTrust = $true }
                    }
                }
                if ($isTrust) {
                    $handshake = 'Trust'
                    & $addRow 'Secure connection (TLS)' 'Failed' ('This PC does not trust the certificate of {0}: {1}' -f $serverHost, $lastMessage)
                }
                elseif ($isAuthentication) {
                    $handshake = 'Refused'
                    & $addRow 'Secure connection (TLS)' 'Failed' ('The server did not accept the secure connection: {0}' -f $lastMessage)
                }
                else {
                    $handshake = 'Closed'
                    & $addRow 'Secure connection (TLS)' 'Failed' ('The secure handshake did not finish; the server or a device in front of it closed or ignored the connection: {0}' -f $lastMessage)
                }
            }
            finally {
                if ($null -ne $secureStream) { $secureStream.Dispose() }
            }
        }
        if ($handshake -ne 'Passed') {
            & $addRow 'Answer without an API key' 'Skipped' 'Not checked, because the secure connection was not set up.'
        }
    }
    finally {
        if ($null -ne $client) { $client.Close() }
    }

    # Step 7: what the real request reported, when the caller passed it on.
    $requestProblem = ''
    if (-not [string]::IsNullOrWhiteSpace($FailureCode)) {
        $requestProblem = switch ($FailureCode) {
            'KNAT_TANIUM_CONNECTION_CLOSED' { 'The connection was closed before an answer came back.' }
            'KNAT_TANIUM_TIMEOUT' {
                if ($RequestTimeoutSeconds -gt 0) { 'No answer came back within {0} seconds.' -f $RequestTimeoutSeconds } else { 'No answer came back in time.' }
            }
            'KNAT_TANIUM_TLS_HANDSHAKE' { 'The secure connection for the request could not be set up.' }
            'KNAT_TANIUM_TLS_TRUST' { 'Windows did not trust the certificate of the server.' }
            'KNAT_TANIUM_PROXY' { 'The web proxy stopped the request.' }
            default { 'The request failed without an answer from the server.' }
        }
        if (-not [string]::IsNullOrWhiteSpace($FailureDetail)) {
            $reported = $FailureDetail.Trim()
            if ($reported.Length -gt 400) { $reported = $reported.Substring(0, 400) + '...' }
            if ($reported -notmatch '[.!?]$') { $reported = $reported + '.' }
            $requestProblem = '{0} Windows reported: {1}' -f $requestProblem, $reported
        }
        & $addRow "KNAT's request" 'Failed' ('{0} ({1})' -f $requestProblem, $FailureCode)
    }

    # Last step: one sentence about the first thing that went wrong.
    $smartCardAdvice = 'On the Tanium tab, turn on "This server needs my CAC/PIV certificate" and select Test Connection again (from PowerShell: Set-KNATTaniumClientCertificateMode -Mode SmartCard).'
    $certificateHint = if ($smartCardMode) {
        ' This check does not present your CAC/PIV certificate.'
    }
    else {
        ' If the server requires a CAC/PIV client certificate, set Tanium.api.clientCertificateMode to SmartCard.'
    }
    $bypassAdvice = 'Ask for {0} to be added to the proxy exceptions (bypass list) for this account.' -f $serverHost
    if ($proxied -and $handshake -eq 'Passed') {
        & $addRow 'What this means' 'Failed' ('Reaching the server directly works, but Windows sends KNAT through the web proxy {0}, so the proxy is the likely cause. {1}' -f $proxyText, $bypassAdvice)
    }
    elseif ($proxied) {
        & $addRow 'What this means' 'Failed' ('Windows sends KNAT through the web proxy {0}, and the server could not be reached directly either (see the failed step above). If the Tanium Console opens in a browser on this PC, the proxy settings of this account are the likely cause. {1}' -f $proxyText, $bypassAdvice)
    }
    elseif (-not $nameFound) {
        & $addRow 'What this means' 'Failed' ('This PC cannot find the server name, so the address is wrong or incomplete. Open the Tanium Console in a browser on this PC, copy the server name from the address bar (the part between https:// and the next /), and save it as the Tanium Server address.')
    }
    elseif (-not $connected) {
        & $addRow 'What this means' 'Failed' ('The name is right, but port {0} does not answer from this PC. If the Tanium Console opens in a browser on this PC, look for a port after the server name in the address bar (for example :8443) and add it to the address. Otherwise a firewall blocks this PC, or this network cannot reach the server.' -f $serverPort)
    }
    elseif ($handshake -eq 'Trust') {
        & $addRow 'What this means' 'Failed' 'The server answers, but Windows does not trust its certificate, so KNAT will not send the API key. The certificate of the Tanium server must chain to a certification authority this PC trusts, and the address must use the name written in the certificate.'
    }
    elseif ($handshake -ne 'Passed') {
        & $addRow 'What this means' 'Failed' ('The server answers on port {0} but will not set up a secure connection with this PC.{1} A device in front of the server may also be refusing this PC.' -f $serverPort, $certificateHint)
    }
    elseif ($certificateAsked -and -not $smartCardMode) {
        & $addRow 'What this means' 'Failed' ('The server asks for a CAC/PIV certificate, and KNAT is set to present none. That is the most likely reason the request gets no answer. {0}' -f $smartCardAdvice)
    }
    elseif ($probe -eq 'NoAnswer' -and $smartCardMode) {
        $ownRequest = if ($requestProblem.Length -gt 0) { " KNAT's own request, which does present it, failed: {0}" -f $requestProblem } else { '' }
        & $addRow 'What this means' 'Warning' ('The secure connection works. The test request was not answered, which is expected when the server requires your CAC/PIV certificate, because this check does not present it.{0}' -f $ownRequest)
    }
    elseif ($probe -eq 'NoAnswer') {
        & $addRow 'What this means' 'Failed' ('The secure connection works, but the server, or a security device in front of it, drops the connection as soon as a request arrives, even one without a key. A server that requires a CAC/PIV certificate behaves like this. {0} If that changes nothing, ask the Tanium administrators whether this PC is allowed to call the Tanium API (Tanium Gateway) at this address.' -f $smartCardAdvice)
    }
    elseif ($FailureCode -eq 'KNAT_TANIUM_TIMEOUT') {
        $waited = if ($RequestTimeoutSeconds -gt 0) { 'within {0} seconds' -f $RequestTimeoutSeconds } else { 'in time' }
        & $addRow 'What this means' 'Warning' ("The server answers a simple request at once ({0}), but did not answer KNAT's request {1}. Tanium Gateway may be busy or stopped. Try again in a few minutes; if it happens again, ask the Tanium administrators whether the Tanium Gateway service is running." -f $probeAnswer, $waited)
    }
    elseif ($requestProblem.Length -gt 0) {
        & $addRow 'What this means' 'Warning' ("The server answers a request that has no key ({0}), so the path from this PC is fine, but KNAT's own request failed. {1} Select Test Connection again; if it fails the same way, send this text to the person who supports KNAT." -f $probeAnswer, $requestProblem)
    }
    else {
        & $addRow 'What this means' 'Passed' ('The name, the port and the secure connection all work from this PC, and the server answers a request that has no key ({0}).' -f $probeAnswer)
    }

    return $rows.ToArray()
}
