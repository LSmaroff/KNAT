function Get-KNATCimRegistryValue {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SubKey,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ValueName,
        [ValidateSet('String', 'DWord')][string]$ValueType = 'String'
    )

    if ($Context.PSObject.TypeNames -notcontains 'KNAT.CimQueryContext' -or $Context.IsDisposed) {
        throw 'A live KNAT.CimQueryContext is required.'
    }

    $methodName = if ($ValueType -eq 'DWord') { 'GetDWORDValue' } else { 'GetStringValue' }
    $parameters = @{
        Namespace   = 'root/default'
        ClassName   = 'StdRegProv'
        MethodName  = $methodName
        Arguments   = @{
            hDefKey     = [uint32]2147483650
            sSubKeyName = $SubKey
            sValueName  = $ValueName
        }
        ErrorAction = 'Stop'
    }
    if ($null -ne $Context.CimSession) { $parameters.CimSession = $Context.CimSession }
    $operationTimeout = Get-KNATCimOperationTimeout -Context $Context
    if ($null -ne $operationTimeout) { $parameters.OperationTimeoutSec = $operationTimeout }
    try {
        $response = Invoke-CimMethod @parameters
    }
    catch {
        $timeoutException = ConvertTo-KNATCimTimeoutException -ErrorRecord $_ -Context $Context
        if ($null -ne $timeoutException) { throw $timeoutException }
        throw
    }
    if ([uint32]$response.ReturnValue -ne 0) { return $null }
    if ($ValueType -eq 'DWord') { return [uint32]$response.uValue }
    return [string]$response.sValue
}
