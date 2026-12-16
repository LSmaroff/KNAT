function Save-KNATTargetResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$TargetResult,
        [string]$OperationRoot
    )

    $record = ConvertTo-KNATTargetResultStorageRecord -TargetResult $TargetResult
    $safeRecord = Protect-KNATLogData -InputObject $record
    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists
    $operationDirectory = Join-Path -Path $root -ChildPath $record.OperationId
    if (-not (Test-Path -LiteralPath $operationDirectory -PathType Container)) {
        $null = New-Item -Path $operationDirectory -ItemType Directory -Force -ErrorAction Stop
    }

    $path = Join-Path -Path $operationDirectory -ChildPath 'results.jsonl'
    $json = ConvertTo-Json -InputObject $safeRecord -Depth 24 -Compress
    Write-KNATJsonLine -Path $path -Json $json

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        OperationId   = $TargetResult.OperationId
        ResultsPath   = $path
        BytesWritten  = [Text.Encoding]::UTF8.GetByteCount($json + [Environment]::NewLine)
        WrittenAt     = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.TargetResultWriteResult')
    return $result
}
