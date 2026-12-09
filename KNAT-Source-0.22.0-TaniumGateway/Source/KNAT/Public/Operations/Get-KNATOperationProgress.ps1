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
    else {
        # One file-system path for the check and the .NET read below, also for a drive-relative
        # path such as 'C:progress.json' or a PowerShell drive name.
        $Path = Resolve-KNATFileSystemPath -Path $Path
    }

    if (-not [IO.File]::Exists($Path)) {
        return
    }

    if (-not $History) {
        $record = Read-KNATJsonFile -Path $Path
        return ConvertFrom-KNATProgressRecord -Record ([pscustomobject]$record)
    }

    # The shared reader never blocks a running operation's appends. A line that is not a JSON object
    # is skipped and reported in one warning, so the readable records are still returned: a complete
    # line damaged by an interrupted write (the writer ends it before its next append), or a final
    # line that has no line break yet (an append in progress or cut short).
    $records = New-Object 'System.Collections.Generic.Queue[object]'
    $incompleteLineNumber = 0
    $damagedLineCount = 0
    $firstDamagedLineNumber = 0
    Read-KNATJsonLinesFile -Path $Path -RecordName 'progress' | ForEach-Object {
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
        $records.Enqueue((ConvertFrom-KNATProgressRecord -Record $_.Record))
        while ($records.Count -gt $Tail) { $null = $records.Dequeue() }
    }
    # One warning per file read. It names line numbers only, never the line content.
    $skipNotes = New-Object 'System.Collections.Generic.List[string]'
    if ($damagedLineCount -gt 0) {
        $skipNotes.Add(("Skipped {0} damaged progress record(s) in '{1}' that are not valid JSON objects, first at line {2}. A line can be damaged by an interrupted write." -f $damagedLineCount, $Path, $firstDamagedLineNumber))
    }
    if ($incompleteLineNumber -gt 0) {
        $skipNotes.Add(("Skipped an incomplete final progress record at line {0} in '{1}'. It is still being written, or its write was interrupted." -f $incompleteLineNumber, $Path))
    }
    if ($skipNotes.Count -gt 0) {
        Write-Warning ($skipNotes -join ' ')
    }
    return $records.ToArray()
}
