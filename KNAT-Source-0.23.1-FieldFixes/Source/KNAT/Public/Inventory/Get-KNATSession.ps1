function Get-KNATSession {
    <#
    .SYNOPSIS
        Returns interactive Windows session inventory.

    .DESCRIPTION
        Enumerates local or remote Terminal Services sessions using the current
        Windows identity. This command does not disconnect or log off sessions.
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
            -FunctionName 'Get-KNATSession' `
            -CollectorName 'Get-KNATSessionInventoryTarget' `
            -InputObjects $items.ToArray() `
            -ThrottleLimit $ThrottleLimit `
            -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets `
            -OperationRoot $OperationRoot
    }
}
