function ConvertTo-KNATADDisplayValue {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Name,
        [AllowNull()][object]$Value
    )
    if ($null -eq $Value) { return $null }
    if ($Name -eq 'objectGUID') { return ConvertTo-KNATADGuid -Value $Value }
    if ($Name -in @('whenCreated','whenChanged','lastLogonTimestamp','lastLogon','badPasswordTime','pwdLastSet','lockoutTime','accountExpires')) {
        return ConvertTo-KNATADDateTime -Value $Value
    }
    if ($Value -is [byte[]]) {
        return [pscustomobject]@{ ValueType='Binary'; Length=[int]$Value.Length }
    }
    return $Value
}
