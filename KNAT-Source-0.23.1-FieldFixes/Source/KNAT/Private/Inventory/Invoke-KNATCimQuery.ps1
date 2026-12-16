function Invoke-KNATCimQuery {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ClassName,
        [ValidateNotNullOrEmpty()][string]$Namespace = 'root/cimv2',
        [AllowEmptyCollection()][string[]]$Property = @(),
        [AllowNull()][string]$Filter
    )

    if ($Context.PSObject.TypeNames -notcontains 'KNAT.CimQueryContext' -or $Context.IsDisposed) {
        throw 'A live KNAT.CimQueryContext is required.'
    }

    $parameters = @{
        ClassName   = $ClassName
        Namespace   = $Namespace
        ErrorAction = 'Stop'
    }
    if ($Property.Count -gt 0) { $parameters.Property = $Property }
    if (-not [string]::IsNullOrWhiteSpace($Filter)) { $parameters.Filter = $Filter }
    if ($null -ne $Context.CimSession) { $parameters.CimSession = $Context.CimSession }
    $operationTimeout = Get-KNATCimOperationTimeout -Context $Context
    if ($null -ne $operationTimeout) { $parameters.OperationTimeoutSec = $operationTimeout }
    try {
        return Get-CimInstance @parameters
    }
    catch {
        $timeoutException = ConvertTo-KNATCimTimeoutException -ErrorRecord $_ -Context $Context
        if ($null -ne $timeoutException) { throw $timeoutException }
        throw
    }
}
