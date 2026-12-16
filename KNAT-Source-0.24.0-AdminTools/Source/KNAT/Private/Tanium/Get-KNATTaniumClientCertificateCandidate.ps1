function Get-KNATTaniumClientCertificateCandidate {
    <#
    .SYNOPSIS
        Returns the certificates in Cert:\CurrentUser\My.

    .DESCRIPTION
        Opens the current user's personal store read-only and returns copies of its
        certificates. Eligibility is decided by Test-KNATTaniumClientCertificate. Kept separate so
        tests can replace the certificate store with in-memory certificates.
    #>
    [CmdletBinding()]
    [OutputType([System.Security.Cryptography.X509Certificates.X509Certificate2])]
    param ()

    $store = New-Object System.Security.Cryptography.X509Certificates.X509Store(
        [System.Security.Cryptography.X509Certificates.StoreName]::My,
        [System.Security.Cryptography.X509Certificates.StoreLocation]::CurrentUser)
    try {
        $store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadOnly -bor
            [System.Security.Cryptography.X509Certificates.OpenFlags]::OpenExistingOnly)
        foreach ($certificate in $store.Certificates) {
            $certificate
        }
    }
    finally {
        $store.Close()
    }
}
