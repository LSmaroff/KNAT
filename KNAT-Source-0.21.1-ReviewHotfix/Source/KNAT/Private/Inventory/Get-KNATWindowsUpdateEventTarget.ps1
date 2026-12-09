function Get-KNATWindowsUpdateEventTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowEmptyCollection()][int[]]$Id = @(),
        [datetime]$StartTime = ([datetime]::Now.AddDays(-30)),
        [datetime]$EndTime = [datetime]::Now,
        [ValidateRange(1, 5000)][int]$MaxEvents = 200,
        [AllowNull()][object]$Context
    )

    $providerResult = Get-KNATEventInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -LogName @('System') -ProviderName @('Microsoft-Windows-WindowsUpdateClient') -Id $Id -StartTime $StartTime -EndTime $EndTime -MaxEvents $MaxEvents -IncludeMessage $true -IncludeEventData $true
    $data = [pscustomobject]@{
        SchemaVersion = '1.0'
        ComputerName  = [string]$Target.ComputerName
        ProviderName  = 'Microsoft-Windows-WindowsUpdateClient'
        Id            = @($Id)
        StartTime     = $StartTime
        EndTime       = $EndTime
        MaxEvents     = $MaxEvents
        EventCount    = $providerResult.Data.EventCount
        Truncated     = [bool]$providerResult.Data.Truncated
        Events        = @($providerResult.Data.Events)
        CollectedAt   = [datetimeoffset]::Now
    }
    $data.PSObject.TypeNames.Insert(0, 'KNAT.WindowsUpdateEventInventory')
    return New-KNATInventoryProviderResult -Target $Target -Provider 'Get-WinEvent' -Transport $providerResult.Transport -Data $data -Warnings $providerResult.Warnings -QueryCount $providerResult.QueryCount -DurationMs $providerResult.DurationMs
}
