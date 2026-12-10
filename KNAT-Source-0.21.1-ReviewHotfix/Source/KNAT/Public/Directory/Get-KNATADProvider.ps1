function Get-KNATADProvider {
    <#
    .SYNOPSIS
        Returns local availability of KNAT read-only Active Directory providers.
    .DESCRIPTION
        Reports whether the ActiveDirectory module and native DirectoryServices
        LDAP provider are available. This command does not contact a domain controller.
    #>
    [CmdletBinding()][OutputType([pscustomobject])]
    param ()
    return Get-KNATADProviderState
}
