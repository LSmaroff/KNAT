function New-KNATTaniumRequestContext {
    <#
    .SYNOPSIS
        Resolves the token and the client certificate and returns the common request parameters.

    .DESCRIPTION
        Runs the last two local checks before any network activity: token resolution and format
        (Resolve-KNATTaniumApiToken) and the client certificate (Resolve-KNATTaniumClientCertificate).
        Both throw their KNAT_TANIUM_* failures. Returns:
        - Request: a hashtable to splat into Invoke-KNATTaniumGraphQL or
          Invoke-KNATTaniumPagedQuery (Settings, ApiToken, TimeoutSeconds, SavedCredential and,
          when one is presented, ClientCertificate). The token stays a SecureString.
        - TokenSource: Parameter or Saved.
        - ClientCertificate: the certificate to present, or $null.
        The caller has already checked the gates and the server URL (Assert-KNATTaniumApiGate).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [AllowNull()]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate,

        [Parameter(Mandatory)]
        [ValidateRange(5, 300)]
        [int]$TimeoutSeconds,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    $token = Resolve-KNATTaniumApiToken -Settings $Settings -ApiToken $ApiToken -SecretRoot $SecretRoot
    $certificate = Resolve-KNATTaniumClientCertificate -Settings $Settings -ClientCertificate $ClientCertificate

    $request = @{
        Settings        = $Settings
        ApiToken        = $token.ApiToken
        TimeoutSeconds  = $TimeoutSeconds
        SavedCredential = ($token.TokenSource -eq 'Saved')
    }
    if ($null -ne $certificate) {
        $request['ClientCertificate'] = $certificate
    }

    $result = [pscustomobject]@{
        Request           = $request
        TokenSource       = $token.TokenSource
        ClientCertificate = $certificate
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.RequestContext')
    return $result
}
