function ConvertTo-KNATGuiFriendlyValue {
    <#
    .SYNOPSIS
        Formats one value for reading in the results table and details cards.
    .DESCRIPTION
        Sizes in properties named ...Bytes, ...KB, or ...MB become "15.8 GB", "512 MB", or
        "40 KB". Numbers in properties named ...Percent become "30.2%". Dates become local "yyyy-MM-dd HH:mm" (with seconds for event times).
        True and False become Yes and No. A time span becomes "3 d 4 h 12 min". Other values
        are returned unchanged. Only the display changes: JSON, Copy, and Export keep the
        original values.
    #>
    [CmdletBinding()]
    param (
        [AllowNull()][string]$Name,
        [AllowNull()][object]$Value
    )
    if ($null -eq $Value) { return $null }
    $isNumber = ($Value -is [int] -or $Value -is [long] -or $Value -is [uint32] -or $Value -is [uint64] -or $Value -is [double] -or $Value -is [decimal] -or $Value -is [int16] -or $Value -is [uint16] -or $Value -is [single])
    if ($isNumber -and -not [string]::IsNullOrEmpty($Name)) {
        $multiplier = 0
        if ($Name -cmatch 'Bytes$') { $multiplier = 1 }
        elseif ($Name -cmatch 'KB$') { $multiplier = 1024 }
        elseif ($Name -cmatch 'MB$') { $multiplier = 1048576 }
        if ($multiplier -gt 0) {
            $bytes = [double]$Value * $multiplier
            $culture = [Globalization.CultureInfo]::InvariantCulture
            if ($bytes -ge 1TB) { return ('{0} TB' -f ([math]::Round($bytes / 1TB, 2)).ToString($culture)) }
            if ($bytes -ge 1GB) { return ('{0} GB' -f ([math]::Round($bytes / 1GB, 1)).ToString($culture)) }
            if ($bytes -ge 1MB) { return ('{0} MB' -f ([math]::Round($bytes / 1MB, 0)).ToString($culture)) }
            if ($bytes -ge 1KB) { return ('{0} KB' -f ([math]::Round($bytes / 1KB, 0)).ToString($culture)) }
            return ('{0} bytes' -f [int64]$bytes)
        }
        if ($Name -cmatch 'Percent$') {
            return ('{0}%' -f ([math]::Round([double]$Value, 1)).ToString([Globalization.CultureInfo]::InvariantCulture))
        }
    }
    $withSeconds = (-not [string]::IsNullOrEmpty($Name) -and $Name -match '(?i)TimeCreated|Timestamp|EventTime|^Time$')
    $dateFormat = if ($withSeconds) { 'yyyy-MM-dd HH:mm:ss' } else { 'yyyy-MM-dd HH:mm' }
    if ($Value -is [datetimeoffset]) { return $Value.LocalDateTime.ToString($dateFormat, [Globalization.CultureInfo]::InvariantCulture) }
    if ($Value -is [datetime]) {
        $local = if ($Value.Kind -eq [DateTimeKind]::Utc) { $Value.ToLocalTime() } else { $Value }
        return $local.ToString($dateFormat, [Globalization.CultureInfo]::InvariantCulture)
    }
    if ($Value -is [bool]) { if ($Value) { return 'Yes' } else { return 'No' } }
    if ($Value -is [timespan]) {
        $span = [timespan]$Value
        $parts = New-Object 'System.Collections.Generic.List[string]'
        if ($span.Days -gt 0) { $parts.Add(('{0} d' -f $span.Days)) }
        if ($span.Hours -gt 0) { $parts.Add(('{0} h' -f $span.Hours)) }
        if ($span.Minutes -gt 0 -or $parts.Count -eq 0) { $parts.Add(('{0} min' -f $span.Minutes)) }
        return ($parts -join ' ')
    }
    return $Value
}
