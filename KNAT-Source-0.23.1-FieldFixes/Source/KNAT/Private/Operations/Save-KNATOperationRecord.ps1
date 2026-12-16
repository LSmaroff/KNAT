function Save-KNATOperationRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Operation,
        [string]$OperationRoot
    )

    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists
    $storageRecord = ConvertTo-KNATOperationStorageRecord -Operation $Operation
    $operationDirectory = Join-Path -Path $root -ChildPath $storageRecord.OperationId
    if (-not (Test-Path -LiteralPath $operationDirectory -PathType Container)) {
        $null = New-Item -Path $operationDirectory -ItemType Directory -Force -ErrorAction Stop
    }

    $operationPath = Join-Path -Path $operationDirectory -ChildPath 'operation.json'
    Write-KNATJsonFile -Path $operationPath -InputObject $storageRecord

    $historyPath = Join-Path -Path $root -ChildPath 'history.jsonl'
    $historyRecord = [pscustomobject][ordered]@{
        SchemaVersion   = '1.0'
        RecordedAt      = [datetimeoffset]::Now
        OperationId     = $storageRecord.OperationId
        ParentOperationId = $storageRecord.ParentOperationId
        Function        = $storageRecord.Function
        Category        = $storageRecord.Category
        StateChanging   = $storageRecord.StateChanging
        StartTime       = $storageRecord.StartTime
        EndTime         = $storageRecord.EndTime
        Status          = $storageRecord.Status
        TargetCount     = $storageRecord.TargetCount
        SucceededCount  = $storageRecord.SucceededCount
        FailedCount     = $storageRecord.FailedCount
        OperationPath   = $operationPath
    }
    $historyJson = ConvertTo-Json -InputObject $historyRecord -Depth 8 -Compress
    Write-KNATJsonLine -Path $historyPath -Json $historyJson

    $result = [pscustomobject]@{
        SchemaVersion     = '1.0'
        OperationId       = $Operation.OperationId
        OperationRoot     = $root
        OperationDirectory = $operationDirectory
        OperationPath     = $operationPath
        HistoryPath       = $historyPath
        WrittenAt         = [datetime]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.OperationWriteResult')
    return $result
}
