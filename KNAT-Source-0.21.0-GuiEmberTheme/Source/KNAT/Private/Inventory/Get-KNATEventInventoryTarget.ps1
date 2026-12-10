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
        [AllowNull()][object]$Context
    )

    if ($EndTime -lt $StartTime) { throw 'EndTime cannot be earlier than StartTime.' }
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $filter = @{ LogName = @($LogName); StartTime = $StartTime; EndTime = $EndTime }
        if ($ProviderName.Count -gt 0) { $filter.ProviderName = @($ProviderName) }
        if ($Id.Count -gt 0) { $filter.Id = @($Id) }
        if ($Level.Count -gt 0) { $filter.Level = @($Level) }

        $parameters = @{ FilterHashtable = $filter; MaxEvents = $MaxEvents; ErrorAction = 'Stop' }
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

        $records = foreach ($event in $events) {
            $message = $null
            if ($IncludeMessage) {
                try { $message = [string]$event.Message } catch { $message = $null }
            }
            $eventData = if ($IncludeEventData) { ConvertFrom-KNATEventXmlData -Event $event } else { [ordered]@{} }
            $properties = @()
            if ($IncludeEventData) {
                $properties = @($event.Properties | ForEach-Object { $_.Value })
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
            IncludeMessage   = $IncludeMessage
            IncludeEventData = $IncludeEventData
            Events           = @($records)
            CollectedAt      = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.EventInventory')
        $transport = if ($Target.IsLocal) { 'LocalEventLog' } else { 'RemoteEventLog' }
        return New-KNATInventoryProviderResult -Target $Target -Provider 'Get-WinEvent' -Transport $transport -Data $data -QueryCount 1 -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally { $stopwatch.Stop() }
}
