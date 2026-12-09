function Get-KNATOperationResult {
    <#
    .SYNOPSIS
        Reads persisted per-target results for a KNAT operation.
    #>
    [CmdletBinding(DefaultParameterSetName = 'ById')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ParameterSetName = 'ById')][guid]$OperationId,
        [Parameter(Mandatory, ParameterSetName = 'ByPath')][ValidateNotNullOrEmpty()][string]$Path,
        [string]$OperationRoot,
        [AllowNull()][string]$Status,
        [AllowNull()][object]$Succeeded,
        [ValidateRange(1, 10000)][int]$Tail = 5000
    )

    if ($PSCmdlet.ParameterSetName -eq 'ById') {
        if ($OperationId -eq [guid]::Empty) { throw 'OperationId cannot be an empty GUID.' }
        $root = Get-KNATOperationRoot -OperationRoot $OperationRoot
        $Path = Join-Path -Path $root -ChildPath ('{0}\results.jsonl' -f $OperationId.ToString('D'))
    }
    elseif (-not [IO.Path]::IsPathRooted($Path)) {
        throw "Result path must be absolute: $Path"
    }

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }

    $filterSucceeded = $null
    if ($null -ne $Succeeded -and -not [string]::IsNullOrWhiteSpace([string]$Succeeded)) {
        try { $filterSucceeded = [bool]::Parse([string]$Succeeded) }
        catch { throw 'Succeeded must be true or false when supplied.' }
    }

    $results = New-Object 'System.Collections.Generic.Queue[object]'
    $lineNumber = 0
    foreach ($line in [IO.File]::ReadLines($Path)) {
        $lineNumber++
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try { $record = ConvertFrom-Json -InputObject $line -ErrorAction Stop }
        catch { throw "Invalid target-result JSON Lines record in '$Path' at line $lineNumber. $($_.Exception.Message)" }
        $result = ConvertFrom-KNATTargetResultStorageRecord -Record $record
        if (-not [string]::IsNullOrWhiteSpace($Status) -and $result.Status -ne $Status) { continue }
        if ($null -ne $filterSucceeded -and $result.Succeeded -ne $filterSucceeded) { continue }
        $results.Enqueue($result)
        while ($results.Count -gt $Tail) { $null = $results.Dequeue() }
    }
    return $results.ToArray()
}
