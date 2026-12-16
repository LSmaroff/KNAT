function Get-KNATConfigMgrClientHealth {
    <#
    .SYNOPSIS
        Returns read-only Microsoft Configuration Manager client health evidence.
    .DESCRIPTION
        Reads the CcmExec service and selected client registry values. It does not
        trigger policy, evaluation, repair, installation, or client actions.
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
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATConfigMgrClientHealth' `
            -CollectorName 'Get-KNATConfigMgrClientHealthTarget' -InputObjects $items.ToArray() `
            -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
