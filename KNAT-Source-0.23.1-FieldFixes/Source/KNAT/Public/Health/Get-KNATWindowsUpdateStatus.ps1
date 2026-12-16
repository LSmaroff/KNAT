function Get-KNATWindowsUpdateStatus {
    <#
    .SYNOPSIS
        Returns bounded read-only Windows Update operational status.
    .DESCRIPTION
        Reads Windows Update service state, policy, recent installed hot fixes, and
        pending-restart evidence. It does not initiate a scan and does not claim to
        evaluate update applicability or compliance.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [ValidateRange(1, 100)][int]$MaximumHotFixes = 10,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 5,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        $parameters = [ordered]@{ MaximumHotFixes = $MaximumHotFixes }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATWindowsUpdateStatus' `
            -CollectorName 'Get-KNATWindowsUpdateStatusTarget' -InputObjects $items.ToArray() `
            -CollectorParameters $parameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
