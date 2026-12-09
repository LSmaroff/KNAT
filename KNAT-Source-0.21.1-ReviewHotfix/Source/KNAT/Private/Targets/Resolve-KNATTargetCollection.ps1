function Resolve-KNATTargetCollection {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$InputObjects,
        [string]$InputSource = 'Direct',
        [AllowNull()][string]$InputPath,
        [switch]$AllowIPAddress,
        [switch]$KeepDuplicates,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000
    )

    if ($InputObjects.Count -gt $MaximumTargets) {
        throw "Target count $($InputObjects.Count) exceeds the configured maximum of $MaximumTargets."
    }

    $seen = @{}
    $results = New-Object System.Collections.Generic.List[object]
    for ($index = 0; $index -lt $InputObjects.Count; $index++) {
        $item = $InputObjects[$index]
        $targetInput = Get-KNATTargetInput `
            -InputObject $item `
            -InputIndex ($index + 1) `
            -InputSource $InputSource `
            -InputPath $InputPath `
            -RowNumber $(if ($InputSource -eq 'Csv') { $index + 2 } else { $null })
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
