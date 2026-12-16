function Get-KNATWindowsUpdateEvent {
    <#
    .SYNOPSIS
        Returns bounded Windows Update Client events.

    .DESCRIPTION
        Queries the System log for events written by the Microsoft Windows Update
        Client provider. This command does not scan for or install updates.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [AllowEmptyCollection()][int[]]$Id = @(),
        [datetime]$StartTime = ([datetime]::Now.AddDays(-30)),
        [datetime]$EndTime = [datetime]::Now,
        [ValidateRange(1, 5000)][int]$MaxEvents = 200,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        if ($EndTime -lt $StartTime) { throw 'EndTime cannot be earlier than StartTime.' }
        $collectorParameters = [ordered]@{
            Id = @($Id); StartTime = $StartTime; EndTime = $EndTime; MaxEvents = $MaxEvents
        }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATWindowsUpdateEvent' -CollectorName 'Get-KNATWindowsUpdateEventTarget' -InputObjects $items.ToArray() -CollectorParameters $collectorParameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
