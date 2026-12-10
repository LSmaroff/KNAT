function Get-KNATLogonEventTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowEmptyCollection()][string[]]$EventType = @(),
        [datetime]$StartTime = ([datetime]::Now.AddDays(-7)),
        [datetime]$EndTime = [datetime]::Now,
        [ValidateRange(1, 5000)][int]$MaxEvents = 200,
        [bool]$InteractiveOnly = $false,
        [AllowNull()][object]$Context
    )

    $map = [ordered]@{
        SuccessfulLogon    = 4624
        FailedLogon        = 4625
        Logoff             = 4634
        UserInitiatedLogoff = 4647
        ExplicitCredential = 4648
        SessionDisconnected = 4779
    }
    $selectedTypes = if ($EventType.Count -eq 0) { @($map.Keys) } else { @($EventType) }
    $ids = @($selectedTypes | ForEach-Object { [int]$map[$_] } | Sort-Object -Unique)
    $providerResult = Get-KNATEventInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -LogName @('Security') -Id $ids -StartTime $StartTime -EndTime $EndTime -MaxEvents $MaxEvents -IncludeMessage $true -IncludeEventData $true

    $records = New-Object System.Collections.Generic.List[object]
    foreach ($event in @($providerResult.Data.Events)) {
        $record = ConvertTo-KNATLogonEventRecord `
            -Event $event `
            -EventTypeMap $map `
            -InteractiveOnly $InteractiveOnly
        if ($null -ne $record) { $records.Add($record) }
    }

    $resultData = [pscustomobject]@{
        SchemaVersion   = '1.0'
        ComputerName    = [string]$Target.ComputerName
        EventTypes      = $selectedTypes
        InteractiveOnly = $InteractiveOnly
        StartTime       = $StartTime
        EndTime         = $EndTime
        MaxEvents       = $MaxEvents
        EventCount      = $records.Count
        Events          = $records.ToArray()
        CollectedAt     = [datetimeoffset]::Now
    }
    $resultData.PSObject.TypeNames.Insert(0, 'KNAT.LogonEventInventory')
    return New-KNATInventoryProviderResult -Target $Target -Provider 'Get-WinEvent' -Transport $providerResult.Transport -Data $resultData -Warnings $providerResult.Warnings -QueryCount $providerResult.QueryCount -DurationMs $providerResult.DurationMs
}
