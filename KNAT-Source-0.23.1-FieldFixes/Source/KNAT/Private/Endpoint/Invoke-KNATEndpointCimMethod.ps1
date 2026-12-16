function Invoke-KNATEndpointCimMethod {
    <#
    .SYNOPSIS
        Runs one state-changing CIM method on an endpoint.

    .DESCRIPTION
        The only function that calls Invoke-CimMethod for an endpoint action. Every restart,
        shutdown, logoff, service control, process end, print-queue clear, policy refresh, and
        ConfigMgr trigger goes through it, over the transport of the CIM query context (local
        CIM, or the WS-Management session of a remote computer). Unit tests replace this
        function, so no test can change a computer.

        With -InputObject the method runs on that instance. With -Filter it runs on every
        instance of the class that matches the WQL filter. With neither it runs as a static
        method of the class. The method's result object (or objects) is returned unchanged.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context,
        [ValidateNotNullOrEmpty()][string]$Namespace = 'root/cimv2',
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ClassName,
        [AllowNull()][string]$Filter,
        [AllowNull()][object]$InputObject,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$MethodName,
        [AllowNull()][System.Collections.IDictionary]$Arguments
    )

    if ($Context.PSObject.TypeNames -notcontains 'KNAT.CimQueryContext' -or $Context.IsDisposed) {
        throw 'A live KNAT.CimQueryContext is required.'
    }
    if ($ClassName -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
        throw "CIM class name '$ClassName' is not valid."
    }

    $parameters = @{
        MethodName  = $MethodName
        ErrorAction = 'Stop'
    }
    if ($null -ne $InputObject) {
        $parameters.InputObject = $InputObject
    }
    elseif (-not [string]::IsNullOrWhiteSpace($Filter)) {
        $parameters.Namespace = $Namespace
        $parameters.Query = 'SELECT * FROM {0} WHERE {1}' -f $ClassName, $Filter
    }
    else {
        $parameters.Namespace = $Namespace
        $parameters.ClassName = $ClassName
    }
    if ($null -ne $Arguments -and $Arguments.Count -gt 0) { $parameters.Arguments = $Arguments }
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
