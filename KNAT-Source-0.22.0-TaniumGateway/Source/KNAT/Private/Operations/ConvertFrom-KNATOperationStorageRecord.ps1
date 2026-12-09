function ConvertFrom-KNATOperationStorageRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Record
    )

    $operationId = [guid]::Empty
    if (-not [guid]::TryParse([string]$Record.OperationId, [ref]$operationId) -or
        $operationId -eq [guid]::Empty) {
        throw 'Stored operation record contains an invalid OperationId.'
    }

    $parameters = @{
        FunctionName        = [string]$Record.Function
        Category            = [string]$Record.Category
        OperationId         = $operationId
        StartTime           = [datetime]$Record.StartTime
        TargetCount         = [int]$Record.TargetCount
        CompletedCount      = [int]$Record.CompletedCount
        SucceededCount      = [int]$Record.SucceededCount
        FailedCount         = [int]$Record.FailedCount
        SkippedCount        = [int]$Record.SkippedCount
        CancelledCount      = [int]$Record.CancelledCount
        TimedOutCount       = [int]$Record.TimedOutCount
        RestartRequiredCount = [int]$Record.RestartRequiredCount
        Status              = [string]$Record.Status
        Operator            = [string]$Record.Operator
        AdministrativeIdentity = [string]$Record.AdministrativeIdentity
        SourceComputer      = [string]$Record.SourceComputer
        SourceSessionId     = [int]$Record.SourceSessionId
        PowerShellVersion   = [version][string]$Record.PowerShellVersion
        PowerShellEdition   = [string]$Record.PowerShellEdition
        CheckpointPath      = $Record.CheckpointPath
        ReportPath          = $Record.ReportPath
    }

    if ([bool]$Record.ReadOnly) {
        $parameters.ReadOnly = $true
    }
    else {
        $parameters.StateChanging = $true
    }
    if ($null -ne $Record.ParentOperationId -and
        -not [string]::IsNullOrWhiteSpace([string]$Record.ParentOperationId)) {
        $parameters.ParentOperationId = [guid][string]$Record.ParentOperationId
    }
    if ($null -ne $Record.EndTime -and
        -not [string]::IsNullOrWhiteSpace([string]$Record.EndTime)) {
        $parameters.EndTime = [datetime]$Record.EndTime
    }

    return New-KNATOperation @parameters
}
