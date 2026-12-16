function Invoke-KNATCimReadMethod {
    <#
    .SYNOPSIS
        Runs one read-only CIM method on an instance that a KNAT CIM query returned.

    .DESCRIPTION
        Used where reading a value needs a method call, such as the BitLocker recovery
        password. The instance carries its own CIM session. The time left in the context's
        budget is passed as the operation timeout. Unit tests replace this function.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][object]$InputObject,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$MethodName,
        [AllowNull()][System.Collections.IDictionary]$Arguments
    )

    if ($Context.PSObject.TypeNames -notcontains 'KNAT.CimQueryContext' -or $Context.IsDisposed) {
        throw 'A live KNAT.CimQueryContext is required.'
    }
    $parameters = @{ InputObject = $InputObject; MethodName = $MethodName; ErrorAction = 'Stop' }
    if ($null -ne $Arguments) { $parameters.Arguments = $Arguments }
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
