function Get-KNATService {
    <#
    .SYNOPSIS
        Returns structured Windows service inventory.

    .DESCRIPTION
        Retrieves service state, startup, account, path, process, and exit-code
        information through CIM. This command does not start, stop, or modify a service.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [AllowEmptyCollection()][string[]]$Name = @(),
        [ValidateSet('Stopped', 'Start Pending', 'Stop Pending', 'Running', 'Continue Pending', 'Pause Pending', 'Paused', 'Unknown')][string[]]$State = @(),
        [ValidateSet('Boot', 'System', 'Auto', 'Manual', 'Disabled')][string[]]$StartMode = @(),
        [switch]$AutomaticNotRunning,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        $collectorParameters = [ordered]@{
            Name                = @($Name)
            State               = @($State)
            StartMode           = @($StartMode)
            AutomaticNotRunning = [bool]$AutomaticNotRunning
        }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATService' -CollectorName 'Get-KNATServiceInventoryTarget' -InputObjects $items.ToArray() -CollectorParameters $collectorParameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
