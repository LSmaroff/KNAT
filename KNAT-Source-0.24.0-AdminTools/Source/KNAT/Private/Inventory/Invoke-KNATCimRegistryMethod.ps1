function Invoke-KNATCimRegistryMethod {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateSet('EnumKey', 'GetStringValue', 'GetDWORDValue', 'GetMultiStringValue')][string]$MethodName,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SubKey,
        [AllowNull()][string]$ValueName
    )

    if ($Context.PSObject.TypeNames -notcontains 'KNAT.CimQueryContext' -or $Context.IsDisposed) {
        throw 'A live KNAT.CimQueryContext is required.'
    }

    $arguments = @{
        hDefKey     = [uint32]2147483650
        sSubKeyName = $SubKey
    }
    if ($MethodName -ne 'EnumKey') {
        if ([string]::IsNullOrWhiteSpace($ValueName)) {
            throw "ValueName is required for registry method $MethodName."
        }
        $arguments.sValueName = $ValueName
    }

    $parameters = @{
        Namespace   = 'root/default'
        ClassName   = 'StdRegProv'
        MethodName  = $MethodName
        Arguments   = $arguments
        ErrorAction = 'Stop'
    }
    if ($null -ne $Context.CimSession) { $parameters.CimSession = $Context.CimSession }
    $operationTimeout = Get-KNATCimOperationTimeout -Context $Context
    if ($null -ne $operationTimeout) { $parameters.OperationTimeoutSec = $operationTimeout }
    try {
        return Invoke-CimMethod @parameters
    }
    catch {
        $timeoutException = ConvertTo-KNATCimTimeoutException -ErrorRecord $_ -Context $Context
        if ($null -ne $timeoutException) { throw $timeoutException }
        throw
    }
}
