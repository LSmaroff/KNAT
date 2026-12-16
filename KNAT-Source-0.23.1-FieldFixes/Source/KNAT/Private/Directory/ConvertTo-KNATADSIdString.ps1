function ConvertTo-KNATADSIdString {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][object]$Value
    )

    if ($Value -is [System.Security.Principal.SecurityIdentifier]) {
        return $Value.Value
    }
    if ($Value -is [string]) {
        $text = $Value.Trim()
        if ($text -notmatch '^S-\d+-\d+(?:-\d+)+$') {
            throw "Invalid security identifier string: $text"
        }
        return $text
    }

    $bytes = $null
    if ($Value -is [byte[]]) {
        $bytes = [byte[]]$Value
    }
    elseif ($Value -is [System.Collections.IEnumerable]) {
        $items = @($Value)
        if ($items.Count -eq 1 -and $items[0] -is [byte[]]) {
            $bytes = [byte[]]$items[0]
        }
        else {
            $validBytes = ($items.Count -gt 0)
            foreach ($item in $items) {
                if ($item -isnot [byte] -and $item -isnot [sbyte] -and
                    $item -isnot [int16] -and $item -isnot [int32] -and
                    $item -isnot [uint16] -and $item -isnot [uint32]) {
                    $validBytes = $false
                    break
                }
                $number = [int64]$item
                if ($number -lt 0 -or $number -gt 255) {
                    $validBytes = $false
                    break
                }
            }
            if ($validBytes) { $bytes = [byte[]]$items }
        }
    }
    if ($null -eq $bytes) { throw 'The objectSid value is not a supported SID representation.' }
    if ($bytes.Length -lt 8) { throw 'The binary objectSid value is too short.' }

    $subAuthorityCount = [int]$bytes[1]
    $expectedLength = 8 + (4 * $subAuthorityCount)
    if ($bytes.Length -lt $expectedLength) { throw 'The binary objectSid value is incomplete.' }

    [uint64]$identifierAuthority = 0
    for ($index = 2; $index -lt 8; $index++) {
        $identifierAuthority = ($identifierAuthority * 256) + [uint64]$bytes[$index]
    }

    $parts = New-Object System.Collections.Generic.List[string]
    $parts.Add('S')
    $parts.Add(([string][int]$bytes[0]))
    $parts.Add(([string]$identifierAuthority))
    for ($index = 0; $index -lt $subAuthorityCount; $index++) {
        $offset = 8 + (4 * $index)
        [uint64]$subAuthority = [uint64]$bytes[$offset] +
            ([uint64]$bytes[$offset + 1] * 256) +
            ([uint64]$bytes[$offset + 2] * 65536) +
            ([uint64]$bytes[$offset + 3] * 16777216)
        $parts.Add(([string]$subAuthority))
    }
    return ($parts -join '-')
}
