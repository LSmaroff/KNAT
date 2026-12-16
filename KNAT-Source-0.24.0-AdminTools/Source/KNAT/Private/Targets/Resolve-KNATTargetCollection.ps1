function Resolve-KNATTargetCollection {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$InputObjects,
        [string]$InputSource = 'Direct',
        [AllowNull()][string]$InputPath,
        [switch]$AllowIPAddress,
        [switch]$KeepDuplicates,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [AllowNull()][string]$IdentityProperty,
        [AllowNull()][int[]]$RowNumbers
    )

    if ($InputObjects.Count -gt $MaximumTargets) {
        throw "Target count $($InputObjects.Count) exceeds the configured maximum of $MaximumTargets."
    }

    # RowNumbers holds the source line of each CSV record. Without one number per record, a CSV
    # record keeps the record position plus one (the header is row 1).
    $useRowNumbers = ($InputSource -eq 'Csv' -and $null -ne $RowNumbers -and
        $RowNumbers.Count -eq $InputObjects.Count)
    $seen = @{}
    $results = New-Object System.Collections.Generic.List[object]
    for ($index = 0; $index -lt $InputObjects.Count; $index++) {
        $item = $InputObjects[$index]
        $rowNumber = $null
        if ($useRowNumbers) {
            $rowNumber = $RowNumbers[$index]
        }
        elseif ($InputSource -eq 'Csv') {
            $rowNumber = $index + 2
        }
        $targetInput = Get-KNATTargetInput `
            -InputObject $item `
            -InputIndex ($index + 1) `
            -InputSource $InputSource `
            -InputPath $InputPath `
            -RowNumber $rowNumber `
            -IdentityProperty $IdentityProperty
        $target = ConvertTo-KNATTarget -TargetInput $targetInput -AllowIPAddress:$AllowIPAddress

        if ($target.ValidationStatus -eq 'Valid') {
            $key = [string]$target.CanonicalName
            if ($seen.ContainsKey($key)) {
                $target.IsDuplicate = $true
                $target.DuplicateOfIndex = [int]$seen[$key]
                if (-not $KeepDuplicates) {
                    $target.EligibleForExecution = $false
                }
            }
            else {
                $seen[$key] = $target.InputIndex
            }
        }
        $results.Add($target)
    }
    return $results.ToArray()
}
