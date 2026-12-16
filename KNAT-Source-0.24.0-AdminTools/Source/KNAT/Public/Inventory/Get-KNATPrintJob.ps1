function Get-KNATPrintJob {
    <#
    .SYNOPSIS
        Returns structured print-job inventory.

    .DESCRIPTION
        Retrieves current print jobs by using PrintManagement when available and
        falls back to Win32_PrintJob. This command does not cancel or modify jobs.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [AllowEmptyCollection()][string[]]$PrinterName = @(),
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATPrintJob' -CollectorName 'Get-KNATPrintJobInventoryTarget' -InputObjects $items.ToArray() -CollectorParameters ([ordered]@{ PrinterName = @($PrinterName) }) -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
