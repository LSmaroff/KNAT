function Get-KNATAutomaticADDomain {
    <#
    .SYNOPSIS
        Returns the DNS name of the domain KNAT uses when no Active Directory domain profile
        is configured, or nothing.

    .DESCRIPTION
        The DNS domain of the signed-in user (USERDNSDOMAIN). Windows sets it only for a domain
        sign-in, so a local account or a computer outside a domain gets nothing, and KNAT never
        guesses a domain from a DNS suffix. Nothing is contacted. Unit tests replace this
        function.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param ()

    $domain = [string]$env:USERDNSDOMAIN
    if ([string]::IsNullOrWhiteSpace($domain)) { return $null }
    return $domain.Trim()
}
