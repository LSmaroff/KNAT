function Get-KNATHealthAssessment {
    <#
    .SYNOPSIS
        Returns a consolidated read-only endpoint health assessment.
    .DESCRIPTION
        Collects endpoint, ConfigMgr, Tanium, Windows Update, endpoint-security,
        and Windows baseline evidence for each target. The assessment performs no
        update scan, security scan, client action, repair, or remediation and does
        not claim configuration or security compliance.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [ValidateRange(1, 100)][int]$DiskWarningFreePercent = 15,
        [ValidateRange(0, 99)][int]$DiskCriticalFreePercent = 5,
        [ValidateRange(1, 100)][int]$MaximumHotFixes = 10,
        [switch]$IncludeTaniumServerNames,
        [switch]$IncludeSecurityManagementServerNames,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 10,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 300,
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
            DiskWarningFreePercent              = $DiskWarningFreePercent
            DiskCriticalFreePercent             = $DiskCriticalFreePercent
            MaximumHotFixes                     = $MaximumHotFixes
            IncludeTaniumServerNames            = [bool]$IncludeTaniumServerNames
            IncludeSecurityManagementServerNames = [bool]$IncludeSecurityManagementServerNames
        }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATHealthAssessment' `
            -CollectorName 'Get-KNATHealthAssessmentTarget' -InputObjects $items.ToArray() `
            -CollectorParameters $parameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
