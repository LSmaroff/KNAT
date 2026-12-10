function ConvertTo-KNATADDateTime {
    [CmdletBinding()]
    param ([AllowNull()][object]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return [datetime]$Value }
    if ($Value -is [byte[]]) {
        # A raw LDAP value is UTF-8 text. [string] of a byte[] would join the byte numbers.
        try { $Value = (New-Object System.Text.UTF8Encoding($false, $true)).GetString([byte[]]$Value) } catch { return $null }
    }
    $text = ([string]$Value).Trim()
    if ($text.Length -eq 0) { return $null }
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $fileTime = [int64]0
    if ([int64]::TryParse($text, [System.Globalization.NumberStyles]::Integer, $invariant, [ref]$fileTime)) {
        # Integer AD times (lastLogonTimestamp, pwdLastSet, accountExpires, lockoutTime) are
        # FILETIMEs; 0 and Int64.MaxValue mean never or not set. Never fall through to the
        # [datetime] cast below: PowerShell would read the integer as DateTime ticks (year 1).
        if ($fileTime -le 0 -or $fileTime -eq [int64]::MaxValue) { return $null }
        try { return [datetime]::FromFileTimeUtc($fileTime) } catch { return $null }
    }
    # LDAP GeneralizedTime, which native LDAP returns for whenCreated and whenChanged
    # (AD sends YYYYMMDDHHMMSS.0Z). The result is UTC, like the FILETIME branch.
    $generalized = [datetime]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal
    $formats = [string[]]@('yyyyMMddHHmmss.FFFFFFFK', 'yyyyMMddHHmmssK')
    if ([datetime]::TryParseExact($text, $formats, $invariant, $styles, [ref]$generalized)) { return $generalized }
    try { return [datetime]$Value } catch { return $null }
}
