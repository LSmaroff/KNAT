function Get-KNATLocalIPv4Address {
    <#
    .SYNOPSIS
        Lists the IPv4 addresses of this computer's connected network adapters.

    .DESCRIPTION
        Reads the adapters through .NET (nothing is sent on the network). Loopback, tunnel,
        and automatic private (169.254) addresses are left out, and so are adapters that are
        not up. Adapters with a default gateway come first, because that address is the one
        other systems usually see. Returns an empty list when nothing can be read.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param ()

    $withGateway = New-Object 'System.Collections.Generic.List[string]'
    $others = New-Object 'System.Collections.Generic.List[string]'
    try {
        foreach ($adapter in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ($adapter.OperationalStatus -ne [System.Net.NetworkInformation.OperationalStatus]::Up) { continue }
            if ($adapter.NetworkInterfaceType -in @([System.Net.NetworkInformation.NetworkInterfaceType]::Loopback, [System.Net.NetworkInformation.NetworkInterfaceType]::Tunnel)) { continue }
            $properties = $adapter.GetIPProperties()
            $hasGateway = $false
            foreach ($gateway in $properties.GatewayAddresses) {
                if ($null -ne $gateway.Address -and [string]$gateway.Address -ne '0.0.0.0') { $hasGateway = $true }
            }
            foreach ($unicast in $properties.UnicastAddresses) {
                if ($unicast.Address.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { continue }
                $text = $unicast.Address.ToString()
                if ($text.StartsWith('169.254.') -or $text.StartsWith('127.')) { continue }
                if ($withGateway.Contains($text) -or $others.Contains($text)) { continue }
                if ($hasGateway) { $withGateway.Add($text) } else { $others.Add($text) }
            }
        }
    }
    catch {
        return @()
    }
    return @($withGateway.ToArray()) + @($others.ToArray())
}
