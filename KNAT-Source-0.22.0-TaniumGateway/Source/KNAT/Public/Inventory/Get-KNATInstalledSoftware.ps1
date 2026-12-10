function Get-KNATInstalledSoftware {
    <#
    .SYNOPSIS
        Returns registry-based installed-software inventory.

    .DESCRIPTION
        Reads the 64-bit and 32-bit uninstall registry views without querying
        Win32_Product. Raw uninstall command strings are not returned.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [switch]$IncludeUpdates,
        [switch]$IncludeSystemComponents,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 4,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 300,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        $collectorParameters = [ordered]@{
            IncludeUpdates = [bool]$IncludeUpdates
            IncludeSystemComponents = [bool]$IncludeSystemComponents
        }
        return Invoke-KNATInventoryOperation `
            -FunctionName 'Get-KNATInstalledSoftware' `
            -CollectorName 'Get-KNATInstalledSoftwareTarget' `
            -CollectorParameters $collectorParameters `
            -InputObjects $items.ToArray() `
            -ThrottleLimit $ThrottleLimit `
            -TimeoutSeconds $TimeoutSeconds `
            -MaximumTargets $MaximumTargets `
            -OperationRoot $OperationRoot
    }
}
