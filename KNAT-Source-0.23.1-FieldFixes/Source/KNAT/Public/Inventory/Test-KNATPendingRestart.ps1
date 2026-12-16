function Test-KNATPendingRestart {
    <#
    .SYNOPSIS
        Tests Windows restart evidence on local or remote computers.

    .DESCRIPTION
        Returns evidence, checked sources, unavailable sources, confidence, and a
        Pending, NotPending, Partial, or Unknown state. The check is read-only.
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
            -FunctionName 'Test-KNATPendingRestart' `
            -CollectorName 'Get-KNATPendingRestartTarget' `
            -InputObjects $items.ToArray() `
            -ThrottleLimit $ThrottleLimit `
            -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets `
            -OperationRoot $OperationRoot
    }
}
