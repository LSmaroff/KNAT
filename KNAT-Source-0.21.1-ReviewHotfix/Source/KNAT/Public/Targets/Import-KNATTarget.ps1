function Import-KNATTarget {
    <#
    .SYNOPSIS
        Imports KNAT targets from a CSV file.

    .DESCRIPTION
        Imports a bounded CSV containing a ComputerName column and converts each
        row into a KNAT.Target record. Additional columns are retained as target
        metadata. Blank, invalid, and duplicate rows remain reportable.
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

    $normalizedRows = foreach ($row in $rows) {
        $copy = [ordered]@{ ComputerName = $row.$ComputerNameColumn }
        foreach ($property in $row.PSObject.Properties) {
            if ($property.Name -ne $ComputerNameColumn) {
                $copy[$property.Name] = $property.Value
            }
        }
        [pscustomobject]$copy
    }

    return Resolve-KNATTargetCollection `
        -InputObjects @($normalizedRows) `
        -InputSource 'Csv' `
        -InputPath $resolvedPath `
        -AllowIPAddress:$AllowIPAddress `
        -KeepDuplicates:$KeepDuplicates `
        -MaximumTargets $MaximumTargets
}
