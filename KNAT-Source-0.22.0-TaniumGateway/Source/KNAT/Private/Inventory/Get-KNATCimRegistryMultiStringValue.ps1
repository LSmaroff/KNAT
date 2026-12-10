function Get-KNATCimRegistryMultiStringValue {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SubKey,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ValueName
    )

    $response = Invoke-KNATCimRegistryMethod -Context $Context `
        -MethodName 'GetMultiStringValue' -SubKey $SubKey -ValueName $ValueName
    $returnValue = [uint32]$response.ReturnValue
    # StdRegProv: 1 = value not found, 2 = key or value not found.
    if ($returnValue -eq 1 -or $returnValue -eq 2) { return @() }
    if ($returnValue -ne 0) {
        throw "Registry GetMultiStringValue returned $returnValue for $SubKey\$ValueName."
    }
    # A null sValue must not become a one-element array; empty strings are kept as real entries.
    return @(@($response.sValue) | Where-Object { $null -ne $_ })
}
