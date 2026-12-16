function Save-KNATExecutionCheckpoint {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$ExecutionPlan,
        [AllowNull()][System.Collections.IDictionary]$TargetStates,
        [string]$OperationRoot
    )

    if ($ExecutionPlan.PSObject.TypeNames[0] -ne 'KNAT.ExecutionPlan') {
        throw 'ExecutionPlan must be a KNAT.ExecutionPlan object.'
    }
    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists
    $operationDirectory = Join-Path -Path $root -ChildPath $ExecutionPlan.OperationId.ToString('D')
    if (-not (Test-Path -LiteralPath $operationDirectory -PathType Container)) {
        $null = New-Item -Path $operationDirectory -ItemType Directory -Force -ErrorAction Stop
    }

    $states = New-Object System.Collections.Generic.List[object]
    foreach ($target in $ExecutionPlan.Targets) {
        $state = if ($target.EligibleForExecution) { 'Pending' } else { 'Skipped' }
        if ($null -ne $TargetStates -and $TargetStates.Contains([string]$target.InputIndex)) {
            $state = [string]$TargetStates[[string]$target.InputIndex]
        }
        if ($state -notin @('Pending', 'InProgress', 'Succeeded', 'Failed', 'Skipped', 'TimedOut', 'Cancelled', 'VerificationFailed', 'Unknown')) {
            throw "Unsupported execution checkpoint state '$state' for target index $($target.InputIndex)."
        }
        $states.Add([pscustomobject][ordered]@{
            InputIndex   = [int]$target.InputIndex
            ComputerName = [string]$target.ComputerName
            State        = $state
        })
    }

    $record = [pscustomobject][ordered]@{
        SchemaVersion   = '1.0'
        OperationId     = $ExecutionPlan.OperationId.ToString('D')
        Function        = $ExecutionPlan.Function
        Category        = $ExecutionPlan.Category
        ReadOnly        = $ExecutionPlan.ReadOnly
        StateChanging   = $ExecutionPlan.StateChanging
        TargetCount     = $ExecutionPlan.TargetCount
        EligibleCount   = $ExecutionPlan.EligibleCount
        ThrottleLimit   = $ExecutionPlan.ThrottleLimit
        BatchSize       = $ExecutionPlan.BatchSize
        TimeoutSeconds  = $ExecutionPlan.TimeoutSeconds
        UpdatedAt       = [datetimeoffset]::Now
        TargetStates    = $states.ToArray()
    }
    $checkpointPath = Join-Path -Path $operationDirectory -ChildPath 'checkpoint.json'
    Write-KNATJsonFile -Path $checkpointPath -InputObject $record

    $result = [pscustomobject]@{
        SchemaVersion     = '1.0'
        OperationId       = $ExecutionPlan.OperationId
        OperationDirectory = $operationDirectory
        CheckpointPath    = $checkpointPath
        TargetCount       = $record.TargetCount
        WrittenAt         = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.CheckpointWriteResult')
    return $result
}
