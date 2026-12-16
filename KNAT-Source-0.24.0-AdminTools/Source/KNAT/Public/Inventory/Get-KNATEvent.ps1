function Get-KNATEvent {
    <#
    .SYNOPSIS
        Returns bounded Windows event-log records.

    .DESCRIPTION
        Queries local or remote Windows event logs with source-side filters and a
        required maximum event count. The current Windows identity is used and no
        credentials are requested. Empty matching result sets are successful.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [ValidateNotNullOrEmpty()][string[]]$LogName = @('System'),
        [AllowEmptyCollection()][string[]]$ProviderName = @(),
        [AllowEmptyCollection()][int[]]$Id = @(),
        [AllowEmptyCollection()][int[]]$Level = @(),
        [datetime]$StartTime = ([datetime]::Now.AddHours(-24)),
        [datetime]$EndTime = [datetime]::Now,
        [ValidateRange(1, 5000)][int]$MaxEvents = 200,
        [switch]$ExcludeMessage,
        [switch]$ExcludeEventData,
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
            LogName = @($LogName); ProviderName = @($ProviderName); Id = @($Id); Level = @($Level)
            StartTime = $StartTime; EndTime = $EndTime; MaxEvents = $MaxEvents
            IncludeMessage = (-not [bool]$ExcludeMessage)
            IncludeEventData = (-not [bool]$ExcludeEventData)
        }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATEvent' -CollectorName 'Get-KNATEventInventoryTarget' -InputObjects $items.ToArray() -CollectorParameters $collectorParameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
