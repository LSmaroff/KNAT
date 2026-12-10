function Get-KNATADFirstAttribute {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$InputObject,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Name
    )

    $value = $null
    $found = $false
    if ($InputObject -is [System.Collections.IDictionary]) {
        foreach ($key in $InputObject.Keys) {
            if ([string]::Equals([string]$key, $Name, [StringComparison]::OrdinalIgnoreCase)) {
                $value = $InputObject[$key]
                $found = $true
                break
            }
        }
    }
    else {
        foreach ($property in $InputObject.PSObject.Properties) {
            if ([string]::Equals($property.Name, $Name, [StringComparison]::OrdinalIgnoreCase)) {
                $value = $property.Value
                $found = $true
                break
            }
        }
    }

    if (-not $found -or $null -eq $value) { return $null }
    if ($value -is [byte[]]) {
        Write-Output -NoEnumerate $value
        return
    }
    if ($value -is [string] -or $value -isnot [System.Collections.IEnumerable]) {
        return $value
    }

    $items = @($value)
    if ($items.Count -eq 0) { return $null }

    if ([string]::Equals($Name, 'objectGUID', [StringComparison]::OrdinalIgnoreCase)) {
        if ($items.Count -eq 1 -and $items[0] -is [byte[]]) {
            Write-Output -NoEnumerate ([byte[]]$items[0])
            return
        }

        $allBytes = ($items.Count -eq 16)
        if ($allBytes) {
            foreach ($item in $items) {
                if ($item -isnot [byte] -and $item -isnot [sbyte] -and
                    $item -isnot [int16] -and $item -isnot [int32] -and
                    $item -isnot [uint16] -and $item -isnot [uint32]) {
                    $allBytes = $false
                    break
                }
                $number = [int64]$item
                if ($number -lt 0 -or $number -gt 255) {
                    $allBytes = $false
                    break
                }
            }
        }
        if ($allBytes) {
            $binaryGuid = [byte[]]$items
            Write-Output -NoEnumerate $binaryGuid
            return
        }
    }

    $first = $items[0]
    if ($first -is [byte[]]) {
        Write-Output -NoEnumerate ([byte[]]$first)
        return
    }
    return $first
}
