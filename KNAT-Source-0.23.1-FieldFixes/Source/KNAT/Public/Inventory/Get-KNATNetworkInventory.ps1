function Get-KNATNetworkInventory {
    <#
    .SYNOPSIS
        Returns structured network-adapter and IP configuration inventory.

    .DESCRIPTION
        Collects read-only network configuration through local CIM or CIM over
        WSMan using the current Windows identity. It does not modify adapters,
        routes, DNS, or firewall settings.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        return Invoke-KNATInventoryOperation `
            -FunctionName 'Get-KNATNetworkInventory' `
            -CollectorName 'Get-KNATNetworkInventoryTarget' `
            -InputObjects $items.ToArray() `
            -ThrottleLimit $ThrottleLimit `
            -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets `
            -OperationRoot $OperationRoot
    }
}
