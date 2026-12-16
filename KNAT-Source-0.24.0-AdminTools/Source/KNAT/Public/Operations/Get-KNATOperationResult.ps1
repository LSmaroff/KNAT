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
    else {
        # One file-system path for the check and the .NET read below, also for a drive-relative
        # path such as 'C:results.jsonl' or a PowerShell drive name.
        $Path = Resolve-KNATFileSystemPath -Path $Path
    }

    if (-not [IO.File]::Exists($Path)) { return }

    $filterSucceeded = $null
    if ($null -ne $Succeeded -and -not [string]::IsNullOrWhiteSpace([string]$Succeeded)) {
        try { $filterSucceeded = [bool]::Parse([string]$Succeeded) }
        catch { throw 'Succeeded must be true or false when supplied.' }
    }

    # The shared reader never blocks a running operation's appends. A line that is not a JSON object
    # is skipped and reported in one warning, so the readable records are still returned: a complete
    # line damaged by an interrupted write (the writer ends it before its next append), or a final
    # line that has no line break yet (an append in progress or cut short).
    $results = New-Object 'System.Collections.Generic.Queue[object]'
    $incompleteLineNumber = 0
    $damagedLineCount = 0
    $firstDamagedLineNumber = 0
    Read-KNATJsonLinesFile -Path $Path -RecordName 'target-result' | ForEach-Object {
        if (-not $_.Complete) {
            if ($_.Terminated) {
                $damagedLineCount++
                if ($firstDamagedLineNumber -eq 0) { $firstDamagedLineNumber = $_.LineNumber }
            }
            else {
                $incompleteLineNumber = $_.LineNumber
            }
            return
        }
        $result = ConvertFrom-KNATTargetResultStorageRecord -Record $_.Record
        if (-not [string]::IsNullOrWhiteSpace($Status) -and $result.Status -ne $Status) { return }
        if ($null -ne $filterSucceeded -and $result.Succeeded -ne $filterSucceeded) { return }
        $results.Enqueue($result)
        while ($results.Count -gt $Tail) { $null = $results.Dequeue() }
    }
    # One warning per file read. It names line numbers only, never the line content.
    $skipNotes = New-Object 'System.Collections.Generic.List[string]'
    if ($damagedLineCount -gt 0) {
        $skipNotes.Add(("Skipped {0} damaged target-result record(s) in '{1}' that are not valid JSON objects, first at line {2}. A line can be damaged by an interrupted write." -f $damagedLineCount, $Path, $firstDamagedLineNumber))
    }
    if ($incompleteLineNumber -gt 0) {
        $skipNotes.Add(("Skipped an incomplete final target-result record at line {0} in '{1}'. It is still being written, or its write was interrupted." -f $incompleteLineNumber, $Path))
    }
    if ($skipNotes.Count -gt 0) {
        Write-Warning ($skipNotes -join ' ')
    }
    return $results.ToArray()
}
