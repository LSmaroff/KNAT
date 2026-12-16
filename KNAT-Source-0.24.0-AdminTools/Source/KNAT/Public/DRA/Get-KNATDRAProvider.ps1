function Get-KNATDRAProvider {
    <#
    .SYNOPSIS
        Reports local availability of the vendor DRA PowerShell Extensions.
    .DESCRIPTION
        Discovers modules that export supported read-only Get-DRA commands. With
        -Import, attempts a normal import and then Windows PowerShell compatibility
        import when available. This command does not contact a DRA server.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [switch]$Import
    )

    return Get-KNATDRAModuleState -Import:$Import
}
