function Get-KNATRemoteRegistryValue {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SubKey,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ValueName,
        [ValidateSet('String', 'DWord')][string]$ValueType = 'String'
    )

    $method = if ($ValueType -eq 'DWord') { 'GetDWORDValue' } else { 'GetStringValue' }
    $response = Invoke-KNATCimRegistryMethod -Context $Context -MethodName $method `
        -SubKey $SubKey -ValueName $ValueName
    $returnValue = [uint32]$response.ReturnValue
    # StdRegProv: 1 = value not found, 2 = key not found, 2147749893 = WBEM_E_TYPE_MISMATCH
    # (the value exists with another registry type). None of them is a failed read.
    if ($returnValue -eq 1 -or $returnValue -eq 2 -or $returnValue -eq 2147749893) { return $null }
    if ($returnValue -ne 0) {
        throw "Registry $method returned $returnValue for $SubKey\$ValueName."
    }
    if ($ValueType -eq 'DWord') { return [uint32]$response.uValue }
    return [string]$response.sValue
}
