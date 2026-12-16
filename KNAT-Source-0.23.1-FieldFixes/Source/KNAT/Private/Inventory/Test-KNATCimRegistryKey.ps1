function Test-KNATCimRegistryKey {
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SubKey
    )

    $separator = $SubKey.LastIndexOf('\')
    if ($separator -lt 1 -or $separator -ge ($SubKey.Length - 1)) {
        throw "Registry key must include a parent and child name: $SubKey"
    }
    $parent = $SubKey.Substring(0, $separator)
    $child = $SubKey.Substring($separator + 1)
    $response = Invoke-KNATCimRegistryMethod -Context $Context -MethodName 'EnumKey' -SubKey $parent
    if ([uint32]$response.ReturnValue -eq 2) { return $false }
    if ([uint32]$response.ReturnValue -ne 0) {
        throw "Registry EnumKey returned $($response.ReturnValue) for $parent."
    }
    return (@($response.sNames) -contains $child)
}
