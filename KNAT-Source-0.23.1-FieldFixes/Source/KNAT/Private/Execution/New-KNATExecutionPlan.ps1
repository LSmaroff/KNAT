function New-KNATExecutionPlan {
    [CmdletBinding(DefaultParameterSetName = 'ReadOnly')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$FunctionName,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Category,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Targets,
        [Parameter(Mandatory, ParameterSetName = 'ReadOnly')][switch]$ReadOnly,
        [Parameter(Mandatory, ParameterSetName = 'StateChanging')][switch]$StateChanging,
        [guid]$OperationId = [guid]::NewGuid(),
        [ValidateRange(1, 64)][int]$ThrottleLimit = 15,
        [ValidateRange(1, 1000)][int]$BatchSize = 50,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 60,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000
    )

    if ($OperationId -eq [guid]::Empty) {
        throw 'OperationId cannot be an empty GUID.'
    }
    if ($Targets.Count -gt $MaximumTargets) {
        throw "Target count $($Targets.Count) exceeds the maximum of $MaximumTargets."
    }
    foreach ($target in $Targets) {
        if ($target.PSObject.TypeNames[0] -ne 'KNAT.Target') {
            throw 'Every execution-plan target must be a KNAT.Target object.'
        }
    }

    $eligibleTargets = @($Targets | Where-Object EligibleForExecution)
    $ineligibleTargets = @($Targets | Where-Object { -not $_.EligibleForExecution })
    $batches = New-Object System.Collections.Generic.List[object]
    $batchNumber = 0
    for ($start = 0; $start -lt $eligibleTargets.Count; $start += $BatchSize) {
        $batchNumber++
        $end = [math]::Min($start + $BatchSize - 1, $eligibleTargets.Count - 1)
        $batchTargets = @($eligibleTargets[$start..$end])
        $batches.Add([pscustomobject]@{
            BatchNumber = $batchNumber
            StartIndex  = $start + 1
            EndIndex    = $end + 1
            TargetCount = $batchTargets.Count
            Targets     = $batchTargets
        })
    }

    $result = [pscustomobject]@{
        SchemaVersion    = '1.0'
        OperationId      = $OperationId
        Function         = $FunctionName
        Category         = $Category
        ReadOnly         = [bool]$ReadOnly
        StateChanging    = [bool]$StateChanging
        CreatedAt        = [datetimeoffset]::Now
        TargetCount      = $Targets.Count
        EligibleCount    = $eligibleTargets.Count
        IneligibleCount  = $ineligibleTargets.Count
        ThrottleLimit    = $ThrottleLimit
        BatchSize        = $BatchSize
        TimeoutSeconds   = $TimeoutSeconds
        MaximumTargets   = $MaximumTargets
        Targets          = @($Targets)
        EligibleTargets  = $eligibleTargets
        IneligibleTargets = $ineligibleTargets
        Batches          = $batches.ToArray()
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ExecutionPlan')
    return $result
}
