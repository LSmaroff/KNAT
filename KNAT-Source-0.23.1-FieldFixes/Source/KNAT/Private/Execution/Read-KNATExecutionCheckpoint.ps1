function Read-KNATExecutionCheckpoint {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path)

    $record = Read-KNATJsonFile -Path $Path
    if ([string]$record.schemaVersion -ne '1.0') {
        throw 'Unsupported execution-checkpoint schema version.'
    }
    $operationId = [guid]::Empty
    if (-not [guid]::TryParse([string]$record.OperationId, [ref]$operationId) -or
        $operationId -eq [guid]::Empty) {
        throw 'Execution checkpoint contains an invalid OperationId.'
    }

    $targetStates = @($record.TargetStates)
    if ($targetStates.Count -ne [int]$record.TargetCount) {
        throw 'Execution checkpoint target-state count does not match TargetCount.'
    }
    $validStates = @('Pending', 'InProgress', 'Succeeded', 'Failed', 'Skipped', 'TimedOut', 'Cancelled', 'VerificationFailed', 'Unknown')
    $seenIndexes = @{}
    foreach ($targetState in $targetStates) {
        $inputIndex = [int]$targetState.InputIndex
        if ($inputIndex -lt 1 -or $seenIndexes.ContainsKey([string]$inputIndex)) {
            throw 'Execution checkpoint contains an invalid or duplicate target InputIndex.'
        }
        if ($validStates -notcontains [string]$targetState.State) {
            throw "Execution checkpoint contains unsupported target state '$($targetState.State)'."
        }
        $seenIndexes[[string]$inputIndex] = $true
    }

    $result = [pscustomobject]@{
        SchemaVersion  = '1.0'
        OperationId    = $operationId
        Function       = [string]$record.Function
        Category       = [string]$record.Category
        ReadOnly       = [bool]$record.ReadOnly
        StateChanging  = [bool]$record.StateChanging
        TargetCount    = [int]$record.TargetCount
        EligibleCount  = [int]$record.EligibleCount
        ThrottleLimit  = [int]$record.ThrottleLimit
        BatchSize      = [int]$record.BatchSize
        TimeoutSeconds = [int]$record.TimeoutSeconds
        UpdatedAt      = [datetimeoffset]$record.UpdatedAt
        TargetStates   = $targetStates
        Path           = [IO.Path]::GetFullPath($Path)
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ExecutionCheckpoint')
    return $result
}
