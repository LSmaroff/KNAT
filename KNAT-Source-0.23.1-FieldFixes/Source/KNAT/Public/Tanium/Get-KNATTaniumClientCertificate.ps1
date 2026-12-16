function Get-KNATTaniumClientCertificate {
    <#
    .SYNOPSIS
        Lists the certificates KNAT can present to the Tanium Server as a CAC/PIV client
        certificate.

    .DESCRIPTION
        Reads Cert:\CurrentUser\My. A certificate is eligible when it has a private key, is within
        its validity period and has the Client Authentication Enhanced Key Usage
        (1.3.6.1.5.5.7.3.2). The private key is never read, so no smart-card PIN prompt appears.
        Works whatever the Tanium gates say and performs no network activity.

        Each result has the Certificate itself, for -ClientCertificate of the Tanium commands.
        Results are sorted with the certificate pinned in Tanium.api.clientCertificateThumbprint
        first, then by expiry, latest first.
    .PARAMETER Configuration
        A KNAT.Configuration object or an effective configuration dictionary, used for the pinned
        thumbprint. Defaults to Get-KNATConfiguration.
    .PARAMETER IncludeIneligible
        Also list certificates that fail a check, with the reasons.
    .EXAMPLE
        Get-KNATTaniumClientCertificate | Where-Object Eligible
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [object]$Configuration,

        [switch]$IncludeIneligible
    )

    if ($null -eq $Configuration) {
        $Configuration = Get-KNATConfiguration
    }
    $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
    $pin = [string]$settings.ClientCertificateThumbprint
    $now = [datetime]::Now

    $rows = @(
        foreach ($certificate in @(Get-KNATTaniumClientCertificateCandidate)) {
            if ($null -eq $certificate) {
                continue
            }
            $check = Test-KNATTaniumClientCertificate -Certificate $certificate -Now $now
            if (-not $check.Eligible -and -not $IncludeIneligible) {
                continue
            }
            $row = [pscustomobject]@{
                SchemaVersion           = '1.0'
                Subject                 = $certificate.Subject
                Issuer                  = $certificate.Issuer
                Thumbprint              = $certificate.Thumbprint
                FriendlyName            = $certificate.FriendlyName
                NotBefore               = $certificate.NotBefore
                NotAfter                = $certificate.NotAfter
                HasPrivateKey           = $check.HasPrivateKey
                HasClientAuthentication = $check.HasClientAuthentication
                Eligible                = $check.Eligible
                IneligibleReasons       = $check.IneligibleReasons
                Pinned                  = (-not [string]::IsNullOrEmpty($pin) -and
                    [string]::Equals($certificate.Thumbprint, $pin, [StringComparison]::OrdinalIgnoreCase))
                Certificate             = $certificate
            }
            $row.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ClientCertificate')
            $row
        }
    )

    $rows | Sort-Object -Property @{ Expression = { $_.Pinned }; Descending = $true }, @{ Expression = { $_.NotAfter }; Descending = $true }
}
