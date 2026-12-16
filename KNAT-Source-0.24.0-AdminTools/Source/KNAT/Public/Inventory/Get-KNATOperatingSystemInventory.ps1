function Get-KNATOperatingSystemInventory {
    <#
    .SYNOPSIS
        Returns structured Windows operating-system inventory.

    .DESCRIPTION
        Collects read-only operating-system, build, boot, and time-zone data by
        using local CIM or CIM over WSMan with the current Windows identity.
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
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATOperatingSystemInventory' -CollectorName 'Get-KNATOperatingSystemInventoryTarget' -InputObjects $items.ToArray() -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
