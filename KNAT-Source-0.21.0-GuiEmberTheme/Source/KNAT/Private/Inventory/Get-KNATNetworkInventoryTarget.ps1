function Get-KNATNetworkInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowNull()][object]$Context
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ownsContext = ($null -eq $Context)
    $warnings = New-Object System.Collections.Generic.List[string]
    $queryCount = 0
    try {
        if ($ownsContext) {
            $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        }

        $configurations = @(Invoke-KNATCimQuery -Context $Context `
            -ClassName 'Win32_NetworkAdapterConfiguration' `
            -Filter 'IPEnabled = TRUE' `
            -Property @(
                'Index', 'Description', 'DHCPEnabled', 'DHCPServer', 'DNSDomain',
                'DNSHostName', 'DNSServerSearchOrder', 'DefaultIPGateway',
                'IPAddress', 'IPSubnet', 'MACAddress', 'ServiceName', 'SettingID'
            ))
        $queryCount++

        $adapterMap = @{}
        try {
            foreach ($adapter in @(Invoke-KNATCimQuery -Context $Context `
                -ClassName 'Win32_NetworkAdapter' `
                -Property @(
                    'Index', 'InterfaceIndex', 'Name', 'NetConnectionID',
                    'NetConnectionStatus', 'Speed', 'PhysicalAdapter', 'GUID'
                ))) {
                $adapterMap[[string]$adapter.Index] = $adapter
            }
            $queryCount++
        }
        catch {
            $warnings.Add("Network-adapter details were partially unavailable. $($_.Exception.Message)")
        }

        $records = New-Object System.Collections.Generic.List[object]
        foreach ($configuration in $configurations) {
            $adapter = $null
            if ($adapterMap.ContainsKey([string]$configuration.Index)) {
                $adapter = $adapterMap[[string]$configuration.Index]
            }

            $allAddresses = @($configuration.IPAddress)
            $ipv4 = @($allAddresses | Where-Object { $_ -match '^\d{1,3}(?:\.\d{1,3}){3}$' })
            $ipv6 = @($allAddresses | Where-Object { $_ -match ':' })
            $record = [pscustomobject]@{
                Index              = [int]$configuration.Index
                InterfaceIndex     = if ($null -eq $adapter -or $null -eq $adapter.InterfaceIndex) { $null } else { [uint32]$adapter.InterfaceIndex }
                Name               = if ($null -eq $adapter) { [string]$configuration.Description } else { [string]$adapter.Name }
                InterfaceAlias     = if ($null -eq $adapter) { $null } else { [string]$adapter.NetConnectionID }
                Description        = [string]$configuration.Description
                StatusCode         = if ($null -eq $adapter -or $null -eq $adapter.NetConnectionStatus) { $null } else { [uint16]$adapter.NetConnectionStatus }
                PhysicalAdapter    = if ($null -eq $adapter -or $null -eq $adapter.PhysicalAdapter) { $null } else { [bool]$adapter.PhysicalAdapter }
                LinkSpeedBitsPerSec = if ($null -eq $adapter -or $null -eq $adapter.Speed) { $null } else { [uint64]$adapter.Speed }
                MacAddress         = [string]$configuration.MACAddress
                DhcpEnabled        = [bool]$configuration.DHCPEnabled
                DhcpServer         = [string]$configuration.DHCPServer
                IPv4Addresses      = $ipv4
                IPv6Addresses      = $ipv6
                Subnets            = @($configuration.IPSubnet)
                DefaultGateways    = @($configuration.DefaultIPGateway)
                DnsServers         = @($configuration.DNSServerSearchOrder)
                DnsDomain          = [string]$configuration.DNSDomain
                DnsHostName        = [string]$configuration.DNSHostName
                ServiceName        = [string]$configuration.ServiceName
                SettingId          = [string]$configuration.SettingID
                AdapterGuid        = if ($null -eq $adapter) { $null } else { [string]$adapter.GUID }
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.NetworkAdapterInventory')
            $records.Add($record)
        }

        $primary = $null
        foreach ($record in $records) {
            if ($record.DefaultGateways.Count -gt 0 -and $record.IPv4Addresses.Count -gt 0) {
                $primary = $record.IPv4Addresses[0]
                break
            }
        }
        if ($null -eq $primary) {
            $primary = @($records | ForEach-Object { $_.IPv4Addresses } | Where-Object {
                $_ -notmatch '^127\.' -and $_ -notmatch '^169\.254\.'
            } | Select-Object -First 1)[0]
        }

        $data = [pscustomobject]@{
            SchemaVersion    = '1.0'
            ComputerName     = [string]$Target.ComputerName
            PrimaryIPAddress = $primary
            AdapterCount     = $records.Count
            Adapters         = $records.ToArray()
            CollectedAt      = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.NetworkInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'CIM' `
            -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) {
            Remove-KNATCimQueryContext -Context $Context
        }
    }
}
