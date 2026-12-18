function Invoke-KNATTaniumHttpRequest {
    <#
    .SYNOPSIS
        Sends one HTTPS POST to Tanium Gateway. The only request that carries the API token.

    .DESCRIPTION
        This is the only KNAT function that calls Invoke-WebRequest, changes the process TLS
        settings, or turns the API token into plain text. Unit tests replace it with a mock.
        (Test-KNATTaniumNetworkPath opens a connection to say where a failure stops and sends
        one test request without a key; it never sees the token.)

        - Windows PowerShell 5.1 only: TLS 1.2 is added when Get-KNATTaniumSecurityProtocolUpdate
          says so (never when the value is SystemDefault). PowerShell 7 is not changed.
        - Server certificates are validated by Windows; there is no bypass of any kind.
        - The plain-text token exists only as the 'session' value of the local headers dictionary,
          built from a BSTR that is zeroed in finally. The dictionary is never returned, logged,
          stored or put into an error. A managed string cannot be wiped (a .NET limit).
        - -MaximumRedirection 0: a redirect is never followed, so the token never goes to another
          host. Windows PowerShell 5.1 returns the 3xx response together with a non-terminating
          MaximumRedirectExceeded error, so that error is collected with -ErrorVariable instead
          of being made terminating; HTTP and transport errors are terminating on both hosts.
          PowerShell 7 throws HttpResponseException for a 3xx.
        - -TimeoutSec is always given (the 5.1 default is no timeout).
        - The body is sent as UTF-8 bytes; the response is read from RawContentStream and decoded
          as UTF-8. A body over 10 MB (the documented Gateway maximum) is not decoded.

        Never throws for HTTP or transport failures: it returns one KNAT.Tanium.HttpResponse with
        StatusCode (0 without an HTTP response), Body (scrubbed), BodyTooLarge, RedirectHost,
        TransportError, TransportMessage (scrubbed), ExceptionType and DurationMs.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [uri]$Uri,

        [Parameter(Mandatory)]
        [System.Security.SecureString]$ApiToken,

        [Parameter(Mandatory)]
        [byte[]]$Body,

        [Parameter(Mandatory)]
        [ValidateRange(1, 3600)]
        [int]$TimeoutSeconds,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate
    )

    $maximumBodyBytes = 10485760
    if ($PSVersionTable.PSEdition -ne 'Core') {
        $protocolUpdate = Get-KNATTaniumSecurityProtocolUpdate -Current ([System.Net.ServicePointManager]::SecurityProtocol)
        if ($null -ne $protocolUpdate) {
            [System.Net.ServicePointManager]::SecurityProtocol = $protocolUpdate
        }
    }

    $statusCode = 0
    $responseBody = $null
    $bodyTooLarge = $false
    $redirectHost = $null
    $transportError = 'None'
    $transportMessage = $null
    $exceptionType = $null
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $bstr = [IntPtr]::Zero
    try {
        $requestErrors = $null
        $response = $null
        $headers = $null
        $requestParameters = $null
        try {
            $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($ApiToken)
            $headers = @{
                session = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
                Accept  = 'application/json'
            }
            $requestParameters = @{
                Uri                = $Uri
                Method             = 'Post'
                UseBasicParsing    = $true
                Headers            = $headers
                ContentType        = 'application/json'
                Body               = $Body
                TimeoutSec         = $TimeoutSeconds
                MaximumRedirection = 0
                ErrorAction        = 'SilentlyContinue'
                ErrorVariable      = 'requestErrors'
            }
            if ($null -ne $ClientCertificate) {
                $requestParameters['Certificate'] = $ClientCertificate
            }
            $response = Invoke-WebRequest @requestParameters
        }
        finally {
            if ($bstr -ne [IntPtr]::Zero) {
                [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
                $bstr = [IntPtr]::Zero
            }
            # An error record keeps the cmdlet's bound parameters, and with them this same
            # dictionary (for example in $Error). Emptying it drops the last reference to the token.
            if ($null -ne $headers) {
                $headers.Clear()
            }
            $headers = $null
            $requestParameters = $null
        }

        if ($null -ne $response) {
            $statusCode = [int]$response.StatusCode
            if ($statusCode -ge 300 -and $statusCode -lt 400) {
                $location = $null
                $responseHeaders = $response.PSObject.Properties['Headers']
                if ($null -ne $responseHeaders -and $null -ne $responseHeaders.Value) {
                    $location = $responseHeaders.Value['Location']
                }
                if ($location -is [System.Array]) {
                    $location = @($location)[0]
                }
                $parsedLocation = $null
                $redirectHost = ''
                if ($null -ne $location -and [uri]::TryCreate([string]$location, [System.UriKind]::RelativeOrAbsolute, [ref]$parsedLocation)) {
                    $redirectHost = if ($parsedLocation.IsAbsoluteUri) { $parsedLocation.Host } else { $Uri.Host }
                }
            }
            else {
                $rawStream = $response.PSObject.Properties['RawContentStream']
                if ($null -ne $rawStream -and $null -ne $rawStream.Value) {
                    if ($rawStream.Value.Length -gt $maximumBodyBytes) {
                        $bodyTooLarge = $true
                    }
                    else {
                        $responseBody = (New-Object System.Text.UTF8Encoding($false)).GetString($rawStream.Value.ToArray())
                    }
                }
                else {
                    $responseBody = [string]$response.Content
                }
            }
        }
        elseif (@($requestErrors).Count -gt 0) {
            $normalized = ConvertFrom-KNATTaniumWebError -ErrorRecord @($requestErrors)[0] -RequestUri $Uri -MaximumBodyBytes $maximumBodyBytes
            $statusCode = $normalized.StatusCode
            $responseBody = $normalized.Body
            $bodyTooLarge = $normalized.BodyTooLarge
            $redirectHost = $normalized.RedirectHost
            $transportError = $normalized.TransportError
            $transportMessage = $normalized.TransportMessage
            $exceptionType = $normalized.ExceptionType
        }
        else {
            $transportError = 'Other'
            $transportMessage = 'Invoke-WebRequest returned no response.'
        }
    }
    catch {
        $normalized = ConvertFrom-KNATTaniumWebError -ErrorRecord $_ -RequestUri $Uri -MaximumBodyBytes $maximumBodyBytes
        $statusCode = $normalized.StatusCode
        $responseBody = $normalized.Body
        $bodyTooLarge = $normalized.BodyTooLarge
        $redirectHost = $normalized.RedirectHost
        $transportError = $normalized.TransportError
        $transportMessage = $normalized.TransportMessage
        $exceptionType = $normalized.ExceptionType
    }
    finally {
        $stopwatch.Stop()
    }

    $result = [pscustomobject]@{
        SchemaVersion    = '1.0'
        StatusCode       = [int]$statusCode
        Body             = if ($null -ne $responseBody) { Protect-KNATTaniumText -Text $responseBody } else { $null }
        BodyTooLarge     = [bool]$bodyTooLarge
        RedirectHost     = $redirectHost
        TransportError   = $transportError
        TransportMessage = $transportMessage
        ExceptionType    = $exceptionType
        DurationMs       = [long]$stopwatch.ElapsedMilliseconds
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.HttpResponse')
    return $result
}
