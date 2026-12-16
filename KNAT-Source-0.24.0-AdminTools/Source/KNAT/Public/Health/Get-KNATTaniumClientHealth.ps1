function Get-KNATTaniumClientHealth {
    <#
    .SYNOPSIS
        Returns read-only Tanium client health evidence.
    .DESCRIPTION
        Reads the Tanium Client service and selected local client metadata. Server
        names are omitted by default and are collected only with IncludeServerNames.
        The command does not restart, repair, reconfigure, or contact the client.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [switch]$IncludeServerNames,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 15,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        $parameters = [ordered]@{ IncludeServerNames = [bool]$IncludeServerNames }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATTaniumClientHealth' `
            -CollectorName 'Get-KNATTaniumClientHealthTarget' -InputObjects $items.ToArray() `
            -CollectorParameters $parameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
