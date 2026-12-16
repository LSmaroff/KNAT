function Get-KNATProcess {
    <#
    .SYNOPSIS
        Returns structured Windows process inventory.

    .DESCRIPTION
        Retrieves process identity, parent, session, path, start time, and memory
        data through CIM. Owner and command-line collection are opt-in because they
        require additional access and may expose sensitive operational details.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [AllowEmptyCollection()][string[]]$Name = @(),
        [AllowEmptyCollection()][uint32[]]$ProcessId = @(),
        [switch]$IncludeOwner,
        [switch]$IncludeCommandLine,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        $collectorParameters = [ordered]@{
            Name               = @($Name)
            ProcessId          = @($ProcessId)
            IncludeOwner       = [bool]$IncludeOwner
            IncludeCommandLine = [bool]$IncludeCommandLine
        }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATProcess' -CollectorName 'Get-KNATProcessInventoryTarget' -InputObjects $items.ToArray() -CollectorParameters $collectorParameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
