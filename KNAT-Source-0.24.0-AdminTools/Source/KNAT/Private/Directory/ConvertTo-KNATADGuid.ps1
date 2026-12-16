function ConvertTo-KNATADGuid {
    [CmdletBinding()]
    param ([AllowNull()][object]$Value)

    if ($null -eq $Value) { return $null }
    if ($Value -is [guid]) { return [guid]$Value }

    $binaryValue = $null
    if ($Value -is [byte[]]) {
        $binaryValue = [byte[]]$Value
    }
    elseif ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string]) {
        $items = @($Value)
        $allBytes = ($items.Count -eq 16)
        if ($allBytes) {
            foreach ($item in $items) {
                try { $number = [int64]$item } catch { $allBytes = $false; break }
                if ($number -lt 0 -or $number -gt 255) { $allBytes = $false; break }
            }
        }
        if ($allBytes) { $binaryValue = [byte[]]$items }
    }

    if ($null -ne $binaryValue -and $binaryValue.Length -eq 16) {
        try { return New-Object guid -ArgumentList (, $binaryValue) } catch { return $null }
    }

    $parsed = [guid]::Empty
    if ([guid]::TryParse([string]$Value, [ref]$parsed)) { return $parsed }
    return $null
}
