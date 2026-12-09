function Get-KNATWindowsBaseline {
    <#
    .SYNOPSIS
        Returns read-only Windows and OEM baseline evidence.
    .DESCRIPTION
        Combines operating-system, hardware, and OEMInformation evidence, including
        the legacy SDC label stored in OEMInformation Model. It reports evidence only
        and does not evaluate compliance or change the endpoint.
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
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATWindowsBaseline' `
            -CollectorName 'Get-KNATWindowsBaselineTarget' -InputObjects $items.ToArray() `
            -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
