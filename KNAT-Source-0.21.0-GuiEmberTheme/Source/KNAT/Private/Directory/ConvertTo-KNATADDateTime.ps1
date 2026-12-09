function ConvertTo-KNATADDateTime {
    [CmdletBinding()]
    param ([AllowNull()][object]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return [datetime]$Value }
    $fileTime = [int64]0
    if ([int64]::TryParse([string]$Value, [ref]$fileTime) -and $fileTime -gt 0 -and $fileTime -ne [int64]::MaxValue) {
        try { return [datetime]::FromFileTimeUtc($fileTime) } catch { return $null }
    }
    try { return [datetime]$Value } catch { return $null }
}
