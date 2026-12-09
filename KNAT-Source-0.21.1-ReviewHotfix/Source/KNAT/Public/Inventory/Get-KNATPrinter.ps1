function Get-KNATPrinter {
    <#
    .SYNOPSIS
        Returns structured installed-printer inventory.

    .DESCRIPTION
        Uses PrintManagement when available and falls back to Win32_Printer.
        The command returns configuration and queue-count information but makes no changes.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [AllowEmptyCollection()][string[]]$Name = @(),
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATPrinter' -CollectorName 'Get-KNATPrinterInventoryTarget' -InputObjects $items.ToArray() -CollectorParameters ([ordered]@{ Name = @($Name) }) -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
