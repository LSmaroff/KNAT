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
           certificate validation. No client certificate is presented, so no PIN prompt appears.
        6. What this means: one plain sentence about the first step that failed.

        Nothing is sent after the handshake: no HTTP request, no API token, no query. The
        connection is closed at once. Certificate validation is never changed or skipped; a
        certificate that Windows does not trust fails step 5 and is reported.

        Returns one KNAT.Tanium.NetworkCheck per step: Step, Check, Outcome (Passed, Failed,
        Warning or Skipped) and Detail. Never throws for a network failure.
    .PARAMETER Settings
        The object from Get-KNATTaniumApiSettings. GraphqlUri gives the host and port.
    .PARAMETER StepTimeoutSeconds
        The longest each of the lookup, connect and handshake steps may take.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [ValidateRange(1, 60)]
        [int]$StepTimeoutSeconds = 8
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
            Detail  = Protect-KNATTaniumText -Text $Detail -MaximumLength 600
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
                $secureStream = New-Object System.Net.Security.SslStream -ArgumentList $client.GetStream(), $false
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
                $certificateText = ''
                if ($null -ne $secureStream.RemoteCertificate) {
                    $certificateText = ' The server certificate ({0}) is trusted and valid until {1}.' -f $secureStream.RemoteCertificate.Subject, $secureStream.RemoteCertificate.GetExpirationDateString()
                }
                & $addRow 'Secure connection (TLS)' 'Passed' ('The secure connection works ({0}).{1}' -f $secureStream.SslProtocol, $certificateText)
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
    }
    finally {
        if ($null -ne $client) { $client.Close() }
    }

    # Step 6: one sentence about the first thing that went wrong.
    $certificateHint = if ([string]$Settings.ClientCertificateMode -eq 'SmartCard') {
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
    else {
        & $addRow 'What this means' 'Warning' 'The name, the port and the secure connection all work from this PC, so the path to the server is fine. The request itself was cut off. Select Test Connection again; if it fails the same way, give the text after "Windows reported" to the person who supports KNAT.'
    }

    return $rows.ToArray()
}
