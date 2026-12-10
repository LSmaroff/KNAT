function Get-KNATCimRegistryMultiStringValue {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SubKey,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ValueName
    )

    $response = Invoke-KNATCimRegistryMethod -Context $Context `
        -MethodName 'GetMultiStringValue' -SubKey $SubKey -ValueName $ValueName
    if ([uint32]$response.ReturnValue -eq 2) { return @() }
    if ([uint32]$response.ReturnValue -ne 0) {
        throw "Registry GetMultiStringValue returned $($response.ReturnValue) for $SubKey\\$ValueName."
    }
    return @($response.sValue)
}
