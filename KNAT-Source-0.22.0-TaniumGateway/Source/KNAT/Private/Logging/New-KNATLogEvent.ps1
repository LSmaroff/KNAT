function New-KNATLogEvent {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$EventType,

        [AllowNull()]
        [object]$OperationId,

        [AllowNull()][string]$FunctionName,
        [AllowNull()][string]$Status,
        [AllowNull()][string]$Message,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$TargetCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$SucceededCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$FailedCount = 0,

        [ValidateRange(0, [long]::MaxValue)]
        [long]$DurationMs = 0,

        [AllowNull()][object]$Data,
        [datetimeoffset]$Timestamp = [datetimeoffset]::Now
    )

    $allowedEventTypes = @(
        'ApplicationStarted', 'ApplicationClosed', 'ApplicationStartupFailed',
        'ApplicationUnexpectedTerminationDetected', 'ConfigurationLoaded',
        'ConfigurationInvalid', 'ConfigurationChanged', 'CapabilityEvaluated',
        'FunctionStarted', 'FunctionCompleted', 'FunctionFailed',
        'FunctionCancelled', 'UpdateChecked', 'UpdateInstalled',
        'UpdateRolledBack', 'ToolCatalogRefreshed', 'ToolInvoked',
        'MaintenanceCompleted'
    )
    if ($allowedEventTypes -notcontains $EventType) {
        throw "Unsupported KNAT log event type: $EventType"
    }
    if (($SucceededCount + $FailedCount) -gt $TargetCount) {
        throw 'SucceededCount plus FailedCount cannot exceed TargetCount.'
    }

    $resolvedOperationId = $null
    if ($null -ne $OperationId -and -not [string]::IsNullOrWhiteSpace([string]$OperationId)) {
        $parsedOperationId = [guid]::Empty
        if (-not [guid]::TryParse([string]$OperationId, [ref]$parsedOperationId) -or
            $parsedOperationId -eq [guid]::Empty) {
            throw 'OperationId must be a nonempty GUID when supplied.'
        }
        $resolvedOperationId = $parsedOperationId
    }

    $edition = if ($PSVersionTable.ContainsKey('PSEdition')) {
        [string]$PSVersionTable.PSEdition
    }
    else {
        'Desktop'
    }

    $processIdentity = $null
    try {
        $processIdentity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    }
    catch {
        $processIdentity = [Environment]::UserName
    }

    $moduleVersion = $null
    if ($null -ne $MyInvocation.MyCommand.Module) {
        $moduleVersion = $MyInvocation.MyCommand.Module.Version
    }

    $event = [pscustomobject][ordered]@{
        SchemaVersion       = '1.0'
        Timestamp           = $Timestamp
        EventType           = $EventType
        ApplicationVersion  = $moduleVersion
        OperationId         = $resolvedOperationId
        ProcessId           = $PID
        PowerShellVersion   = $PSVersionTable.PSVersion
        PowerShellEdition   = $edition
        ProcessIdentity     = $processIdentity
        SourceComputer      = [Environment]::MachineName
        Function            = $FunctionName
        Status              = $Status
        TargetCount         = $TargetCount
        SucceededCount      = $SucceededCount
        FailedCount         = $FailedCount
        DurationMs          = $DurationMs
        Message             = $Message
        Data                = Protect-KNATLogData -InputObject $Data
    }
    $event.PSObject.TypeNames.Insert(0, 'KNAT.LogEvent')
    return $event
}
