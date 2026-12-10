function Get-KNATNetworkConnectionInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateSet('Any', 'Tcp', 'Udp')][string]$Protocol = 'Any',
        [AllowEmptyCollection()][string[]]$State = @(),
        [AllowEmptyCollection()][string[]]$LocalAddress = @(),
        [AllowEmptyCollection()][uint16[]]$LocalPort = @(),
        [AllowEmptyCollection()][string[]]$RemoteAddress = @(),
        [AllowEmptyCollection()][uint16[]]$RemotePort = @(),
        [AllowEmptyCollection()][uint32[]]$OwningProcess = @(),
        [bool]$IncludeProcessName = $true,
        [bool]$IncludeOwner = $false,
        [ValidateRange(1, 20000)][int]$MaxRecords = 5000,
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

        # The NetTCPIP CDXML cmdlets write a CmdletizationQuery_NotFound_<Property> error for each
        # filter value that matches nothing. That means no rows for that value, not a failed query.
        # Any other error is rethrown unchanged so access-denied and timeout classification still work.
        $assertQuerySucceeded = {
            param([AllowNull()][object]$QueryErrors)
            foreach ($queryError in @($QueryErrors)) {
                if ($null -eq $queryError) { continue }
                $errorId = if ($queryError -is [System.Management.Automation.ErrorRecord]) { [string]$queryError.FullyQualifiedErrorId } else { '' }
                if ($errorId -notlike 'CmdletizationQuery_NotFound*') { throw $queryError }
            }
        }
        # UDP endpoints have no state and no remote endpoint, so they can never match the
        # TCP-only State, RemoteAddress and RemotePort filters.
        $tcpOnlyFilter = ($State.Count -gt 0 -or $RemoteAddress.Count -gt 0 -or $RemotePort.Count -gt 0)

        $tcpRows = @()
        $udpRows = @()
        if ($Protocol -in @('Any', 'Tcp')) {
            $tcpCommand = Get-Command -Name Get-NetTCPConnection -ErrorAction SilentlyContinue
            if ($null -ne $tcpCommand) {
                $tcpQueryErrors = $null
                $parameters = @{ ErrorAction = 'SilentlyContinue'; ErrorVariable = 'tcpQueryErrors' }
                if ($null -ne $Context.CimSession) { $parameters.CimSession = $Context.CimSession }
                if ($State.Count -gt 0) { $parameters.State = $State }
                if ($LocalAddress.Count -gt 0) { $parameters.LocalAddress = $LocalAddress }
                if ($LocalPort.Count -gt 0) { $parameters.LocalPort = $LocalPort }
                if ($RemoteAddress.Count -gt 0) { $parameters.RemoteAddress = $RemoteAddress }
                if ($RemotePort.Count -gt 0) { $parameters.RemotePort = $RemotePort }
                if ($OwningProcess.Count -gt 0) { $parameters.OwningProcess = $OwningProcess }
                $tcpRows = @(Get-NetTCPConnection @parameters)
                & $assertQuerySucceeded $tcpQueryErrors
            }
            else {
                $tcpRows = @(Invoke-KNATCimQuery -Context $Context -Namespace 'root/StandardCimv2' -ClassName 'MSFT_NetTCPConnection')
                if ($State.Count -gt 0) { $tcpRows = @($tcpRows | Where-Object State -in $State) }
                if ($LocalAddress.Count -gt 0) { $tcpRows = @($tcpRows | Where-Object LocalAddress -in $LocalAddress) }
                if ($LocalPort.Count -gt 0) { $tcpRows = @($tcpRows | Where-Object { [uint16]$_.LocalPort -in $LocalPort }) }
                if ($RemoteAddress.Count -gt 0) { $tcpRows = @($tcpRows | Where-Object RemoteAddress -in $RemoteAddress) }
                if ($RemotePort.Count -gt 0) { $tcpRows = @($tcpRows | Where-Object { [uint16]$_.RemotePort -in $RemotePort }) }
                if ($OwningProcess.Count -gt 0) { $tcpRows = @($tcpRows | Where-Object { [uint32]$_.OwningProcess -in $OwningProcess }) }
            }
            $queryCount++
        }

        if ($Protocol -in @('Any', 'Udp') -and -not $tcpOnlyFilter) {
            $udpCommand = Get-Command -Name Get-NetUDPEndpoint -ErrorAction SilentlyContinue
            if ($null -ne $udpCommand) {
                $udpQueryErrors = $null
                $parameters = @{ ErrorAction = 'SilentlyContinue'; ErrorVariable = 'udpQueryErrors' }
                if ($null -ne $Context.CimSession) { $parameters.CimSession = $Context.CimSession }
                if ($LocalAddress.Count -gt 0) { $parameters.LocalAddress = $LocalAddress }
                if ($LocalPort.Count -gt 0) { $parameters.LocalPort = $LocalPort }
                if ($OwningProcess.Count -gt 0) { $parameters.OwningProcess = $OwningProcess }
                $udpRows = @(Get-NetUDPEndpoint @parameters)
                & $assertQuerySucceeded $udpQueryErrors
            }
            else {
                $udpRows = @(Invoke-KNATCimQuery -Context $Context -Namespace 'root/StandardCimv2' -ClassName 'MSFT_NetUDPEndpoint')
                if ($LocalAddress.Count -gt 0) { $udpRows = @($udpRows | Where-Object LocalAddress -in $LocalAddress) }
                if ($LocalPort.Count -gt 0) { $udpRows = @($udpRows | Where-Object { [uint16]$_.LocalPort -in $LocalPort }) }
                if ($OwningProcess.Count -gt 0) { $udpRows = @($udpRows | Where-Object { [uint32]$_.OwningProcess -in $OwningProcess }) }
            }
            $queryCount++
        }

        $processMap = @{}
        if ($IncludeProcessName -or $IncludeOwner) {
            $processIds = @(
                @($tcpRows | ForEach-Object { Get-KNATObjectPropertyValue -InputObject $_ -Name 'OwningProcess' }) +
                @($udpRows | ForEach-Object { Get-KNATObjectPropertyValue -InputObject $_ -Name 'OwningProcess' }) |
                    Where-Object { $null -ne $_ } |
                    ForEach-Object { [uint32]$_ } |
                    Sort-Object -Unique
            )
            if ($processIds.Count -gt 0) {
                try {
                    $processRows = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Process' -Property @('ProcessId', 'Name'))
                    $queryCount++
                    foreach ($process in $processRows) {
                        $id = [uint32]$process.ProcessId
                        if ($id -notin $processIds) { continue }
                        $owner = $null
                        if ($IncludeOwner) {
                            try {
                                $ownerParameters = @{ InputObject = $process; MethodName = 'GetOwner'; ErrorAction = 'Stop' }
                                $ownerTimeout = Get-KNATCimOperationTimeout -Context $Context
                                if ($null -ne $ownerTimeout) { $ownerParameters.OperationTimeoutSec = $ownerTimeout }
                                $ownerResult = Invoke-CimMethod @ownerParameters
                                if ([uint32]$ownerResult.ReturnValue -eq 0 -and -not [string]::IsNullOrWhiteSpace([string]$ownerResult.User)) {
                                    $owner = if ([string]::IsNullOrWhiteSpace([string]$ownerResult.Domain)) {
                                        [string]$ownerResult.User
                                    }
                                    else { '{0}\{1}' -f $ownerResult.Domain, $ownerResult.User }
                                }
                            }
                            catch { }
                        }
                        $processMap[[string]$id] = [pscustomobject]@{ Name = [string]$process.Name; Owner = $owner }
                    }
                }
                catch {
                    $warnings.Add("Owning-process details were unavailable. $($_.Exception.Message)")
                }
            }
        }

        $records = New-Object System.Collections.Generic.List[object]
        foreach ($row in $tcpRows) {
            $processId = [uint32](Get-KNATObjectPropertyValue -InputObject $row -Name 'OwningProcess')
            $processInfo = if ($processMap.ContainsKey([string]$processId)) { $processMap[[string]$processId] } else { $null }
            $record = [pscustomobject]@{
                Protocol        = 'TCP'
                State           = [string](Get-KNATObjectPropertyValue -InputObject $row -Name 'State')
                LocalAddress    = [string](Get-KNATObjectPropertyValue -InputObject $row -Name 'LocalAddress')
                LocalPort       = [uint16](Get-KNATObjectPropertyValue -InputObject $row -Name 'LocalPort')
                RemoteAddress   = [string](Get-KNATObjectPropertyValue -InputObject $row -Name 'RemoteAddress')
                RemotePort      = [uint16](Get-KNATObjectPropertyValue -InputObject $row -Name 'RemotePort')
                OwningProcessId = $processId
                ProcessName     = if ($null -eq $processInfo) { $null } else { $processInfo.Name }
                ProcessOwner    = if ($null -eq $processInfo) { $null } else { $processInfo.Owner }
                CreationTime    = ConvertTo-KNATDateTime (Get-KNATObjectPropertyValue -InputObject $row -Name 'CreationTime')
                AppliedSetting  = Get-KNATObjectPropertyValue -InputObject $row -Name 'AppliedSetting'
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.NetworkConnectionRecord')
            $records.Add($record)
        }
        foreach ($row in $udpRows) {
            $processId = [uint32](Get-KNATObjectPropertyValue -InputObject $row -Name 'OwningProcess')
            $processInfo = if ($processMap.ContainsKey([string]$processId)) { $processMap[[string]$processId] } else { $null }
            $record = [pscustomobject]@{
                Protocol        = 'UDP'
                State           = $null
                LocalAddress    = [string](Get-KNATObjectPropertyValue -InputObject $row -Name 'LocalAddress')
                LocalPort       = [uint16](Get-KNATObjectPropertyValue -InputObject $row -Name 'LocalPort')
                RemoteAddress   = $null
                RemotePort      = $null
                OwningProcessId = $processId
                ProcessName     = if ($null -eq $processInfo) { $null } else { $processInfo.Name }
                ProcessOwner    = if ($null -eq $processInfo) { $null } else { $processInfo.Owner }
                CreationTime    = ConvertTo-KNATDateTime (Get-KNATObjectPropertyValue -InputObject $row -Name 'CreationTime')
                AppliedSetting  = $null
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.NetworkConnectionRecord')
            $records.Add($record)
        }

        $allRecords = @($records | Sort-Object Protocol, LocalPort, RemoteAddress, RemotePort)
        $truncated = ($allRecords.Count -gt $MaxRecords)
        if ($truncated) {
            $warnings.Add("Network connection results were limited to $MaxRecords of $($allRecords.Count) records.")
            $allRecords = @($allRecords | Select-Object -First $MaxRecords)
        }

        $data = [pscustomobject]@{
            SchemaVersion      = '1.0'
            ComputerName       = [string]$Target.ComputerName
            Protocol           = $Protocol
            IncludeProcessName = $IncludeProcessName
            IncludeOwner       = $IncludeOwner
            ConnectionCount    = $allRecords.Count
            Truncated          = $truncated
            MaxRecords         = $MaxRecords
            Connections        = $allRecords
            CollectedAt        = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.NetworkConnectionInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'NetTCPIP/CIM' -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
