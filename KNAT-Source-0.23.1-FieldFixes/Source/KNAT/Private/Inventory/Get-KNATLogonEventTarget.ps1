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
    # Get-KNATLogonEvent passes $null when no type is selected (its if-expression unrolls @() to
    # $null), and $null.Count throws under strict mode. No selected type means every type.
    $requestedTypes = @($EventType | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    $selectedTypes = if ($requestedTypes.Count -eq 0) { @($map.Keys) } else { $requestedTypes }
    $ids = @($selectedTypes | ForEach-Object { [int]$map[$_] } | Sort-Object -Unique)
    $eventParameters = @{
        Target = $Target; TimeoutSeconds = $TimeoutSeconds; LogName = @('Security'); Id = $ids
        StartTime = $StartTime; EndTime = $EndTime; MaxEvents = $MaxEvents
        IncludeMessage = $true; IncludeEventData = $true
    }
    if ($InteractiveOnly) {
        # Filter the logon type at the source so MaxEvents counts only matching events. FilterHashtable
        # named-data keys (LogonType=...) return no events in Windows PowerShell 5.1, so use XPath.
        # 4624, 4625 and 4634 carry LogonType; 4647, 4648 and 4779 do not and stay unfiltered.
        $timeFormat = "yyyy-MM-dd'T'HH:mm:ss.fff'Z'"
        $culture = [Globalization.CultureInfo]::InvariantCulture
        $startText = $StartTime.ToUniversalTime().ToString($timeFormat, $culture)
        $endText = $EndTime.ToUniversalTime().ToString($timeFormat, $culture)
        $timeFilter = "TimeCreated[@SystemTime>='$startText' and @SystemTime<='$endText']"
        $logonTypeFilter = @(@(2, 7, 10, 11) | ForEach-Object { "Data[@Name='LogonType']='$_'" }) -join ' or '
        $typedIds = @($ids | Where-Object { $_ -in @(4624, 4625, 4634) })
        $untypedIds = @($ids | Where-Object { $_ -notin @(4624, 4625, 4634) })
        $selectors = New-Object System.Collections.Generic.List[string]
        if ($typedIds.Count -gt 0) {
            $selectors.Add(('*[System[({0}) and {1}] and EventData[{2}]]' -f (@($typedIds | ForEach-Object { "EventID=$_" }) -join ' or '), $timeFilter, $logonTypeFilter))
        }
        if ($untypedIds.Count -gt 0) {
            $selectors.Add(('*[System[({0}) and {1}]]' -f (@($untypedIds | ForEach-Object { "EventID=$_" }) -join ' or '), $timeFilter))
        }
        $eventParameters.FilterXPath = $selectors.ToArray() -join ' or '
    }
    $providerResult = Get-KNATEventInventoryTarget @eventParameters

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
        Truncated       = [bool]$providerResult.Data.Truncated
        Events          = $records.ToArray()
        CollectedAt     = [datetimeoffset]::Now
    }
    $resultData.PSObject.TypeNames.Insert(0, 'KNAT.LogonEventInventory')
    return New-KNATInventoryProviderResult -Target $Target -Provider 'Get-WinEvent' -Transport $providerResult.Transport -Data $resultData -Warnings $providerResult.Warnings -QueryCount $providerResult.QueryCount -DurationMs $providerResult.DurationMs
}
