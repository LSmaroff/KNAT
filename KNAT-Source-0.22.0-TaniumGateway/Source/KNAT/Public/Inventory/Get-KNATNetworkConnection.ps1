function Get-KNATNetworkConnection {
    <#
    .SYNOPSIS
        Returns bounded TCP and UDP endpoint inventory.

    .DESCRIPTION
        Retrieves current TCP connections and UDP endpoints without changing
        connection or process state. Process names are included by default;
        process owners require explicit selection. Reverse DNS is not performed.
        A filter value that matches nothing returns no rows instead of failing.

    .PARAMETER State
        TCP connection states to return. TCP only: when State, RemoteAddress, or
        RemotePort is used, UDP endpoints are not returned.

    .PARAMETER RemoteAddress
        Remote addresses to match. TCP only; see State.

    .PARAMETER RemotePort
        Remote ports to match. TCP only; see State.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [ValidateSet('Any', 'Tcp', 'Udp')][string]$Protocol = 'Any',
        [AllowEmptyCollection()][string[]]$State = @(),
        [AllowEmptyCollection()][string[]]$LocalAddress = @(),
        [AllowEmptyCollection()][uint16[]]$LocalPort = @(),
        [AllowEmptyCollection()][string[]]$RemoteAddress = @(),
        [AllowEmptyCollection()][uint16[]]$RemotePort = @(),
        [AllowEmptyCollection()][uint32[]]$OwningProcess = @(),
        [switch]$ExcludeProcessName,
        [switch]$IncludeOwner,
        [ValidateRange(1, 20000)][int]$MaxRecords = 5000,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        $collectorParameters = [ordered]@{
            Protocol = $Protocol; State = @($State); LocalAddress = @($LocalAddress)
            LocalPort = @($LocalPort); RemoteAddress = @($RemoteAddress)
            RemotePort = @($RemotePort); OwningProcess = @($OwningProcess)
            IncludeProcessName = (-not [bool]$ExcludeProcessName)
            IncludeOwner = [bool]$IncludeOwner; MaxRecords = $MaxRecords
        }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATNetworkConnection' -CollectorName 'Get-KNATNetworkConnectionInventoryTarget' -InputObjects $items.ToArray() -CollectorParameters $collectorParameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
