function Get-KNATADAccountState {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([AllowNull()][object]$UserAccountControl)

    $uac = [int64]0
    $hasValue = [int64]::TryParse([string]$UserAccountControl, [ref]$uac)
    return [pscustomobject]@{
        UserAccountControl = if ($hasValue) { $uac } else { $null }
        Enabled             = if ($hasValue) { (($uac -band 2) -eq 0) } else { $null }
        PasswordNeverExpires = if ($hasValue) { (($uac -band 65536) -ne 0) } else { $null }
        SmartCardRequired   = if ($hasValue) { (($uac -band 262144) -ne 0) } else { $null }
    }
}
