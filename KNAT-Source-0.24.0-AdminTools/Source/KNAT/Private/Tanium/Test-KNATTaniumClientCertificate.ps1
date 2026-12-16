function Test-KNATTaniumClientCertificate {
    <#
    .SYNOPSIS
        Checks whether KNAT can present one certificate as the Tanium client certificate.

    .DESCRIPTION
        Eligible means: HasPrivateKey is true; NotBefore <= now <= NotAfter; and an Enhanced Key
        Usage extension contains Client Authentication (1.3.6.1.5.5.7.3.2). A certificate without
        an Enhanced Key Usage extension is not eligible (KNAT choice). Only HasPrivateKey is read,
        never the private key itself, so no smart-card PIN prompt can appear here.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate,

        [datetime]$Now = [datetime]::Now
    )

    $reasons = New-Object System.Collections.Generic.List[string]
    $hasPrivateKey = [bool]$Certificate.HasPrivateKey
    if (-not $hasPrivateKey) {
        $reasons.Add('The certificate has no private key on this computer.')
    }
    if ($Now -lt $Certificate.NotBefore) {
        $reasons.Add('The certificate is not valid yet.')
    }
    if ($Now -gt $Certificate.NotAfter) {
        $reasons.Add('The certificate has expired.')
    }

    $hasEnhancedKeyUsage = $false
    $hasClientAuthentication = $false
    foreach ($extension in $Certificate.Extensions) {
        if ($extension -is [System.Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]) {
            $hasEnhancedKeyUsage = $true
            foreach ($usage in $extension.EnhancedKeyUsages) {
                if ($usage.Value -eq '1.3.6.1.5.5.7.3.2') {
                    $hasClientAuthentication = $true
                }
            }
        }
    }
    if (-not $hasEnhancedKeyUsage) {
        $reasons.Add('The certificate has no Enhanced Key Usage extension, so Client Authentication is not stated.')
    }
    elseif (-not $hasClientAuthentication) {
        $reasons.Add('The certificate is not valid for Client Authentication (1.3.6.1.5.5.7.3.2).')
    }

    $result = [pscustomobject]@{
        Eligible                = ($reasons.Count -eq 0)
        HasPrivateKey           = $hasPrivateKey
        HasClientAuthentication = $hasClientAuthentication
        IneligibleReasons       = $reasons.ToArray()
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ClientCertificateCheck')
    return $result
}
