#Requires -Version 5.1

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$taniumFolders = @(
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Tanium'),
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Tanium')
)

# A synthetic WebResponse for the Windows PowerShell 5.1 WebException shape (ProtocolError).
if ($null -eq ('KNATTestTaniumWebResponse' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Net;
public class KNATTestTaniumWebResponse : WebResponse {
    private readonly byte[] content;
    private readonly WebHeaderCollection headers = new WebHeaderCollection();
    public KNATTestTaniumWebResponse(int statusCode, string location, byte[] content) {
        StatusCode = statusCode;
        this.content = content ?? new byte[0];
        if (location != null) { headers["Location"] = location; }
    }
    public int StatusCode { get; private set; }
    public override WebHeaderCollection Headers { get { return headers; } }
    public override Stream GetResponseStream() { return new MemoryStream(content, false); }
    public override long ContentLength { get { return content.Length; } set { } }
}
'@
}

function New-KNATTaniumTestConfiguration {
    param (
        [hashtable]$Api = @{},
        [hashtable]$LiveQuestion = @{},
        [bool]$TaniumEnabled = $true
    )
    & (Get-Module -Name KNAT) {
        param ($Api, $LiveQuestion, $TaniumEnabled)
        $configuration = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
        $configuration['Tanium']['enabled'] = $TaniumEnabled
        $configuration['Tanium']['api']['enabled'] = $true
        $configuration['Tanium']['api']['serverUrl'] = 'https://tanium.example.test'
        foreach ($key in $Api.Keys) { $configuration['Tanium']['api'][$key] = $Api[$key] }
        foreach ($key in $LiveQuestion.Keys) { $configuration['Tanium']['api']['liveQuestion'][$key] = $LiveQuestion[$key] }
        $configuration
    } $Api $LiveQuestion $TaniumEnabled
}

function New-KNATTaniumTestSettings {
    param (
        [hashtable]$Api = @{},
        [hashtable]$LiveQuestion = @{},
        [bool]$TaniumEnabled = $true
    )
    $configuration = New-KNATTaniumTestConfiguration -Api $Api -LiveQuestion $LiveQuestion -TaniumEnabled $TaniumEnabled
    & (Get-Module -Name KNAT) { param ($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration } $configuration
}

function New-KNATTaniumTestHttpResponse {
    param (
        [int]$StatusCode = 200,
        [AllowNull()][string]$Body,
        [string]$TransportError = 'None',
        [AllowNull()][string]$RedirectHost,
        [bool]$BodyTooLarge = $false
    )
    [pscustomobject]@{
        SchemaVersion    = '1.0'
        StatusCode       = $StatusCode
        Body             = $Body
        BodyTooLarge     = $BodyTooLarge
        RedirectHost     = $RedirectHost
        TransportError   = $TransportError
        TransportMessage = $null
        ExceptionType    = $null
        DurationMs       = [long]12
    }
}

function Set-KNATTaniumTestQueue {
    param ([object[]]$Items)
    & (Get-Module -Name KNAT) {
        param ($Items)
        $script:KNATTestTaniumQueue = New-Object System.Collections.Queue
        foreach ($item in $Items) { $script:KNATTestTaniumQueue.Enqueue($item) }
        $script:KNATTestTaniumRequests = New-Object System.Collections.ArrayList
    } $Items
}

function Get-KNATTaniumTestRequests {
    & (Get-Module -Name KNAT) { $script:KNATTestTaniumRequests.ToArray() }
}

function Get-KNATTaniumTestError {
    param ([Parameter(Mandatory)][scriptblock]$ScriptBlock)
    try {
        $null = & $ScriptBlock
    }
    catch {
        return $_
    }
    return $null
}

function New-KNATTaniumTestWebErrorRecord {
    param (
        [Parameter(Mandatory)][Exception]$Exception,
        [string]$ErrorId = 'WebCmdletWebResponseException,Microsoft.PowerShell.Commands.InvokeWebRequestCommand',
        [AllowNull()][string]$Details
    )
    $record = New-Object System.Management.Automation.ErrorRecord($Exception, $ErrorId, [System.Management.Automation.ErrorCategory]::InvalidOperation, $null)
    if (-not [string]::IsNullOrEmpty($Details)) {
        $record.ErrorDetails = New-Object System.Management.Automation.ErrorDetails($Details)
    }
    $record
}

Describe 'KNAT Tanium Gateway foundation' {
    BeforeAll {
        $script:Module = Import-Module -Name $moduleManifest -Force -PassThru
        $script:TestToken = ConvertTo-SecureString -String 'token-0123456789abcdefABCDEF0123' -AsPlainText -Force
        $script:Canary = 'token-CANARY0123456789abcdef'
    }

    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # Tripwires: nothing in this file may reach the network.
    Mock -ModuleName KNAT Invoke-RestMethod { throw 'Invoke-RestMethod tripwire: KNAT must not call it.' }
    Mock -ModuleName KNAT Invoke-WebRequest { throw 'Invoke-WebRequest tripwire: a network call was attempted.' }
    Mock -ModuleName KNAT Start-Sleep { }

    Context 'TLS protocol decision' {
        It 'leaves SystemDefault (0) unchanged' {
            $update = & $script:Module { Get-KNATTaniumSecurityProtocolUpdate -Current ([Net.SecurityProtocolType]0) }
            $update | Should BeNullOrEmpty
        }

        It 'leaves a value that already contains Tls12 unchanged' {
            $update = & $script:Module { Get-KNATTaniumSecurityProtocolUpdate -Current ([Net.SecurityProtocolType]'Tls, Tls12') }
            $update | Should BeNullOrEmpty
        }

        It 'adds Tls12 to a legacy value without removing what is there' {
            $update = & $script:Module { Get-KNATTaniumSecurityProtocolUpdate -Current ([Net.SecurityProtocolType]'Tls') }
            [int]$update | Should Be ([int][Net.SecurityProtocolType]'Tls, Tls12')
        }

        It 'does not change SystemDefault in the seam and adds Tls12 only on Windows PowerShell' {
            Mock -ModuleName KNAT Invoke-WebRequest {
                [pscustomobject]@{ StatusCode = 200; Headers = @{}; RawContentStream = (New-Object IO.MemoryStream(, [byte[]](123, 125))) }
            }
            $original = [Net.ServicePointManager]::SecurityProtocol
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]0
                $null = & $script:Module {
                    param ($Token)
                    Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 125)) -TimeoutSeconds 5
                } $script:TestToken
                [int][Net.ServicePointManager]::SecurityProtocol | Should Be 0

                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]'Tls'
                $null = & $script:Module {
                    param ($Token)
                    Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 125)) -TimeoutSeconds 5
                } $script:TestToken
                if ($PSVersionTable.PSEdition -eq 'Core') {
                    [int][Net.ServicePointManager]::SecurityProtocol | Should Be ([int][Net.SecurityProtocolType]'Tls')
                }
                else {
                    [int][Net.ServicePointManager]::SecurityProtocol | Should Be ([int][Net.SecurityProtocolType]'Tls, Tls12')
                }
            }
            finally {
                [Net.ServicePointManager]::SecurityProtocol = $original
            }
        }
    }

    Context 'HTTP seam' {
        It 'posts once with the session header, no redirects, basic parsing and the timeout' {
            Mock -ModuleName KNAT Invoke-WebRequest {
                $script:KNATTestCapture = [pscustomobject]@{
                    Uri                = [string]$Uri
                    Method             = [string]$Method
                    MaximumRedirection = $MaximumRedirection
                    UseBasicParsing    = [bool]$UseBasicParsing
                    ContentType        = $ContentType
                    # PowerShell 7.4 and later name the parameter ConnectionTimeoutSeconds (alias TimeoutSec).
                    TimeoutSec         = $(if ($PSVersionTable.PSEdition -eq 'Core') { Get-Variable -Name ConnectionTimeoutSeconds -ValueOnly -ErrorAction SilentlyContinue } else { $TimeoutSec })
                    Session            = [string]$Headers['session']
                    Accept             = [string]$Headers['Accept']
                    HeaderNames        = (@($Headers.Keys) | Sort-Object) -join ','
                    HeaderReference    = $Headers
                    Certificate        = $Certificate
                    BodyLength         = @($Body).Count
                }
                [pscustomobject]@{ StatusCode = 200; Headers = @{}; RawContentStream = (New-Object IO.MemoryStream(, [byte[]](123, 125))) }
            }
            $response = & $script:Module {
                param ($Token)
                Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 34, 97, 34, 125)) -TimeoutSeconds 42
            } $script:TestToken
            $capture = & $script:Module { $script:KNATTestCapture }

            Assert-MockCalled -ModuleName KNAT -CommandName Invoke-WebRequest -Times 1 -Exactly -Scope It
            $capture.Uri | Should BeExactly 'https://tanium.example.test/plugin/products/gateway/graphql'
            $capture.Method | Should Be 'Post'
            $capture.MaximumRedirection | Should Be 0
            $capture.UseBasicParsing | Should Be $true
            $capture.ContentType | Should BeExactly 'application/json'
            $capture.TimeoutSec | Should Be 42
            $capture.Session | Should BeExactly 'token-0123456789abcdefABCDEF0123'
            $capture.Accept | Should BeExactly 'application/json'
            $capture.HeaderNames | Should BeExactly 'Accept,session'
            $capture.Certificate | Should BeNullOrEmpty
            $capture.BodyLength | Should Be 5
            # The header dictionary is emptied after the request, so no error record keeps the token.
            $capture.HeaderReference.Count | Should Be 0
            $response.StatusCode | Should Be 200
            $response.Body | Should BeExactly '{}'
            $response.TransportError | Should Be 'None'
            $response.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.HttpResponse'
        }

        It 'passes a client certificate only when one is given' {
            Mock -ModuleName KNAT Invoke-WebRequest {
                $script:KNATTestCapture = $Certificate
                [pscustomobject]@{ StatusCode = 200; Headers = @{}; RawContentStream = (New-Object IO.MemoryStream(, [byte[]](123, 125))) }
            }
            $rsa = [System.Security.Cryptography.RSA]::Create(2048)
            $request = New-Object System.Security.Cryptography.X509Certificates.CertificateRequest('CN=KNAT Seam Test', $rsa, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
            $certificate = $request.CreateSelfSigned([datetimeoffset]::UtcNow.AddDays(-1), [datetimeoffset]::UtcNow.AddDays(30))
            $null = & $script:Module {
                param ($Token, $Certificate)
                Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 125)) -TimeoutSeconds 5 -ClientCertificate $Certificate
            } $script:TestToken $certificate
            $captured = & $script:Module { $script:KNATTestCapture }
            $captured.Thumbprint | Should BeExactly $certificate.Thumbprint
        }

        It 'reports a redirect returned as a response (Windows PowerShell shape) by host only' {
            Mock -ModuleName KNAT Invoke-WebRequest {
                [pscustomobject]@{ StatusCode = 302; Headers = @{ Location = 'https://login.other.example/sso?session=token-CANARY0123456789abcdef' }; RawContentStream = $null }
            }
            $response = & $script:Module {
                param ($Token)
                Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 125)) -TimeoutSeconds 5
            } $script:TestToken
            $response.StatusCode | Should Be 302
            $response.RedirectHost | Should BeExactly 'login.other.example'
            $response.Body | Should BeNullOrEmpty
        }

        It 'decodes the body as UTF-8 and scrubs anything that looks like a token' {
            Mock -ModuleName KNAT Invoke-WebRequest {
                $text = '{"data":{"name":"caf' + [char]0xE9 + '","echo":"token-CANARY0123456789abcdef"}}'
                $bytes = (New-Object Text.UTF8Encoding($false)).GetBytes($text)
                [pscustomobject]@{ StatusCode = 200; Headers = @{}; RawContentStream = (New-Object IO.MemoryStream(, $bytes)) }
            }
            $response = & $script:Module {
                param ($Token)
                Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 125)) -TimeoutSeconds 5
            } $script:TestToken
            $response.Body.Contains('caf' + [char]0xE9) | Should Be $true
            $response.Body.Contains('CANARY') | Should Be $false
            $response.Body.Contains('token-[REDACTED]') | Should Be $true
        }

        It 'refuses to read a body larger than 10 MB' {
            Mock -ModuleName KNAT Invoke-WebRequest {
                [pscustomobject]@{ StatusCode = 200; Headers = @{}; RawContentStream = (New-Object IO.MemoryStream(, (New-Object byte[] 10485761))) }
            }
            $response = & $script:Module {
                param ($Token)
                Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 125)) -TimeoutSeconds 5
            } $script:TestToken
            $response.BodyTooLarge | Should Be $true
            $response.Body | Should BeNullOrEmpty
        }

        It 'maps a terminating WebException to a transport error' {
            Mock -ModuleName KNAT Invoke-WebRequest {
                throw (New-Object System.Net.WebException('The remote name could not be resolved', $null, [System.Net.WebExceptionStatus]::NameResolutionFailure, $null))
            }
            $response = & $script:Module {
                param ($Token)
                Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 125)) -TimeoutSeconds 5
            } $script:TestToken
            $response.StatusCode | Should Be 0
            $response.TransportError | Should Be 'NameResolution'
        }

        It 'maps a non-terminating error with no response (SilentlyContinue path)' {
            Mock -ModuleName KNAT Invoke-WebRequest {
                Write-Error -Exception (New-Object System.Net.WebException('The operation has timed out', $null, [System.Net.WebExceptionStatus]::Timeout, $null))
            }
            $response = & $script:Module {
                param ($Token)
                Invoke-KNATTaniumHttpRequest -Uri 'https://tanium.example.test/plugin/products/gateway/graphql' -ApiToken $Token -Body ([byte[]](123, 125)) -TimeoutSeconds 5
            } $script:TestToken
            $response.StatusCode | Should Be 0
            $response.TransportError | Should Be 'Timeout'
        }
    }

    Context 'Web error normalization for both PowerShell hosts' {
        It 'reads the body from ErrorDetails when Windows PowerShell already consumed the response stream' {
            # Invoke-WebRequest in 5.1 reads the error body into ErrorDetails.Message, so the stream is empty.
            $webResponse = New-Object KNATTestTaniumWebResponse(400, $null, (New-Object byte[] 0))
            $exception = New-Object System.Net.WebException('The remote server returned an error: (400) Bad Request.', $null, [System.Net.WebExceptionStatus]::ProtocolError, $webResponse)
            $record = New-KNATTaniumTestWebErrorRecord -Exception $exception -Details '{"errors":[{"message":"Cannot query field x","extensions":{"code":"GRAPHQL_VALIDATION_FAILED"}}]}'
            $normalized = & $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record } $record
            $normalized.StatusCode | Should Be 400
            $normalized.Body | Should Match 'GRAPHQL_VALIDATION_FAILED'
        }

        It 'reads status, Location host and body from a Windows PowerShell ProtocolError' {
            $body = (New-Object Text.UTF8Encoding($false)).GetBytes('{"errors":[{"message":"denied token-CANARY0123456789abcdef"}]}')
            $webResponse = New-Object KNATTestTaniumWebResponse(403, $null, $body)
            $exception = New-Object System.Net.WebException('The remote server returned an error: (403) Forbidden.', $null, [System.Net.WebExceptionStatus]::ProtocolError, $webResponse)
            $record = New-KNATTaniumTestWebErrorRecord -Exception $exception
            $normalized = & $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record -RequestUri 'https://tanium.example.test/plugin/products/gateway/graphql' } $record
            $normalized.StatusCode | Should Be 403
            $normalized.TransportError | Should Be 'None'
            $normalized.Body.Contains('denied') | Should Be $true
            $normalized.Body.Contains('CANARY') | Should Be $false

            $redirect = New-Object KNATTestTaniumWebResponse(301, '/other/path', $null)
            $redirectException = New-Object System.Net.WebException('Moved', $null, [System.Net.WebExceptionStatus]::ProtocolError, $redirect)
            $redirectNormalized = & $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record -RequestUri 'https://tanium.example.test/plugin/products/gateway/graphql' } (New-KNATTaniumTestWebErrorRecord -Exception $redirectException)
            $redirectNormalized.StatusCode | Should Be 301
            $redirectNormalized.RedirectHost | Should BeExactly 'tanium.example.test'
        }

        It 'stops reading an error body larger than the limit' {
            $webResponse = New-Object KNATTestTaniumWebResponse(500, $null, (New-Object byte[] 2048))
            $exception = New-Object System.Net.WebException('Internal error', $null, [System.Net.WebExceptionStatus]::ProtocolError, $webResponse)
            $normalized = & $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record -MaximumBodyBytes 1024 } (New-KNATTaniumTestWebErrorRecord -Exception $exception)
            $normalized.StatusCode | Should Be 500
            $normalized.BodyTooLarge | Should Be $true
            $normalized.Body | Should BeNullOrEmpty
        }

        It 'treats a lost 5.1 redirect (MaximumRedirectExceeded) as a redirect without a host' {
            $record = New-KNATTaniumTestWebErrorRecord -Exception (New-Object InvalidOperationException('Too many automatic redirections were attempted.')) -ErrorId 'MaximumRedirectExceeded,Microsoft.PowerShell.Commands.InvokeWebRequestCommand'
            $normalized = & $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record } $record
            $normalized.StatusCode | Should Be 300
            $normalized.RedirectHost | Should BeExactly ''
        }

        It 'classifies trust, secure-channel, timeout, DNS and connection failures' {
            Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue
            $cases = @(
                @{ Exception = (New-Object System.Security.Authentication.AuthenticationException('The remote certificate is invalid according to the validation procedure.')); Expected = 'TrustFailure' }
                @{ Exception = (New-Object System.Security.Authentication.AuthenticationException('Authentication failed because the remote party has closed the transport stream.')); Expected = 'SecureChannel' }
                @{ Exception = (New-Object System.Net.WebException('Could not establish trust relationship', $null, [System.Net.WebExceptionStatus]::TrustFailure, $null)); Expected = 'TrustFailure' }
                @{ Exception = (New-Object System.Net.WebException('Could not create SSL/TLS secure channel', $null, [System.Net.WebExceptionStatus]::SecureChannelFailure, $null)); Expected = 'SecureChannel' }
                @{ Exception = (New-Object System.Threading.Tasks.TaskCanceledException('The request was canceled due to the configured HttpClient.Timeout', (New-Object System.TimeoutException('timed out')))); Expected = 'Timeout' }
                @{ Exception = (New-Object System.Net.Http.HttpRequestException('No such host is known.', (New-Object System.Net.Sockets.SocketException(11001)))); Expected = 'NameResolution' }
                @{ Exception = (New-Object System.Net.Http.HttpRequestException('Connection refused', (New-Object System.Net.Sockets.SocketException(10061)))); Expected = 'ConnectFailure' }
                @{ Exception = (New-Object System.Net.WebException('Unable to connect', $null, [System.Net.WebExceptionStatus]::ConnectFailure, $null)); Expected = 'ConnectFailure' }
                # A connection that was made and then dropped is not "could not connect".
                @{ Exception = (New-Object System.Net.WebException('The underlying connection was closed: An unexpected error occurred on a send.', (New-Object System.IO.IOException('Unable to read data from the transport connection.', (New-Object System.Net.Sockets.SocketException(10054)))), [System.Net.WebExceptionStatus]::SendFailure, $null)); Expected = 'ConnectionClosed' }
                @{ Exception = (New-Object System.Net.WebException('The underlying connection was closed', $null, [System.Net.WebExceptionStatus]::ConnectionClosed, $null)); Expected = 'ConnectionClosed' }
                @{ Exception = (New-Object System.Net.Http.HttpRequestException('An error occurred while sending the request.', (New-Object System.IO.IOException('reset', (New-Object System.Net.Sockets.SocketException(10054)))))); Expected = 'ConnectionClosed' }
                # The proxy, not the Tanium address.
                @{ Exception = (New-Object System.Net.WebException('The proxy name could not be resolved', $null, [System.Net.WebExceptionStatus]::ProxyNameResolutionFailure, $null)); Expected = 'Proxy' }
                @{ Exception = (New-Object System.Net.WebException('Prohibited by proxy', $null, [System.Net.WebExceptionStatus]::RequestProhibitedByProxy, $null)); Expected = 'Proxy' }
                @{ Exception = (New-Object InvalidOperationException('Something else')); Expected = 'Other' }
            )
            foreach ($case in $cases) {
                $normalized = & $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record } (New-KNATTaniumTestWebErrorRecord -Exception $case.Exception)
                $normalized.StatusCode | Should Be 0
                $normalized.TransportError | Should Be $case.Expected
            }
            $timeoutRecord = New-KNATTaniumTestWebErrorRecord -Exception (New-Object InvalidOperationException('timeout')) -ErrorId 'ConnectionTimeoutReached,Microsoft.PowerShell.Commands.InvokeWebRequestCommand'
            (& $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record } $timeoutRecord).TransportError | Should Be 'Timeout'
        }

        It 'reads the PowerShell 7 HttpResponseException shape' {
            $type = 'Microsoft.PowerShell.Commands.HttpResponseException' -as [type]
            if ($PSVersionTable.PSEdition -ne 'Core') {
                $type | Should BeNullOrEmpty
                return
            }
            $message = New-Object System.Net.Http.HttpResponseMessage([System.Net.HttpStatusCode]::Found)
            $message.Headers.Location = [uri]'https://login.other.example/sso?x=1'
            $exception = [Microsoft.PowerShell.Commands.HttpResponseException]::new('Response status code does not indicate success: 302 (Found).', $message)
            $normalized = & $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record } (New-KNATTaniumTestWebErrorRecord -Exception $exception)
            $normalized.StatusCode | Should Be 302
            $normalized.RedirectHost | Should BeExactly 'login.other.example'

            $unauthorized = [Microsoft.PowerShell.Commands.HttpResponseException]::new('401', (New-Object System.Net.Http.HttpResponseMessage([System.Net.HttpStatusCode]::Unauthorized)))
            $record = New-KNATTaniumTestWebErrorRecord -Exception $unauthorized -Details '{"errors":[{"message":"bad token-CANARY0123456789abcdef"}]}'
            $normalized = & $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record } $record
            $normalized.StatusCode | Should Be 401
            $normalized.Body.Contains('CANARY') | Should Be $false

            $dns = [System.Net.Http.HttpRequestException]::new([System.Net.Http.HttpRequestError]::NameResolutionError, 'No such host is known.', $null, $null)
            (& $script:Module { param ($Record) ConvertFrom-KNATTaniumWebError -ErrorRecord $Record } (New-KNATTaniumTestWebErrorRecord -Exception $dns)).TransportError | Should Be 'NameResolution'
        }
    }

    Context 'HTTP error mapping' {
        $rows = @(
            @{ Status = 302; Redirect = 'login.other.example'; Code = 'KNAT_TANIUM_REDIRECT_REFUSED'; Pattern = 'redirect to login.other.example. KNAT does not follow redirects' }
            @{ Status = 401; Code = 'KNAT_TANIUM_TOKEN_REJECTED'; Pattern = 'Tanium rejected the API token' }
            @{ Status = 403; Code = 'KNAT_TANIUM_FORBIDDEN'; Pattern = 'set Tanium.api.clientCertificateMode to SmartCard' }
            @{ Status = 404; Code = 'KNAT_TANIUM_GATEWAY_NOT_FOUND'; Pattern = 'Tanium Gateway was not found' }
            @{ Status = 502; Code = 'KNAT_TANIUM_GATEWAY_UNAVAILABLE'; Pattern = 'Tanium Gateway service may be stopped' }
            @{ Status = 503; Code = 'KNAT_TANIUM_BUSY'; Pattern = 'Tanium Gateway is busy' }
            @{ Status = 500; Code = 'KNAT_TANIUM_SERVER_ERROR'; Pattern = 'HTTP 500' }
            @{ Status = 0; Transport = 'NameResolution'; Code = 'KNAT_TANIUM_UNREACHABLE'; Pattern = 'could not be resolved' }
            @{ Status = 0; Transport = 'ConnectFailure'; Code = 'KNAT_TANIUM_UNREACHABLE'; Pattern = 'could not connect to the Tanium server tanium.example.test on port 443' }
            @{ Status = 0; Transport = 'ConnectionClosed'; Code = 'KNAT_TANIUM_CONNECTION_CLOSED'; Pattern = 'the connection was closed before any answer came back' }
            @{ Status = 0; Transport = 'Proxy'; Code = 'KNAT_TANIUM_PROXY'; Pattern = 'web proxy set up in Windows' }
            @{ Status = 0; Transport = 'Other'; Code = 'KNAT_TANIUM_UNREACHABLE'; Pattern = 'Windows reported:' }
            @{ Status = 0; Transport = 'Timeout'; Code = 'KNAT_TANIUM_TIMEOUT'; Pattern = 'did not answer within the request timeout' }
            @{ Status = 0; Transport = 'TrustFailure'; Code = 'KNAT_TANIUM_TLS_TRUST'; Pattern = 'not trusted by Windows' }
            @{ Status = 0; Transport = 'SecureChannel'; Code = 'KNAT_TANIUM_TLS_HANDSHAKE'; Pattern = 'clientCertificateMode to SmartCard' }
        )
        foreach ($row in $rows) {
            It "maps HTTP $($row.Status) $($row.Transport) to $($row.Code)" {
                $settings = New-KNATTaniumTestSettings
                $transport = if ($row.ContainsKey('Transport')) { $row.Transport } else { 'None' }
                $redirect = if ($row.ContainsKey('Redirect')) { $row.Redirect } else { $null }
                $http = New-KNATTaniumTestHttpResponse -StatusCode $row.Status -TransportError $transport -RedirectHost $redirect -Body 'server said token-CANARY0123456789abcdef'
                $record = & $script:Module { param ($Settings, $Http) ConvertTo-KNATTaniumError -HttpResponse $Http -Settings $Settings } $settings $http
                $record.FullyQualifiedErrorId | Should BeExactly $row.Code
                $record.Exception.Message | Should Match ([regex]::Escape($row.Pattern))
                $record.Exception.Data['KnatCode'] | Should BeExactly $row.Code
                $record.TargetObject.Provider | Should BeExactly 'Tanium'
                $record.ToString().Contains('CANARY') | Should Be $false
                ([string]$record.TargetObject.TechnicalMessage).Contains('CANARY') | Should Be $false
            }
        }

        It 'names the port of the saved address in a connect failure' {
            $settings = New-KNATTaniumTestSettings -Api @{ serverUrl = 'https://tanium.example.test:8443' }
            $http = New-KNATTaniumTestHttpResponse -StatusCode 0 -TransportError 'ConnectFailure'
            $record = & $script:Module { param ($Settings, $Http) ConvertTo-KNATTaniumError -HttpResponse $Http -Settings $Settings } $settings $http
            $record.Exception.Message | Should Match 'on port 8443'
        }

        It 'names only the Location host in a redirect refusal' {
            $settings = New-KNATTaniumTestSettings
            $record = & $script:Module {
                param ($Settings)
                ConvertTo-KNATTaniumError -Settings $Settings -HttpResponse ([pscustomobject]@{ StatusCode = 307; Body = $null; BodyTooLarge = $false; RedirectHost = 'login.other.example'; TransportError = 'None'; TransportMessage = $null })
            } $settings
            $record.Exception.Message | Should Not Match 'sso|session|https://'
        }

        It 'tells the operator how to replace a rejected saved token' {
            $settings = New-KNATTaniumTestSettings
            $record = & $script:Module { param ($Settings) ConvertTo-KNATTaniumError -Settings $Settings -HttpResponse ([pscustomobject]@{ StatusCode = 401; Body = ''; BodyTooLarge = $false; RedirectHost = $null; TransportError = 'None'; TransportMessage = $null }) -SavedCredential } $settings
            $record.Exception.Message | Should Match 'Remove-KNATTaniumApiToken'
        }

        It 'gives the smart-card hint on a handshake failure in SmartCard mode and no mode hint on 403' {
            $settings = New-KNATTaniumTestSettings -Api @{ clientCertificateMode = 'SmartCard' }
            $handshake = & $script:Module { param ($Settings) ConvertTo-KNATTaniumError -Settings $Settings -HttpResponse ([pscustomobject]@{ StatusCode = 0; Body = $null; BodyTooLarge = $false; RedirectHost = $null; TransportError = 'SecureChannel'; TransportMessage = 'x' }) } $settings
            $handshake.Exception.Message | Should Match 'PIN prompt was cancelled'
            $forbidden = & $script:Module { param ($Settings) ConvertTo-KNATTaniumError -Settings $Settings -HttpResponse ([pscustomobject]@{ StatusCode = 403; Body = ''; BodyTooLarge = $false; RedirectHost = $null; TransportError = 'None'; TransportMessage = $null }) } $settings
            $forbidden.Exception.Message | Should Not Match 'clientCertificateMode'
        }

        It 'maps an oversized body to RESULT_TOO_LARGE' {
            $settings = New-KNATTaniumTestSettings
            $record = & $script:Module { param ($Settings) ConvertTo-KNATTaniumError -Settings $Settings -HttpResponse ([pscustomobject]@{ StatusCode = 200; Body = $null; BodyTooLarge = $true; RedirectHost = $null; TransportError = 'None'; TransportMessage = $null }) } $settings
            $record.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_RESULT_TOO_LARGE'
        }
    }

    Context 'Step-by-step network check' {
        # These use the loopback adapter and a name under .invalid (reserved, never registered),
        # so nothing leaves this PC except that one name lookup.
        $runCheck = {
            param ([string]$GraphqlUri)
            & $script:Module {
                param ($GraphqlUri)
                Test-KNATTaniumNetworkPath -Settings ([pscustomobject]@{ GraphqlUri = $GraphqlUri; ClientCertificateMode = 'None' }) -StepTimeoutSeconds 3
            } $GraphqlUri
        }

        It 'reports a missing address as one failed step' {
            $rows = @(& $runCheck '')
            $rows.Count | Should Be 1
            $rows[0].Check | Should BeExactly 'Address'
            $rows[0].Outcome | Should BeExactly 'Failed'
        }

        It 'stops at the name when Windows cannot find the server' {
            $rows = @(& $runCheck 'https://knat-no-such-server.invalid/plugin/products/gateway/graphql')
            $rows.Count | Should Be 7
            (@($rows | ForEach-Object { $_.Step }) -join ',') | Should BeExactly '1,2,3,4,5,6,7'
            $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.NetworkCheck'
            $rows[0].Detail | Should Match 'knat-no-such-server.invalid on port 443'
            $rows[1].Check | Should BeExactly 'Find the server name'
            $rows[1].Outcome | Should BeExactly 'Failed'
            $rows[3].Outcome | Should BeExactly 'Skipped'
            $rows[4].Outcome | Should BeExactly 'Skipped'
            $rows[5].Check | Should BeExactly 'Answer without an API key'
            $rows[5].Outcome | Should BeExactly 'Skipped'
            $rows[6].Check | Should BeExactly 'What this means'
            $rows[6].Outcome | Should BeExactly 'Failed'
            $rows[6].Detail | Should Match 'cannot find the server name'
        }

        It "adds what KNAT's request reported when the caller passes it on" {
            $rows = @(& $script:Module {
                    $settings = [pscustomobject]@{ GraphqlUri = 'https://knat-no-such-server.invalid/plugin/products/gateway/graphql'; ClientCertificateMode = 'None' }
                    Test-KNATTaniumNetworkPath -Settings $settings -StepTimeoutSeconds 3 -FailureCode 'KNAT_TANIUM_UNREACHABLE' `
                        -FailureDetail 'The remote name could not be resolved token-CANARY0123456789abcdef' -RequestTimeoutSeconds 60
                })
            $rows.Count | Should Be 8
            $rows[6].Check | Should BeExactly "KNAT's request"
            $rows[6].Outcome | Should BeExactly 'Failed'
            $rows[6].Detail | Should Match 'Windows reported: The remote name could not be resolved'
            $rows[6].Detail | Should Match '\(KNAT_TANIUM_UNREACHABLE\)$'
            $rows[6].Detail.Contains('CANARY') | Should Be $false
            $rows[7].Check | Should BeExactly 'What this means'
        }

        It 'reports a port that nothing listens on' {
            $listener = New-Object System.Net.Sockets.TcpListener -ArgumentList ([System.Net.IPAddress]::Loopback), 0
            $listener.Start()
            $port = $listener.LocalEndpoint.Port
            $listener.Stop()
            $rows = @(& $runCheck ('https://127.0.0.1:{0}/plugin/products/gateway/graphql' -f $port))
            $rows[1].Outcome | Should BeExactly 'Skipped'
            $rows[3].Check | Should BeExactly ('Connect to port {0}' -f $port)
            $rows[3].Outcome | Should BeExactly 'Failed'
            $rows[4].Outcome | Should BeExactly 'Skipped'
            $rows[5].Outcome | Should BeExactly 'Skipped'
            $rows[-1].Detail | Should Match ('port {0} does not answer' -f $port)
        }

        It 'reports a port that answers but does not speak TLS, and sends no request' {
            $listener = New-Object System.Net.Sockets.TcpListener -ArgumentList ([System.Net.IPAddress]::Loopback), 0
            $listener.Start()
            try {
                $port = $listener.LocalEndpoint.Port
                $accept = $listener.AcceptTcpClientAsync()
                $rows = @(& $runCheck ('https://127.0.0.1:{0}/plugin/products/gateway/graphql' -f $port))
                $rows[3].Outcome | Should BeExactly 'Passed'
                $rows[4].Check | Should BeExactly 'Secure connection (TLS)'
                $rows[4].Outcome | Should BeExactly 'Failed'
                # No test request goes to a server that did not complete the handshake.
                $rows[5].Check | Should BeExactly 'Answer without an API key'
                $rows[5].Outcome | Should BeExactly 'Skipped'
                $rows[-1].Outcome | Should BeExactly 'Failed'
                $rows[-1].Detail | Should Match 'will not set up a secure connection'
                # Whatever reached the listener is a TLS hello, never an HTTP request or a token.
                $accept.Wait(2000) | Should Be $true
                $server = $accept.Result
                try {
                    $buffer = New-Object byte[] 4096
                    $stream = $server.GetStream()
                    $stream.ReadTimeout = 500
                    $read = 0
                    try { $read = $stream.Read($buffer, 0, $buffer.Length) } catch { $read = 0 }
                    $text = [System.Text.Encoding]::ASCII.GetString($buffer, 0, $read)
                    $text.Contains('POST') | Should Be $false
                    $text.Contains('token-') | Should Be $false
                    $text.Contains('session') | Should Be $false
                }
                finally {
                    $server.Close()
                }
            }
            finally {
                $listener.Stop()
            }
        }

        It 'never changes certificate validation and never handles the key' {
            $text = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Tanium\Test-KNATTaniumNetworkPath.ps1'))
            $text.Contains('ValidationCallback') | Should Be $false
            $text.Contains('Invoke-WebRequest') | Should Be $false
            $text.Contains('ApiToken') | Should Be $false
            # The test request has a fixed body and no session header.
            $text.Contains('session') | Should Be $false
            $text.Contains('SecureString') | Should Be $false
            $text.Contains('Content-Length: 2`r`nConnection: close`r`n`r`n{{}}') | Should Be $true
            # The only certificate callback answers "no client certificate"; the server
            # certificate callback stays $null, so Windows validates it.
            $text.Contains('-ArgumentList $client.GetStream(), $false, $null, $chooseNone') | Should Be $true
            $text.Contains('return $null') | Should Be $true
        }
    }

    Context 'GraphQL error mapping' {
        $rows = @(
            @{ Json = '[{"message":"Syntax Error","extensions":{"code":"graphql_parse_failed"}}]'; Code = 'KNAT_TANIUM_SCHEMA_MISMATCH' }
            @{ Json = '[{"message":"Cannot query field","extensions":{"code":"GRAPHQL_VALIDATION_FAILED"}}]'; Code = 'KNAT_TANIUM_SCHEMA_MISMATCH' }
            @{ Json = '[{"message":"too complex","extensions":{"code":"complexity_limit_exceeded"}}]'; Code = 'KNAT_TANIUM_RESULT_TOO_LARGE' }
            @{ Json = '[{"message":"rpc error: ResourceExhausted","extensions":{"code":"downstream_service_error"}}]'; Code = 'KNAT_TANIUM_RESULT_TOO_LARGE' }
            @{ Json = '[{"message":"no sensor","extensions":{"code":"validation_failed","fieldPath":["edges","node","sensorReadings"],"argumentErrors":[{"code":"validation_exists"}]}}]'; Code = 'KNAT_TANIUM_SENSOR_UNKNOWN' }
            @{ Json = '[{"message":"not registered","extensions":{"code":"validation_unregistered"}}]'; Code = 'KNAT_TANIUM_SENSOR_NOT_REGISTERED' }
            @{ Json = '[{"message":"needs params","extensions":{"argumentErrors":[{"code":"validation_param_missing"}]}}]'; Code = 'KNAT_TANIUM_SENSOR_PARAMETERS_REQUIRED' }
            @{ Json = '[{"message":"deadline","extensions":{"code":"validation_deadline_exceeded"}}]'; Code = 'KNAT_TANIUM_DEADLINE_EXCEEDED' }
            @{ Json = '[{"message":"needs Interact","extensions":{"code":"incompatible_solution"}}]'; Code = 'KNAT_TANIUM_SOLUTION_MISSING' }
            @{ Json = '[{"message":"no","extensions":{"code":"insufficient_permissions"}}]'; Code = 'KNAT_TANIUM_FORBIDDEN' }
            @{ Json = '[{"message":"odd failure token-CANARY0123456789abcdef"}]'; Code = 'KNAT_TANIUM_GRAPHQL_ERROR' }
        )
        foreach ($row in $rows) {
            It "maps $($row.Json) to $($row.Code)" {
                $settings = New-KNATTaniumTestSettings
                $record = & $script:Module {
                    param ($Settings, $Json)
                    $errors = @(ConvertFrom-KNATTaniumGraphQLError -InputObject (ConvertFrom-Json -InputObject $Json))
                    ConvertTo-KNATTaniumError -Settings $Settings -GraphQLError $errors
                } $settings $row.Json
                $record.FullyQualifiedErrorId | Should BeExactly $row.Code
                $record.ToString().Contains('CANARY') | Should Be $false
            }
        }

        It 'lists every unavailable endpoint field' {
            $settings = New-KNATTaniumTestSettings
            $record = & $script:Module {
                param ($Settings)
                $json = '[{"message":"a","extensions":{"code":"validation_exists","fieldPath":["edges","node","primaryUser"]}},{"message":"b","extensions":{"code":"validation_exists","fieldPath":["edges","node","lastLoggedInUser"]}},{"message":"c","extensions":{"code":"validation_exists","fieldPath":["edges","node","primaryUser"]}}]'
                ConvertTo-KNATTaniumError -Settings $Settings -GraphQLError @(ConvertFrom-KNATTaniumGraphQLError -InputObject (ConvertFrom-Json -InputObject $json))
            } $settings
            $record.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_FIELD_UNAVAILABLE'
            (@($record.Exception.Data['UnavailableFields']) -join ',') | Should BeExactly 'primaryUser,lastLoggedInUser'
            $record.Exception.Data['GraphQLCode'] | Should BeExactly 'validation_exists'
            $record.Exception.Data['FieldPath'] | Should BeExactly 'edges.node.primaryUser'
        }

        It 'normalizes messages, extension messages and paths under strict mode' {
            $errors = & $script:Module {
                Set-StrictMode -Version Latest
                $json = '[{"message":"outer","path":["endpoints",0],"extensions":{"message":"inner"}},"plain text",null]'
                @(ConvertFrom-KNATTaniumGraphQLError -InputObject (ConvertFrom-Json -InputObject $json))
            }
            @($errors).Count | Should Be 2
            $errors[0].Message | Should BeExactly 'outer (inner)'
            $errors[0].Path | Should BeExactly 'endpoints.0'
            $errors[0].Code | Should BeNullOrEmpty
            $errors[1].Message | Should BeExactly 'plain text'
        }
    }

    Context 'GraphQL layer' {
        Mock -ModuleName KNAT Invoke-KNATTaniumHttpRequest {
            $null = $script:KNATTestTaniumRequests.Add([pscustomobject]@{
                    Uri            = [string]$Uri
                    Body           = (New-Object Text.UTF8Encoding($false)).GetString($Body)
                    FirstByte      = $Body[0]
                    TimeoutSeconds = $TimeoutSeconds
                    HasCertificate = ($null -ne $ClientCertificate)
                    TokenIsSecure  = ($ApiToken -is [System.Security.SecureString])
                })
            $script:KNATTestTaniumQueue.Dequeue()
        }

        It 'sends the constant query with variables as UTF-8 JSON and returns the data' {
            Set-KNATTaniumTestQueue -Items @(New-KNATTaniumTestHttpResponse -Body '{"data":{"endpoints":{"totalRecords":0,"edges":[],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}')
            $settings = New-KNATTaniumTestSettings
            $response = & $script:Module {
                param ($Settings, $Token)
                $variables = [ordered]@{ first = 5; filter = [ordered]@{ path = 'name'; op = 'EQ'; value = ('caf' + [char]0xE9) }; names = [object[]]@('one') }
                Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatEndpointByName' -Variables $variables -ApiToken $Token
            } $settings $script:TestToken
            $requests = Get-KNATTaniumTestRequests
            @($requests).Count | Should Be 1
            $requests[0].Uri | Should BeExactly 'https://tanium.example.test/plugin/products/gateway/graphql'
            $requests[0].FirstByte | Should Be 123
            $requests[0].TimeoutSeconds | Should Be 60
            $requests[0].HasCertificate | Should Be $false
            $requests[0].TokenIsSecure | Should Be $true
            $sent = ConvertFrom-Json -InputObject $requests[0].Body
            $sent.query | Should Match '^query KnatEndpointByName\('
            $sent.variables.first | Should Be 5
            $sent.variables.filter.value | Should BeExactly ('caf' + [char]0xE9)
            @($sent.variables.names).Count | Should Be 1
            $requests[0].Body.Contains('"names":["one"]') | Should Be $true
            $requests[0].Body.Contains('token-') | Should Be $false
            $response.PSObject.TypeNames[0] | Should Be 'KNAT.Tanium.GraphQLResponse'
            $response.Partial | Should Be $false
            $response.Attempts | Should Be 1
            $response.Data.endpoints.totalRecords | Should Be 0
        }

        It 'retries HTTP 503 once after the configured delay and then succeeds' {
            Set-KNATTaniumTestQueue -Items @(
                (New-KNATTaniumTestHttpResponse -StatusCode 503 -Body 'busy'),
                (New-KNATTaniumTestHttpResponse -Body '{"data":{"now":"2026-12-09T10:00:00Z","currentUserContext":{"user":{"id":"1"},"persona":{"id":"2","name":"p"}}}}')
            )
            $settings = New-KNATTaniumTestSettings -Api @{ busyRetryCount = 1; busyRetryDelaySeconds = 15 }
            $response = & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatConnectionTest' -ApiToken $Token } $settings $script:TestToken
            $response.Attempts | Should Be 2
            Assert-MockCalled -ModuleName KNAT -CommandName Start-Sleep -Times 1 -Exactly -Scope It -ParameterFilter { $Seconds -eq 15 }
        }

        It 'reports KNAT_TANIUM_BUSY after the retries are used up' {
            Set-KNATTaniumTestQueue -Items @((New-KNATTaniumTestHttpResponse -StatusCode 503), (New-KNATTaniumTestHttpResponse -StatusCode 503), (New-KNATTaniumTestHttpResponse -StatusCode 503))
            $settings = New-KNATTaniumTestSettings -Api @{ busyRetryCount = 2; busyRetryDelaySeconds = 10 }
            $failure = Get-KNATTaniumTestError { & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatConnectionTest' -ApiToken $Token } $settings $script:TestToken }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_BUSY'
            $failure.Exception.Message | Should Match 'waited 20 seconds and tried 3 time'
            $failure.TargetObject.Retryable | Should Be $true
            @(Get-KNATTaniumTestRequests).Count | Should Be 3
        }

        It 'never retries with -NoBusyRetry' {
            Set-KNATTaniumTestQueue -Items @((New-KNATTaniumTestHttpResponse -StatusCode 503), (New-KNATTaniumTestHttpResponse))
            $settings = New-KNATTaniumTestSettings
            $failure = Get-KNATTaniumTestError { & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatConnectionTest' -ApiToken $Token -NoBusyRetry } $settings $script:TestToken }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_BUSY'
            @(Get-KNATTaniumTestRequests).Count | Should Be 1
            Assert-MockCalled -ModuleName KNAT -CommandName Start-Sleep -Times 0 -Exactly -Scope It
        }

        $statusRows = @(
            @{ Status = 302; Code = 'KNAT_TANIUM_REDIRECT_REFUSED' }
            @{ Status = 401; Code = 'KNAT_TANIUM_TOKEN_REJECTED' }
            @{ Status = 403; Code = 'KNAT_TANIUM_FORBIDDEN' }
            @{ Status = 404; Code = 'KNAT_TANIUM_GATEWAY_NOT_FOUND' }
        )
        foreach ($statusRow in $statusRows) {
            It "throws $($statusRow.Code) for HTTP $($statusRow.Status) without a retry" {
                Set-KNATTaniumTestQueue -Items @(New-KNATTaniumTestHttpResponse -StatusCode $statusRow.Status -RedirectHost 'elsewhere.example')
                $settings = New-KNATTaniumTestSettings
                $failure = Get-KNATTaniumTestError { & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatConnectionTest' -ApiToken $Token } $settings $script:TestToken }
                $failure.FullyQualifiedErrorId | Should BeExactly $statusRow.Code
                @(Get-KNATTaniumTestRequests).Count | Should Be 1
            }
        }

        It 'maps a 400 that carries GraphQL errors from the errors' {
            Set-KNATTaniumTestQueue -Items @(New-KNATTaniumTestHttpResponse -StatusCode 400 -Body '{"errors":[{"message":"Cannot query field x","extensions":{"code":"GRAPHQL_VALIDATION_FAILED"}}]}')
            $settings = New-KNATTaniumTestSettings
            $failure = Get-KNATTaniumTestError { & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatConnectionTest' -ApiToken $Token } $settings $script:TestToken }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_SCHEMA_MISMATCH'
        }

        It 'returns errors with data as warnings when the root field is present' {
            Set-KNATTaniumTestQueue -Items @(New-KNATTaniumTestHttpResponse -Body '{"data":{"now":"2026-12-09T10:00:00Z","currentUserContext":{"user":{"id":"1"},"persona":null}},"errors":[{"message":"persona lookup failed","path":["currentUserContext","persona"],"extensions":{"code":"downstream_service_error"}}]}')
            $settings = New-KNATTaniumTestSettings
            $response = & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatConnectionTest' -ApiToken $Token } $settings $script:TestToken
            $response.Partial | Should Be $true
            @($response.Warnings).Count | Should Be 1
            @($response.Warnings)[0] | Should Match '^KNAT_TANIUM_PARTIAL: .*downstream_service_error.*persona lookup failed'
            $response.Data.currentUserContext.user.id | Should BeExactly '1'
        }

        It 'throws the mapped error when errors come with data whose root field is null' {
            Set-KNATTaniumTestQueue -Items @(New-KNATTaniumTestHttpResponse -Body '{"data":{"endpoints":null},"errors":[{"message":"no data","path":["endpoints"],"extensions":{"code":"validation_exists","fieldPath":["edges","node","primaryUser"]}}]}')
            $settings = New-KNATTaniumTestSettings
            $failure = Get-KNATTaniumTestError { & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatEndpointByNameWithUser' -ApiToken $Token } $settings $script:TestToken }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_FIELD_UNAVAILABLE'
            (@($failure.Exception.Data['UnavailableFields']) -join ',') | Should BeExactly 'primaryUser'
        }

        It 'throws the mapped error for data:null with errors' {
            Set-KNATTaniumTestQueue -Items @(New-KNATTaniumTestHttpResponse -Body '{"data":null,"errors":[{"message":"denied","extensions":{"code":"insufficient_permissions"}}]}')
            $settings = New-KNATTaniumTestSettings
            $failure = Get-KNATTaniumTestError { & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatConnectionTest' -ApiToken $Token } $settings $script:TestToken }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_FORBIDDEN'
        }

        $invalidBodies = @(
            @{ Name = 'data:null without errors'; Body = '{"data":null}' }
            @{ Name = 'neither data nor errors'; Body = '{"extensions":{}}' }
            @{ Name = 'a JSON array'; Body = '[1,2]' }
            @{ Name = 'text that is not JSON'; Body = '<html>Sign in</html>' }
            @{ Name = 'an empty body'; Body = '' }
        )
        foreach ($invalidBody in $invalidBodies) {
            It "reports KNAT_TANIUM_INVALID_RESPONSE for $($invalidBody.Name)" {
                Set-KNATTaniumTestQueue -Items @(New-KNATTaniumTestHttpResponse -Body $invalidBody.Body)
                $settings = New-KNATTaniumTestSettings
                $failure = Get-KNATTaniumTestError { & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'KnatConnectionTest' -ApiToken $Token } $settings $script:TestToken }
                $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_INVALID_RESPONSE'
            }
        }

        It 'refuses a query name that is not one of the constant documents before any request' {
            Set-KNATTaniumTestQueue -Items @()
            $settings = New-KNATTaniumTestSettings
            $failure = Get-KNATTaniumTestError { & $script:Module { param ($Settings, $Token) Invoke-KNATTaniumGraphQL -Settings $Settings -QueryName 'mutation { deleteEverything }' -ApiToken $Token } $settings $script:TestToken }
            $failure | Should Not BeNullOrEmpty
            @(Get-KNATTaniumTestRequests).Count | Should Be 0
        }
    }

    Context 'Constant-query guard' {
        $refused = @(
            @{ Name = 'a mutation'; Text = 'mutation KnatX { deleteEndpoint(id: 1) { id } }' }
            @{ Name = 'an anonymous mutation'; Text = 'mutation { a }' }
            @{ Name = 'a subscription'; Text = 'subscription KnatWatch { endpoints { id } }' }
            @{ Name = 'a query followed by a mutation'; Text = "query KnatA { now }`nmutation KnatB { x }" }
            @{ Name = 'a query with an inline mutation keyword'; Text = 'query KnatA { now } MUTATION KnatB { x }' }
            @{ Name = 'a query without a Knat name'; Text = 'query Other { now }' }
            @{ Name = 'an anonymous query'; Text = '{ now }' }
            @{ Name = 'empty text'; Text = ' ' }
        )
        foreach ($case in $refused) {
            It "refuses $($case.Name)" {
                $failure = Get-KNATTaniumTestError { & $script:Module { param ($Text) Assert-KNATTaniumQueryText -Text $Text } $case.Text }
                $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_QUERY_REFUSED'
            }
        }

        It 'accepts every shipped query document and keeps each one read-only' {
            $names = & $script:Module { Get-KNATTaniumQueryText -ListNames }
            @($names).Count | Should Be 20
            foreach ($name in $names) {
                $document = & $script:Module { param ($Name) Get-KNATTaniumQueryText -Name $Name } $name
                $document.Text | Should Match ('^query ' + $name + '\b')
                { & $script:Module { param ($Text) Assert-KNATTaniumQueryText -Text $Text } $document.Text } | Should Not Throw
                $document.RootField | Should Match '^(currentUserContext|endpoints|computerGroups|computerGroup|schemaType|sensors)$'
                # Windows PowerShell 5.1's ConvertFrom-Json reads a "__type" key as a .NET type hint and
                # fails, so an introspection field must always be aliased.
                $document.Text | Should Not Match '(?m)^\s*__\w+'
            }
        }

        It 'parses an aliased introspection response in this host' {
            $parsed = ConvertFrom-Json -InputObject '{"data":{"schemaType":{"name":"Endpoint","fields":[{"name":"id"}]}}}'
            $parsed.data.schemaType.name | Should Be 'Endpoint'
        }

        It 'keeps the query file free of mutation keywords and fields KNAT must not read' {
            $text = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Tanium\Get-KNATTaniumQueryText.ps1'))
            foreach ($forbidden in @('mutation', 'subscription', 'silentUninstallString', 'expression', 'maxAge', 'question {')) {
                $text.IndexOf($forbidden, [StringComparison]::OrdinalIgnoreCase) | Should Be -1
            }
        }
    }

    Context 'Paging' {
        Mock -ModuleName KNAT Invoke-KNATTaniumGraphQL {
            $copy = [ordered]@{}
            foreach ($key in $Variables.Keys) { $copy[$key] = $Variables[$key] }
            $null = $script:KNATTestTaniumRequests.Add([pscustomobject]$copy)
            $next = $script:KNATTestTaniumQueue.Dequeue()
            if ($next -is [System.Management.Automation.ErrorRecord]) {
                throw $next
            }
            $next
        }

        $newPage = {
            param ([string[]]$Names, [bool]$HasNext, [AllowNull()][string]$Cursor, [int]$Total = 5)
            $edges = @(foreach ($name in $Names) { [pscustomobject]@{ node = $(if ($name -eq '<null>') { $null } else { [pscustomobject]@{ name = $name } }) } })
            [pscustomobject]@{
                Data       = [pscustomobject]@{ endpoints = [pscustomobject]@{ totalRecords = $Total; edges = $edges; pageInfo = [pscustomobject]@{ hasNextPage = $HasNext; endCursor = $Cursor } } }
                Warnings   = @()
                DurationMs = [long]4
            }
        }

        It 'follows endCursor, sends first and after, and skips null nodes' {
            Set-KNATTaniumTestQueue -Items @((& $newPage @('a', '<null>', 'b') $true 'c1'), (& $newPage @('c') $false $null))
            $settings = New-KNATTaniumTestSettings -Api @{ pageSize = 3 }
            $result = & $script:Module {
                param ($Settings, $Token)
                Invoke-KNATTaniumPagedQuery -Settings $Settings -QueryName 'KnatEndpointByName' -Variables ([ordered]@{ after = 'stale'; filter = 'f' }) -ConnectionPath 'endpoints' -MaximumResults 10 -ApiToken $Token
            } $settings $script:TestToken
            $requests = Get-KNATTaniumTestRequests
            @($requests).Count | Should Be 2
            $requests[0].first | Should Be 3
            ($null -eq $requests[0].PSObject.Properties['after']) | Should Be $true
            $requests[0].filter | Should BeExactly 'f'
            $requests[1].after | Should BeExactly 'c1'
            (@($result.Items | ForEach-Object { $_.name }) -join ',') | Should BeExactly 'a,b,c'
            $result.Truncated | Should Be $false
            $result.TotalRecords | Should Be 5
            $result.Pages | Should Be 2
            $result.DurationMs | Should Be 8
        }

        It 'stops at MaximumResults and reports a truncated result' {
            Set-KNATTaniumTestQueue -Items @((& $newPage @('a', 'b') $true 'c1'), (& $newPage @('c', 'd') $true 'c2'))
            $settings = New-KNATTaniumTestSettings -Api @{ pageSize = 2 }
            $result = & $script:Module {
                param ($Settings, $Token)
                Invoke-KNATTaniumPagedQuery -Settings $Settings -QueryName 'KnatEndpointByName' -ConnectionPath 'endpoints' -MaximumResults 3 -ApiToken $Token
            } $settings $script:TestToken
            $requests = Get-KNATTaniumTestRequests
            $requests[1].first | Should Be 1
            @($result.Items).Count | Should Be 3
            $result.Truncated | Should Be $true
        }

        It 'stops with KNAT_TANIUM_CURSOR_EXPIRED when the cursor does not advance' {
            Set-KNATTaniumTestQueue -Items @((& $newPage @('a') $true 'c1'), (& $newPage @('b') $true 'c1'))
            $settings = New-KNATTaniumTestSettings -Api @{ pageSize = 1 }
            $result = & $script:Module {
                param ($Settings, $Token)
                Invoke-KNATTaniumPagedQuery -Settings $Settings -QueryName 'KnatEndpointByName' -ConnectionPath 'endpoints' -MaximumResults 10 -ApiToken $Token
            } $settings $script:TestToken
            @($result.Items).Count | Should Be 2
            $result.Truncated | Should Be $true
            (@($result.Warnings) -join ' ') | Should Match '^KNAT_TANIUM_CURSOR_EXPIRED'
        }

        It 'keeps the records of earlier pages when a later cursor is refused' {
            $cursorFailure = & $script:Module { New-KNATTaniumFailure -Code 'KNAT_TANIUM_GRAPHQL_ERROR' -Category 'OperationFailed' -Message 'Tanium Gateway returned an error: invalid cursor' }
            Set-KNATTaniumTestQueue -Items @((& $newPage @('a') $true 'c1'), $cursorFailure)
            $settings = New-KNATTaniumTestSettings -Api @{ pageSize = 1 }
            $result = & $script:Module {
                param ($Settings, $Token)
                Invoke-KNATTaniumPagedQuery -Settings $Settings -QueryName 'KnatEndpointByName' -ConnectionPath 'endpoints' -MaximumResults 10 -ApiToken $Token
            } $settings $script:TestToken
            @($result.Items).Count | Should Be 1
            $result.Truncated | Should Be $true
            (@($result.Warnings) -join ' ') | Should Match 'KNAT_TANIUM_CURSOR_EXPIRED'
        }

        It 'rethrows a failure on the first page' {
            $firstFailure = & $script:Module { New-KNATTaniumFailure -Code 'KNAT_TANIUM_GRAPHQL_ERROR' -Category 'OperationFailed' -Message 'invalid cursor' }
            Set-KNATTaniumTestQueue -Items @($firstFailure)
            $settings = New-KNATTaniumTestSettings
            $failure = Get-KNATTaniumTestError {
                & $script:Module {
                    param ($Settings, $Token)
                    Invoke-KNATTaniumPagedQuery -Settings $Settings -QueryName 'KnatEndpointByName' -ConnectionPath 'endpoints' -MaximumResults 10 -ApiToken $Token
                } $settings $script:TestToken
            }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_GRAPHQL_ERROR'
        }
    }

    Context 'Strict-mode accessors and dates' {
        It 'reads nested values from objects and dictionaries and returns null for missing segments' {
            $state = & $script:Module {
                Set-StrictMode -Version Latest
                $object = ConvertFrom-Json -InputObject '{"a":{"b":{"c":5},"list":[1,2],"text":"x"}}'
                $dictionary = @{ a = @{ b = 'y' } }
                [pscustomobject]@{
                    Value       = Get-KNATTaniumJsonValue -InputObject $object -Path 'a.b.c'
                    Missing     = Get-KNATTaniumJsonValue -InputObject $object -Path 'a.z.c'
                    ThroughText = Get-KNATTaniumJsonValue -InputObject $object -Path 'a.text.length'
                    List        = @(Get-KNATTaniumJsonValue -InputObject $object -Path 'a.list').Count
                    Dictionary  = Get-KNATTaniumJsonValue -InputObject $dictionary -Path 'a.b'
                    NullInput   = Get-KNATTaniumJsonValue -InputObject $null -Path 'a'
                }
            }
            $state.Value | Should Be 5
            $state.Missing | Should BeNullOrEmpty
            $state.ThroughText | Should BeNullOrEmpty
            $state.List | Should Be 2
            $state.Dictionary | Should BeExactly 'y'
            $state.NullInput | Should BeNullOrEmpty
        }

        It 'converts Tanium times to UTC whichever way the JSON parser returned them' {
            $state = & $script:Module {
                $parsed = ConvertFrom-Json -InputObject '{"t":"2026-12-09T10:00:00Z","o":"2026-12-09T12:00:00+02:00"}'
                [pscustomobject]@{
                    Parsed      = ConvertTo-KNATTaniumDateTime -Value $parsed.t
                    Offset      = ConvertTo-KNATTaniumDateTime -Value $parsed.o
                    Unspecified = ConvertTo-KNATTaniumDateTime -Value (New-Object DateTime(2026, 12, 9, 10, 0, 0, [DateTimeKind]::Unspecified))
                    Bad         = ConvertTo-KNATTaniumDateTime -Value 'not a date'
                    Number      = ConvertTo-KNATTaniumDateTime -Value 5
                }
            }
            $expected = New-Object DateTimeOffset(2026, 12, 9, 10, 0, 0, [TimeSpan]::Zero)
            $state.Parsed.UtcDateTime | Should Be $expected.UtcDateTime
            $state.Parsed.Offset | Should Be ([TimeSpan]::Zero)
            $state.Offset.UtcDateTime | Should Be $expected.UtcDateTime
            $state.Unspecified.UtcDateTime | Should Be $expected.UtcDateTime
            $state.Bad | Should BeNullOrEmpty
            $state.Number | Should BeNullOrEmpty
        }
    }

    Context 'Redaction canary' {
        It 'scrubs token-shaped text in plain text, log data and failures' {
            $state = & $script:Module {
                param ($Canary)
                $logData = Protect-KNATLogData -InputObject ([pscustomobject]@{ Message = "header was $Canary"; Nested = @{ Note = @("x $Canary") } })
                $failure = New-KNATTaniumFailure -Code 'KNAT_TANIUM_GRAPHQL_ERROR' -Category 'OperationFailed' -Message "bad $Canary" -TechnicalMessage "tech $Canary" -Target 'tanium.example.test'
                [pscustomobject]@{
                    Text    = Protect-KNATTaniumText -Text "a $Canary b"
                    Short   = Protect-KNATTaniumText -Text ('x' * 50) -MaximumLength 10
                    LogJson = ConvertTo-Json -InputObject $logData -Depth 8 -Compress
                    Failure = $failure
                }
            } $script:Canary
            $state.Text | Should BeExactly 'a token-[REDACTED] b'
            $state.Short.Length | Should Be 10
            $state.LogJson.Contains('CANARY') | Should Be $false
            $state.LogJson.Contains('token-[REDACTED]') | Should Be $true
            $state.Failure.Exception.Message.Contains('CANARY') | Should Be $false
            (ConvertTo-Json -InputObject $state.Failure.TargetObject -Depth 6 -Compress).Contains('CANARY') | Should Be $false
        }

        It 'writes no token to the application log' {
            $logPath = Join-Path -Path $TestDrive -ChildPath 'canary-log.jsonl'
            & $script:Module {
                param ($Canary, $Path)
                $event = New-KNATLogEvent -EventType 'CapabilityEvaluated' -FunctionName 'TaniumCanary' -Message "token was $Canary" -Data @{ Detail = "again $Canary"; Inner = [pscustomobject]@{ Value = $Canary } }
                $null = Write-KNATLogEvent -Event $event -Path $Path -AllowTemporaryFallback $false
            } $script:Canary $logPath
            $text = [IO.File]::ReadAllText($logPath)
            $text.Contains('TaniumCanary') | Should Be $true
            $text.Contains('CANARY') | Should Be $false
        }
    }

    Context 'Token format' {
        $invalid = @(
            @{ Name = 'no token- prefix'; Value = 'abcdefghij0123456789' }
            @{ Name = 'an upper-case prefix'; Value = 'TOKEN-abcdefghij0123456789' }
            @{ Name = 'fewer than 16 characters'; Value = 'token-abc' }
            @{ Name = 'a space'; Value = 'token-abcdefgh ijklmnop' }
            @{ Name = 'more than 512 characters'; Value = ('token-' + ('a' * 507)) }
            @{ Name = 'a non-ASCII character'; Value = ('token-abcdefghij0123' + [char]0xE9) }
        )
        foreach ($case in $invalid) {
            It "rejects a token with $($case.Name) without echoing it" {
                $secure = ConvertTo-SecureString -String $case.Value -AsPlainText -Force
                $failure = Get-KNATTaniumTestError { & $script:Module { param ($Token) Test-KNATTaniumApiTokenFormat -ApiToken $Token } $secure }
                $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_TANIUM_TOKEN_FORMAT'
                $failure.Exception.Message.Contains($case.Value) | Should Be $false
            }
        }

        It 'accepts a well-formed token' {
            (& $script:Module { param ($Token) Test-KNATTaniumApiTokenFormat -ApiToken $Token } $script:TestToken) | Should Be $true
            $edge = ConvertTo-SecureString -String ('token-' + ('a' * 506)) -AsPlainText -Force
            (& $script:Module { param ($Token) Test-KNATTaniumApiTokenFormat -ApiToken $Token } $edge) | Should Be $true
            $symbols = ConvertTo-SecureString -String 'token-Ab0._~+/=-Ab0._~+/=-' -AsPlainText -Force
            (& $script:Module { param ($Token) Test-KNATTaniumApiTokenFormat -ApiToken $Token } $symbols) | Should Be $true
        }
    }

    Context 'Static source checks' {
        $files = @(foreach ($folder in $taniumFolders) { Get-ChildItem -LiteralPath $folder -Filter '*.ps1' -File })

        It 'has Tanium source files to check' {
            $files.Count | Should Not Be 0
        }

        It 'has no [string] parameter named like a token or session in any Tanium function' {
            $offenders = New-Object System.Collections.Generic.List[string]
            foreach ($file in $files) {
                $tokens = $null
                $parseErrors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
                @($parseErrors).Count | Should Be 0
                $parameters = $ast.FindAll({ param ($node) $node -is [System.Management.Automation.Language.ParameterAst] }, $true)
                foreach ($parameter in $parameters) {
                    $name = $parameter.Name.VariablePath.UserPath
                    if ($name -match '(?i)token|session') {
                        # A token travels only as SecureString; a switch such as -TokenPersistence carries no text.
                        if ($parameter.StaticType -ne [System.Security.SecureString] -and $parameter.StaticType -ne [System.Management.Automation.SwitchParameter]) {
                            $offenders.Add(('{0}: ${1} [{2}]' -f $file.Name, $name, $parameter.StaticType.Name))
                        }
                    }
                }
            }
            ($offenders.ToArray() -join '; ') | Should BeExactly ''
        }

        It 'checks the loaded module the same way, so only SecureString carries a token' {
            $offenders = @(
                foreach ($command in @(Get-Command -Module KNAT -CommandType Function) + @(& $script:Module { Get-Command -CommandType Function | Where-Object { $_.Name -like '*KNATTanium*' } })) {
                    if ($command.Name -notlike '*Tanium*') { continue }
                    foreach ($parameter in $command.Parameters.Values) {
                        if ($parameter.Name -match '(?i)token|session' -and $parameter.ParameterType -eq [string]) {
                            '{0} -{1}' -f $command.Name, $parameter.Name
                        }
                    }
                }
            )
            ($offenders -join '; ') | Should BeExactly ''
        }

        It 'keeps Invoke-WebRequest in the single seam and never weakens certificate validation' {
            $allSource = @(Get-ChildItem -LiteralPath (Join-Path $sourceRoot 'Source\KNAT') -Filter '*.ps1' -File -Recurse)
            $callers = New-Object System.Collections.Generic.List[string]
            foreach ($file in $allSource) {
                $tokens = $null
                $parseErrors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
                $commands = $ast.FindAll({ param ($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)
                foreach ($command in $commands) {
                    $commandName = $command.GetCommandName()
                    if ($commandName -in @('Invoke-WebRequest', 'Invoke-RestMethod', 'iwr', 'irm', 'curl', 'wget')) {
                        $callers.Add(('{0}:{1}' -f $file.Name, $commandName))
                    }
                }
                $text = [IO.File]::ReadAllText($file.FullName)
                $text.Contains('SkipCertificateCheck') | Should Be $false
                $text.Contains('ServerCertificateValidationCallback') | Should Be $false
                $text.Contains('CheckCertificateRevocationList = $false') | Should Be $false
            }
            # 0.24.0: the Microsoft Update Catalog has its own two seams (search and download).
            (@($callers.ToArray() | Sort-Object) -join ',') | Should BeExactly 'Invoke-KNATTaniumHttpRequest.ps1:Invoke-WebRequest,Invoke-KNATUpdateCatalogRequest.ps1:Invoke-WebRequest,Save-KNATDownload.ps1:Invoke-WebRequest'
            $catalogSeam = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Endpoint\Invoke-KNATUpdateCatalogRequest.ps1'))
            $catalogSeam | Should Match "ValidatePattern\('\^https://www\\\.catalog\\\.update\\\.microsoft\\\.com/'\)"
            $seam = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Tanium\Invoke-KNATTaniumHttpRequest.ps1'))
            $seam | Should Match 'MaximumRedirection\s*=\s*0'
        }

        It 'keeps Tanium code free of module-level state and plain-text SecureString conversion' {
            foreach ($file in $files) {
                $text = [IO.File]::ReadAllText($file.FullName)
                $text.Contains('$script:') | Should Be $false
                $text.Contains('$global:') | Should Be $false
                $text | Should Not Match '(?i)-AsPlainText'
                $text | Should Not Match '(?i)Write-Host'
            }
        }

        It 'reads the token in plain text only inside the seam' {
            $plainTextReaders = @(
                foreach ($file in $files) {
                    $text = [IO.File]::ReadAllText($file.FullName)
                    if ($text.Contains('PtrToStringBSTR') -or $text.Contains('PtrToStringUni') -or $text.Contains('GetNetworkCredential')) {
                        $file.Name
                    }
                }
            )
            ($plainTextReaders -join ',') | Should BeExactly 'Invoke-KNATTaniumHttpRequest.ps1'
        }
    }
}
