function Get-KNATEventInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$LogName,
        [AllowEmptyCollection()][string[]]$ProviderName = @(),
        [AllowEmptyCollection()][int[]]$Id = @(),
        [AllowEmptyCollection()][int[]]$Level = @(),
        [datetime]$StartTime = ([datetime]::Now.AddHours(-24)),
        [datetime]$EndTime = [datetime]::Now,
        [ValidateRange(1, 5000)][int]$MaxEvents = 200,
        [bool]$IncludeMessage = $true,
        [bool]$IncludeEventData = $true,
        # Optional complete XPath query. When set, it replaces the ProviderName, Id, Level and time
        # filters, so it must contain them itself. Callers use it for EventData conditions.
        [AllowNull()][string]$FilterXPath,
        [AllowNull()][object]$Context
    )

    if ($EndTime -lt $StartTime) { throw 'EndTime cannot be earlier than StartTime.' }
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $warnings = New-Object System.Collections.Generic.List[string]
    try {
        # Read one event more than the limit so a truncated result can be reported.
        $parameters = @{ MaxEvents = ($MaxEvents + 1); ErrorAction = 'Stop' }
        if ([string]::IsNullOrWhiteSpace($FilterXPath)) {
            $filter = @{ LogName = @($LogName); StartTime = $StartTime; EndTime = $EndTime }
            if ($ProviderName.Count -gt 0) { $filter.ProviderName = @($ProviderName) }
            if ($Id.Count -gt 0) { $filter.Id = @($Id) }
            if ($Level.Count -gt 0) { $filter.Level = @($Level) }
            $parameters.FilterHashtable = $filter
        }
        else {
            $parameters.LogName = @($LogName)
            $parameters.FilterXPath = $FilterXPath
        }
        if (-not $Target.IsLocal) { $parameters.ComputerName = [string]$Target.ComputerName }

        $events = @()
        try {
            $events = @(Get-WinEvent @parameters)
        }
        catch {
            if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*' -or
                $_.Exception.Message -match 'No events were found') {
                $events = @()
            }
            else { throw }
        }

        $truncated = ($events.Count -gt $MaxEvents)
        if ($truncated) {
            $events = @($events | Select-Object -First $MaxEvents)
            $warnings.Add("Event results reached the MaxEvents limit of $MaxEvents; older matching events were not read.")
        }

        $eventDataErrors = New-Object System.Collections.Generic.List[string]
        $records = foreach ($event in $events) {
            $message = $null
            if ($IncludeMessage) {
                try { $message = [string]$event.Message } catch { $message = $null }
            }
            $eventData = if ($IncludeEventData) { ConvertFrom-KNATEventXmlData -Event $event -ErrorList $eventDataErrors } else { [ordered]@{} }
            $properties = @()
            if ($IncludeEventData) {
                # Add each value as one item. A pipeline would unroll a byte[] value into single bytes.
                $propertyValues = New-Object System.Collections.Generic.List[object]
                foreach ($eventProperty in @($event.Properties)) {
                    if ($null -eq $eventProperty) { $propertyValues.Add($null) }
                    else { $propertyValues.Add($eventProperty.Value) }
                }
                $properties = $propertyValues.ToArray()
            }
            $userId = Get-KNATObjectPropertyValue -InputObject $event -Name 'UserId'
            $record = [pscustomobject]@{
                ComputerName        = if ([string]::IsNullOrWhiteSpace([string]$event.MachineName)) { [string]$Target.ComputerName } else { [string]$event.MachineName }
                TimeCreated         = ConvertTo-KNATDateTime $event.TimeCreated
                RecordId            = if ($null -eq $event.RecordId) { $null } else { [long]$event.RecordId }
                Id                  = [int]$event.Id
                Level               = if ($null -eq $event.Level) { $null } else { [int]$event.Level }
                LevelDisplayName    = [string]$event.LevelDisplayName
                ProviderName        = [string]$event.ProviderName
                LogName             = [string]$event.LogName
                UserId              = if ($null -eq $userId) { $null } else { [string]$userId.Value }
                ProcessId           = if ($null -eq $event.ProcessId) { $null } else { [int]$event.ProcessId }
                ThreadId            = if ($null -eq $event.ThreadId) { $null } else { [int]$event.ThreadId }
                TaskDisplayName     = [string]$event.TaskDisplayName
                OpcodeDisplayName   = [string]$event.OpcodeDisplayName
                KeywordsDisplayName = @($event.KeywordsDisplayNames)
                Message             = $message
                EventData           = $eventData
                Properties          = $properties
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.EventRecord')
            $record
        }
        if ($eventDataErrors.Count -gt 0) {
            $warnings.Add(('EventData could not be read for {0} of {1} events. First error: {2}' -f $eventDataErrors.Count, @($records).Count, $eventDataErrors[0]))
        }

        $data = [pscustomobject]@{
            SchemaVersion    = '1.0'
            ComputerName     = [string]$Target.ComputerName
            LogName          = @($LogName)
            ProviderName     = @($ProviderName)
            Id               = @($Id)
            Level            = @($Level)
            StartTime        = $StartTime
            EndTime          = $EndTime
            MaxEvents        = $MaxEvents
            EventCount       = @($records).Count
            Truncated        = $truncated
            IncludeMessage   = $IncludeMessage
            IncludeEventData = $IncludeEventData
            Events           = @($records)
            CollectedAt      = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.EventInventory')
        $transport = if ($Target.IsLocal) { 'LocalEventLog' } else { 'RemoteEventLog' }
        return New-KNATInventoryProviderResult -Target $Target -Provider 'Get-WinEvent' -Transport $transport -Data $data -Warnings $warnings.ToArray() -QueryCount 1 -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally { $stopwatch.Stop() }
}
