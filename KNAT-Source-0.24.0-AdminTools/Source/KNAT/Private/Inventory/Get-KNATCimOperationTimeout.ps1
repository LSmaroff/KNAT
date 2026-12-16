function Get-KNATCimOperationTimeout {
    [CmdletBinding()]
    [OutputType([uint32])]
    param (
        [Parameter(Mandatory)][object]$Context
    )

    # One time budget covers every CIM call made through a context, so a slow component cannot
    # use the whole worker timeout again after earlier components have used part of it. A
    # context without a clock (for example a test double) keeps the earlier behaviour: no
    # per-call timeout, so the session or provider default applies.
    $clockProperty = $Context.PSObject.Properties['Clock']
    $timeoutProperty = $Context.PSObject.Properties['TimeoutSeconds']
    if ($null -eq $clockProperty -or $null -eq $clockProperty.Value -or
        $null -eq $timeoutProperty -or $null -eq $timeoutProperty.Value) {
        return $null
    }

    $timeoutSeconds = [double]$timeoutProperty.Value
    $remainingSeconds = $timeoutSeconds - $clockProperty.Value.Elapsed.TotalSeconds
    if ($remainingSeconds -le 0) {
        $computerProperty = $Context.PSObject.Properties['ComputerName']
        $computerName = if ($null -ne $computerProperty -and -not [string]::IsNullOrWhiteSpace([string]$computerProperty.Value)) {
            [string]$computerProperty.Value
        }
        else {
            'the target'
        }
        $message = 'CIM time budget of {0} seconds for {1} was used up; the operation timed out.' -f $timeoutSeconds, $computerName
        throw (New-Object System.TimeoutException -ArgumentList $message)
    }
    return [uint32][Math]::Ceiling($remainingSeconds)
}
