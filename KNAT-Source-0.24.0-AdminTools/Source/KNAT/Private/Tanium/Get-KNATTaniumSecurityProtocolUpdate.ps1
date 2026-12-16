function Get-KNATTaniumSecurityProtocolUpdate {
    <#
    .SYNOPSIS
        Decides whether Windows PowerShell 5.1 must add TLS 1.2 to the process TLS settings.

    .DESCRIPTION
        Pure decision, tested with simulated values. Returns $null when nothing must change:
        SystemDefault (0) lets the operating system negotiate TLS 1.2 or 1.3 and is never narrowed,
        and a value that already contains Tls12 is left alone. Otherwise returns the current value
        with Tls12 added. No protocol is ever removed, and no older protocol and no explicit
        Tls13 is ever added.
    #>
    [CmdletBinding()]
    [OutputType([System.Net.SecurityProtocolType])]
    param (
        [Parameter(Mandatory)]
        [System.Net.SecurityProtocolType]$Current
    )

    if ([int]$Current -eq 0) {
        return $null
    }
    if (($Current -band [System.Net.SecurityProtocolType]::Tls12) -eq [System.Net.SecurityProtocolType]::Tls12) {
        return $null
    }
    return ($Current -bor [System.Net.SecurityProtocolType]::Tls12)
}
