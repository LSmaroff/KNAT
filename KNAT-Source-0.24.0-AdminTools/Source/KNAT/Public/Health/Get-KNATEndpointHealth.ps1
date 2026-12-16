function Get-KNATEndpointHealth {
    <#
    .SYNOPSIS
        Returns a read-only endpoint health assessment.
    .DESCRIPTION
        Aggregates operating-system, fixed-disk, and pending-restart evidence. The
        assessment is operational triage, not a compliance determination, and does
        not change services, storage, update settings, or restart state.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [ValidateRange(1, 100)][int]$DiskWarningFreePercent = 15,
        [ValidateRange(0, 99)][int]$DiskCriticalFreePercent = 5,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 15,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        if ($DiskCriticalFreePercent -ge $DiskWarningFreePercent) {
            throw 'DiskCriticalFreePercent must be less than DiskWarningFreePercent.'
        }
        $parameters = [ordered]@{
            DiskWarningFreePercent = $DiskWarningFreePercent
            DiskCriticalFreePercent = $DiskCriticalFreePercent
        }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATEndpointHealth' `
            -CollectorName 'Get-KNATEndpointHealthTarget' -InputObjects $items.ToArray() `
            -CollectorParameters $parameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
