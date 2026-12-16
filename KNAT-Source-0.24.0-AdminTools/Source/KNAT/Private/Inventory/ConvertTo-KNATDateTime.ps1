function ConvertTo-KNATDateTime {
    [CmdletBinding()]
    param ([AllowNull()][object]$Value)

    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) { return $null }
    if ($Value -is [datetime]) { return [datetime]$Value }
    try { return [datetime]$Value } catch { return $null }
}
