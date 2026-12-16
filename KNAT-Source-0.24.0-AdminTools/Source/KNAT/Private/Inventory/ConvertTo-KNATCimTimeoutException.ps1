function ConvertTo-KNATCimTimeoutException {
    [CmdletBinding()]
    [OutputType([System.TimeoutException])]
    param (
        [Parameter(Mandatory)][System.Management.Automation.ErrorRecord]$ErrorRecord,
        [AllowNull()][object]$Context
    )

    # WMI reports an expired OperationTimeoutSec as WBEM_S_TIMEDOUT (HRESULT 0x40004). Return a
    # TimeoutException for that error so the failure is classified as a timeout; otherwise $null.
    $exception = $ErrorRecord.Exception
    if ($null -eq $exception -or $exception.GetType().FullName -ne 'Microsoft.Management.Infrastructure.CimException') {
        return $null
    }
    if ([string]$ErrorRecord.FullyQualifiedErrorId -notmatch '^HRESULT 0x40004(,|$)') {
        return $null
    }

    $computerName = 'the target'
    if ($null -ne $Context) {
        $computerProperty = $Context.PSObject.Properties['ComputerName']
        if ($null -ne $computerProperty -and -not [string]::IsNullOrWhiteSpace([string]$computerProperty.Value)) {
            $computerName = [string]$computerProperty.Value
        }
    }
    $message = 'The CIM operation on {0} timed out (WBEM_S_TIMEDOUT). {1}' -f $computerName, ([string]$exception.Message).Trim()
    return (New-Object System.TimeoutException -ArgumentList @($message.Trim(), $exception))
}
