function New-KNATOperation {
    [CmdletBinding(DefaultParameterSetName = 'ReadOnly')]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$FunctionName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Category,

        [Parameter(Mandatory, ParameterSetName = 'ReadOnly')]
        [switch]$ReadOnly,

        [Parameter(Mandatory, ParameterSetName = 'StateChanging')]
        [switch]$StateChanging,

        [guid]$OperationId = [guid]::NewGuid(),

        [AllowNull()]
        [object]$ParentOperationId,

        [datetime]$StartTime = [datetime]::Now,

        [AllowNull()]
        [object]$EndTime,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$TargetCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$CompletedCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$SucceededCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$FailedCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$SkippedCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$CancelledCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$TimedOutCount = 0,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$RestartRequiredCount = 0,

        [ValidateSet(
            'Initialized', 'Planned', 'Running', 'CancellationRequested',
            'Cancelling', 'Cancelled', 'Completed', 'CompletedWithErrors',
            'Failed', 'Interrupted'
        )]
        [string]$Status = 'Initialized',

        [string]$Operator = [Environment]::UserName,
        [string]$AdministrativeIdentity = [Environment]::UserName,
        [string]$SourceComputer = [Environment]::MachineName,
        [int]$SourceSessionId = [Diagnostics.Process]::GetCurrentProcess().SessionId,
        [version]$PowerShellVersion = $PSVersionTable.PSVersion,
        [string]$PowerShellEdition,
        [AllowNull()][string]$CheckpointPath,
        [AllowNull()][string]$ReportPath
    )

    if ($OperationId -eq [guid]::Empty) {
        throw 'OperationId cannot be an empty GUID.'
    }

    $resolvedParentOperationId = $null
    if ($null -ne $ParentOperationId -and
        -not [string]::IsNullOrWhiteSpace([string]$ParentOperationId)) {
        try {
            $resolvedParentOperationId = [guid]$ParentOperationId
        }
        catch {
            throw "ParentOperationId is not a valid GUID: $ParentOperationId"
        }
        if ($resolvedParentOperationId -eq [guid]::Empty) {
            throw 'ParentOperationId cannot be an empty GUID.'
        }
    }

    $resolvedEndTime = $null
    if ($null -ne $EndTime -and -not [string]::IsNullOrWhiteSpace([string]$EndTime)) {
        try {
            $resolvedEndTime = [datetime]$EndTime
        }
        catch {
            throw "EndTime is not a valid date and time: $EndTime"
        }
        # Compare in UTC: local wall-clock times repeat an hour when daylight saving time ends.
        if ($resolvedEndTime.ToUniversalTime() -lt $StartTime.ToUniversalTime()) {
            throw 'EndTime cannot be earlier than StartTime.'
        }
    }

    if ($CompletedCount -gt $TargetCount) {
        throw 'CompletedCount cannot exceed TargetCount.'
    }

    $outcomeCount = $SucceededCount + $FailedCount + $SkippedCount +
        $CancelledCount + $TimedOutCount
    if ($outcomeCount -gt $CompletedCount) {
        throw 'The sum of outcome counts cannot exceed CompletedCount.'
    }

    if ($RestartRequiredCount -gt $TargetCount) {
        throw 'RestartRequiredCount cannot exceed TargetCount.'
    }

    if ([string]::IsNullOrWhiteSpace($PowerShellEdition)) {
        $PowerShellEdition = if ($PSVersionTable.ContainsKey('PSEdition')) {
            [string]$PSVersionTable.PSEdition
        }
        else {
            'Desktop'
        }
    }

    $duration = if ($null -ne $resolvedEndTime) {
        $resolvedEndTime.ToUniversalTime() - $StartTime.ToUniversalTime()
    }
    else {
        $null
    }

    $result = [pscustomobject]@{
        SchemaVersion        = '1.0'
        OperationId          = $OperationId
        ParentOperationId    = $resolvedParentOperationId
        Function             = $FunctionName
        Category             = $Category
        ReadOnly             = [bool]$ReadOnly
        StateChanging        = [bool]$StateChanging
        StartTime            = $StartTime
        EndTime              = $resolvedEndTime
        Duration             = $duration
        Operator             = $Operator
        AdministrativeIdentity = $AdministrativeIdentity
        SourceComputer       = $SourceComputer
        SourceSessionId      = $SourceSessionId
        PowerShellVersion    = $PowerShellVersion
        PowerShellEdition    = $PowerShellEdition
        TargetCount          = $TargetCount
        CompletedCount       = $CompletedCount
        SucceededCount       = $SucceededCount
        FailedCount          = $FailedCount
        SkippedCount         = $SkippedCount
        CancelledCount       = $CancelledCount
        TimedOutCount        = $TimedOutCount
        RestartRequiredCount = $RestartRequiredCount
        Status               = $Status
        CheckpointPath       = $CheckpointPath
        ReportPath           = $ReportPath
    }

    $result.PSObject.TypeNames.Insert(0, 'KNAT.Operation')
    return $result
}
