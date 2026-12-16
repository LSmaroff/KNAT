function Get-KNATComputerSummary {
    <#
    .SYNOPSIS
        Returns a quick structured computer summary.

    .DESCRIPTION
        Collects core operating-system and hardware data in one operation-scoped
        CIM context. Detailed software, process, service, printer, event, and
        network inventories are intentionally excluded from this quick summary.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [ValidateRange(1, 64)][int]$ThrottleLimit = 15,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATComputerSummary' -CollectorName 'Get-KNATComputerSummaryTarget' -InputObjects $items.ToArray() -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
