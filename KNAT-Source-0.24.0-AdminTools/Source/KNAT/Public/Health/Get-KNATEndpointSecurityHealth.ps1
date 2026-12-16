function Get-KNATEndpointSecurityHealth {
    <#
    .SYNOPSIS
        Returns read-only Trellix or McAfee endpoint-security client evidence.
    .DESCRIPTION
        Reads the masvc service and selected product registry values. Management
        server names are omitted unless IncludeManagementServerNames is selected.
        The command does not invoke update, policy, scan, repair, or remediation actions.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [switch]$IncludeManagementServerNames,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 15,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        $parameters = [ordered]@{ IncludeManagementServerNames = [bool]$IncludeManagementServerNames }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATEndpointSecurityHealth' `
            -CollectorName 'Get-KNATEndpointSecurityHealthTarget' -InputObjects $items.ToArray() `
            -CollectorParameters $parameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
