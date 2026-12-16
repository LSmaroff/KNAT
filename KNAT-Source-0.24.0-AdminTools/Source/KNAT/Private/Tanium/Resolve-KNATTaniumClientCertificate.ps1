function Resolve-KNATTaniumClientCertificate {
    <#
    .SYNOPSIS
        Chooses the client certificate (CAC/PIV) to present to the Tanium Server, or none.

    .DESCRIPTION
        Mode None: no certificate; -ClientCertificate is refused (KNAT_TANIUM_CLIENT_CERT_MODE).
        Mode SmartCard:
        1. -ClientCertificate given: it must be eligible and, when a thumbprint is pinned, have
           that thumbprint (KNAT_TANIUM_CLIENT_CERT_INVALID).
        2. A pinned thumbprint: that certificate from Cert:\CurrentUser\My, which must be eligible
           (KNAT_TANIUM_CLIENT_CERT_NOT_FOUND / KNAT_TANIUM_CLIENT_CERT_INVALID).
        3. Otherwise the eligible certificates: exactly one is used; none gives
           KNAT_TANIUM_CLIENT_CERT_NOT_FOUND; several give KNAT_TANIUM_CLIENT_CERT_AMBIGUOUS with a
           list, because KNAT never guesses which identity to present.
        The private key is never touched here; Windows asks for the PIN during the TLS handshake.
    #>
    [CmdletBinding()]
    [OutputType([System.Security.Cryptography.X509Certificates.X509Certificate2])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate
    )

    if ($Settings.ClientCertificateMode -ne 'SmartCard') {
        if ($null -ne $ClientCertificate) {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_CLIENT_CERT_MODE' -Category 'Configuration' `
                    -Message 'Tanium.api.clientCertificateMode is None. Set it to SmartCard to present a client certificate.')
        }
        return $null
    }

    $pin = [string]$Settings.ClientCertificateThumbprint
    if ($null -ne $ClientCertificate) {
        $check = Test-KNATTaniumClientCertificate -Certificate $ClientCertificate
        if (-not $check.Eligible) {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_CLIENT_CERT_INVALID' -Category 'Validation' `
                    -Message ("The selected client certificate cannot be used. {0}" -f ($check.IneligibleReasons -join ' ')))
        }
        if (-not [string]::IsNullOrEmpty($pin) -and
            -not [string]::Equals($ClientCertificate.Thumbprint, $pin, [StringComparison]::OrdinalIgnoreCase)) {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_CLIENT_CERT_INVALID' -Category 'Validation' `
                    -Message ("The selected client certificate does not have the thumbprint pinned in Tanium.api.clientCertificateThumbprint ({0})." -f $pin))
        }
        return $ClientCertificate
    }

    $candidates = @(Get-KNATTaniumClientCertificateCandidate)
    if (-not [string]::IsNullOrEmpty($pin)) {
        $pinned = @($candidates | Where-Object { [string]::Equals($_.Thumbprint, $pin, [StringComparison]::OrdinalIgnoreCase) })
        if ($pinned.Count -eq 0) {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_CLIENT_CERT_NOT_FOUND' -Category 'Authentication' `
                    -Message ("The client certificate pinned in Tanium.api.clientCertificateThumbprint ({0}) is not in Cert:\CurrentUser\My. Insert the smart card and try again." -f $pin))
        }
        $check = Test-KNATTaniumClientCertificate -Certificate $pinned[0]
        if (-not $check.Eligible) {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_CLIENT_CERT_INVALID' -Category 'Validation' `
                    -Message ("The pinned client certificate cannot be used. {0}" -f ($check.IneligibleReasons -join ' ')))
        }
        return $pinned[0]
    }

    $eligible = @(
        foreach ($candidate in $candidates) {
            if ((Test-KNATTaniumClientCertificate -Certificate $candidate).Eligible) {
                $candidate
            }
        }
    )
    if ($eligible.Count -eq 0) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_CLIENT_CERT_NOT_FOUND' -Category 'Authentication' `
                -Message 'No client certificate for Client Authentication with a private key was found in Cert:\CurrentUser\My. Insert the smart card and try again.')
    }
    if ($eligible.Count -gt 1) {
        $list = @(
            foreach ($certificate in $eligible) {
                'Subject: {0}; Issuer: {1}; Expires: {2}; Thumbprint: {3}' -f $certificate.Subject, $certificate.Issuer,
                    $certificate.NotAfter.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture), $certificate.Thumbprint
            }
        ) -join ' | '
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_CLIENT_CERT_AMBIGUOUS' -Category 'Authentication' `
                -Message ("Several client certificates can be used: {0}. Pass -ClientCertificate (see Get-KNATTaniumClientCertificate) or set Tanium.api.clientCertificateThumbprint. In the GUI, choose the certificate on the Tanium tab." -f $list))
    }
    return $eligible[0]
}
