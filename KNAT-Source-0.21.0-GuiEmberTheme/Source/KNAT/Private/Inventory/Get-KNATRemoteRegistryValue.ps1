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
    if ([uint32]$response.ReturnValue -eq 2) { return $null }
    if ([uint32]$response.ReturnValue -ne 0) {
        throw "Registry $method returned $($response.ReturnValue) for $SubKey\\$ValueName."
    }
    if ($ValueType -eq 'DWord') { return [uint32]$response.uValue }
    return [string]$response.sValue
}
