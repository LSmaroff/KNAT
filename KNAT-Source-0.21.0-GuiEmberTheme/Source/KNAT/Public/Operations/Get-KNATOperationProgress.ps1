function Get-KNATOperationProgress {
    <#
    .SYNOPSIS
        Reads current or historical progress for a KNAT operation.
    #>
    [CmdletBinding(DefaultParameterSetName = 'ById')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ParameterSetName = 'ById')][guid]$OperationId,
        [Parameter(Mandatory, ParameterSetName = 'ByPath')][ValidateNotNullOrEmpty()][string]$Path,
        [string]$OperationRoot,
        [switch]$History,
        [ValidateRange(1, 5000)][int]$Tail = 100
    )

    if ($PSCmdlet.ParameterSetName -eq 'ById') {
        if ($OperationId -eq [guid]::Empty) {
            throw 'OperationId cannot be an empty GUID.'
        }
        $root = Get-KNATOperationRoot -OperationRoot $OperationRoot
        $operationDirectory = Join-Path -Path $root -ChildPath $OperationId.ToString('D')
        $Path = Join-Path -Path $operationDirectory -ChildPath $(if ($History) { 'progress.jsonl' } else { 'progress.json' })
    }
    elseif (-not [IO.Path]::IsPathRooted($Path)) {
        throw "Progress path must be absolute: $Path"
    }

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return
    }

    if (-not $History) {
        $record = Read-KNATJsonFile -Path $Path
        return ConvertFrom-KNATProgressRecord -Record ([pscustomobject]$record)
    }

    $records = New-Object 'System.Collections.Generic.Queue[object]'
    $lineNumber = 0
    foreach ($line in [IO.File]::ReadLines($Path)) {
        $lineNumber++
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try { $record = ConvertFrom-Json -InputObject $line -ErrorAction Stop }
        catch { throw "Invalid progress JSON Lines record in '$Path' at line $lineNumber. $($_.Exception.Message)" }
        $records.Enqueue((ConvertFrom-KNATProgressRecord -Record $record))
        while ($records.Count -gt $Tail) { $null = $records.Dequeue() }
    }
    return $records.ToArray()
}
