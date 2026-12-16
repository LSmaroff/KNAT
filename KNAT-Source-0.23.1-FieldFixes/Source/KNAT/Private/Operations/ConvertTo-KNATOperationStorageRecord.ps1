function ConvertTo-KNATOperationStorageRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Operation
    )

    if ($Operation.PSObject.TypeNames[0] -ne 'KNAT.Operation') {
        throw 'Operation must be a KNAT.Operation object.'
    }

    return [pscustomobject][ordered]@{
        SchemaVersion        = [string]$Operation.SchemaVersion
        OperationId          = $Operation.OperationId.ToString('D')
        ParentOperationId    = if ($null -ne $Operation.ParentOperationId) { $Operation.ParentOperationId.ToString('D') } else { $null }
        Function             = [string]$Operation.Function
        Category             = [string]$Operation.Category
        ReadOnly             = [bool]$Operation.ReadOnly
        StateChanging        = [bool]$Operation.StateChanging
        StartTime            = ([datetime]$Operation.StartTime).ToString('o')
        EndTime              = if ($null -ne $Operation.EndTime) { ([datetime]$Operation.EndTime).ToString('o') } else { $null }
        DurationMs           = if ($null -ne $Operation.Duration) { [long][math]::Round(([timespan]$Operation.Duration).TotalMilliseconds) } else { $null }
        Operator             = [string]$Operation.Operator
        AdministrativeIdentity = [string]$Operation.AdministrativeIdentity
        SourceComputer       = [string]$Operation.SourceComputer
        SourceSessionId      = [int]$Operation.SourceSessionId
        PowerShellVersion    = [string]$Operation.PowerShellVersion
        PowerShellEdition    = [string]$Operation.PowerShellEdition
        TargetCount          = [int]$Operation.TargetCount
        CompletedCount       = [int]$Operation.CompletedCount
        SucceededCount       = [int]$Operation.SucceededCount
        FailedCount          = [int]$Operation.FailedCount
        SkippedCount         = [int]$Operation.SkippedCount
        CancelledCount       = [int]$Operation.CancelledCount
        TimedOutCount        = [int]$Operation.TimedOutCount
        RestartRequiredCount = [int]$Operation.RestartRequiredCount
        Status               = [string]$Operation.Status
        CheckpointPath       = $Operation.CheckpointPath
        ReportPath           = $Operation.ReportPath
    }
}
