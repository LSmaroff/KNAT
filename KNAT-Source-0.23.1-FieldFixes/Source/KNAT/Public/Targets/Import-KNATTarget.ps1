function Import-KNATTarget {
    <#
    .SYNOPSIS
        Imports KNAT targets from a CSV file.

    .DESCRIPTION
        Imports a bounded CSV containing a ComputerName column and converts each
        row into a KNAT.Target record. The ComputerNameColumn column is the only
        source of the target name; every other column, including columns named
        ComputerName, DnsHostName, or Name, is retained as target metadata. Rows
        with an empty or invalid computer name and duplicate rows remain
        reportable. RowNumber is the file line on which the row starts. Import-Csv
        skips lines that are completely blank and, in a one-column file, lines
        that hold only an empty quoted value (""); such lines produce no target.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [ValidateNotNullOrEmpty()][string]$ComputerNameColumn = 'ComputerName',
        [switch]$AllowIPAddress,
        [switch]$KeepDuplicates,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Target CSV file was not found: $Path"
    }
    $resolvedPath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    $rows = @(Import-Csv -LiteralPath $resolvedPath -ErrorAction Stop)
    if ($rows.Count -gt $MaximumTargets) {
        throw "Target CSV contains $($rows.Count) rows, exceeding the maximum of $MaximumTargets."
    }
    if ($rows.Count -eq 0) {
        return
    }
    if ($null -eq $rows[0].PSObject.Properties[$ComputerNameColumn]) {
        throw "Target CSV does not contain the required '$ComputerNameColumn' column."
    }

    # Source lines are informational. If the file cannot be scanned, or the scan does not find
    # one line per imported row, the rows keep the record position plus one.
    $rowNumbers = $null
    try {
        $rowNumbers = @(Get-KNATCsvRecordLineNumber -LiteralPath $resolvedPath)
    }
    catch {
        $rowNumbers = $null
    }

    return Resolve-KNATTargetCollection `
        -InputObjects $rows `
        -InputSource 'Csv' `
        -InputPath $resolvedPath `
        -AllowIPAddress:$AllowIPAddress `
        -KeepDuplicates:$KeepDuplicates `
        -MaximumTargets $MaximumTargets `
        -IdentityProperty $ComputerNameColumn `
        -RowNumbers $rowNumbers
}
