function Get-KNATGuiOperationList {
    <#
    .SYNOPSIS
        Lists bounded local operation-history rows for the GUI Operations workspace.

    .DESCRIPTION
        Reads operation records only through Get-KNATOperation. When the bulk read
        fails because one stored record is unreadable, each operation folder is read
        individually through Get-KNATOperation -OperationId so readable history is
        still shown and every unreadable folder is reported as its own row. Returns
        a KNAT.GuiOperationList wrapper whose Items, Warnings, and Truncated
        properties feed the shared GUI result views and notices.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Request
    )

    $root = [string]$Request.OperationRoot
    $tail = [int]$Request.Tail
    $warnings = New-Object 'System.Collections.Generic.List[string]'
    $readableRows = New-Object 'System.Collections.Generic.List[object]'
    $unreadableRows = New-Object 'System.Collections.Generic.List[object]'
    $truncated = $false

    $filterParameters = @{}
    if (-not [string]::IsNullOrWhiteSpace([string]$Request.FunctionName)) {
        $filterParameters.FunctionName = [string]$Request.FunctionName
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Request.Status)) {
        $filterParameters.Status = [string]$Request.Status
    }

    if (-not (Test-Path -LiteralPath $root -PathType Container)) {
        $warnings.Add("No operation history was found. The folder does not exist yet: $root")
    }
    else {
        $records = $null
        $bulkFailure = $null
        try {
            $records = @(Get-KNATOperation -OperationRoot $root -Tail ($tail + 1) @filterParameters)
        }
        catch {
            $bulkFailure = $_.Exception.Message
        }

        if ($null -eq $bulkFailure) {
            foreach ($record in $records) {
                if ($null -ne $record) {
                    $readableRows.Add((ConvertTo-KNATGuiOperationRow -Operation $record))
                }
            }
        }
        else {
            $readableRecords = New-Object 'System.Collections.Generic.List[object]'
            foreach ($directory in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction Stop | Sort-Object -Property Name)) {
                $recordPath = Join-Path -Path $directory.FullName -ChildPath 'operation.json'
                if (-not (Test-Path -LiteralPath $recordPath -PathType Leaf)) {
                    continue
                }
                $folderOperationId = [guid]::Empty
                $failure = $null
                if (-not [guid]::TryParse($directory.Name, [ref]$folderOperationId) -or
                    $folderOperationId -eq [guid]::Empty) {
                    $failure = 'The folder name is not an operation ID, so the record was not read.'
                }
                else {
                    try {
                        $record = Get-KNATOperation -OperationRoot $root -OperationId $folderOperationId
                        if ($null -eq $record) {
                            $failure = 'The operation record could not be read.'
                        }
                        elseif (($filterParameters.ContainsKey('FunctionName') -and $record.Function -ne $filterParameters.FunctionName) -or
                                ($filterParameters.ContainsKey('Status') -and $record.Status -ne $filterParameters.Status)) {
                            continue
                        }
                        else {
                            $readableRecords.Add($record)
                        }
                    }
                    catch {
                        $failure = $_.Exception.Message
                    }
                }
                if ($null -ne $failure) {
                    $unreadable = [pscustomobject]@{
                        OperationId     = $directory.Name
                        Function        = $null
                        Category        = $null
                        Status          = 'Unreadable'
                        ReadOnly        = $null
                        StartTime       = $null
                        EndTime         = $null
                        Duration        = $null
                        TargetCount     = $null
                        CompletedCount  = $null
                        SucceededCount  = $null
                        FailedCount     = $null
                        SkippedCount    = $null
                        CancelledCount  = $null
                        TimedOutCount   = $null
                        Operator        = $null
                        SourceComputer  = $null
                        PowerShell      = $null
                        ReadError       = $failure
                    }
                    $unreadable.PSObject.TypeNames.Insert(0, 'KNAT.GuiOperationRow')
                    $unreadableRows.Add($unreadable)
                }
            }
            # Sort by the UTC instant, as Get-KNATOperation does, so the hour repeated when
            # daylight saving time ends does not misorder records. A record without a start
            # time sorts last.
            $startTimeUtc = @{
                Expression = {
                    if ($null -eq $_.StartTime) { [datetime]::MinValue }
                    else { ([datetime]$_.StartTime).ToUniversalTime() }
                }
                Descending = $true
            }
            foreach ($record in @($readableRecords | Sort-Object -Property $startTimeUtc)) {
                $readableRows.Add((ConvertTo-KNATGuiOperationRow -Operation $record))
            }
            $warnings.Add(("{0} operation folder(s) could not be read and are listed first with Status Unreadable. Review those folders before relying on the history." -f $unreadableRows.Count))
        }
    }

    $combined = @(@($unreadableRows.ToArray()) + @($readableRows.ToArray()))
    if ($combined.Count -gt $tail) {
        $truncated = $true
        $combined = @($combined | Select-Object -First $tail)
    }
    if ($combined.Count -eq 0 -and $warnings.Count -eq 0) {
        if ($filterParameters.Count -gt 0) {
            $warnings.Add('No operation matched the selected filters.')
        }
        else {
            $warnings.Add("No operation records were found in $root.")
        }
    }

    $list = [pscustomobject]@{
        OperationRoot = $root
        RowCount      = $combined.Count
        Truncated     = $truncated
        Warnings      = @($warnings.ToArray())
        Items         = $combined
    }
    $list.PSObject.TypeNames.Insert(0, 'KNAT.GuiOperationList')
    return $list
}
