function Resolve-KNATComputerIPAddress {
    <#
    .SYNOPSIS
        Looks up a computer's IPv4 addresses in DNS for the AD computer search.
    .DESCRIPTION
        Uses DNS only (no ping), so the lookup still answers when a host firewall blocks
        ICMP. Returns the addresses joined with ', ', or an empty string when DNS has none.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param ([Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$HostName)

    try {
        $addresses = @([System.Net.Dns]::GetHostAddresses($HostName) |
            Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } |
            ForEach-Object { $_.IPAddressToString })
        return ($addresses -join ', ')
    }
    catch {
        return ''
    }
}
