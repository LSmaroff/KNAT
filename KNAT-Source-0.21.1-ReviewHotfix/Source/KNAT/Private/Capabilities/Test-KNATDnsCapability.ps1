function Test-KNATDnsCapability {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(100, 60000)][int]$TimeoutMilliseconds = 10000
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $task = [Net.Dns]::GetHostAddressesAsync([string]$Target.ComputerName)
        if (-not $task.Wait($TimeoutMilliseconds)) {
            return New-KNATCapabilityResult -Name 'Dns' -State 'TimedOut' -Reason 'DNS resolution timed out.' -DurationMs $stopwatch.ElapsedMilliseconds
        }
        $addresses = @($task.Result)
        $evidence = [pscustomobject]@{
            Addresses = @($addresses | ForEach-Object { $_.IPAddressToString })
        }
        return New-KNATCapabilityResult -Name 'Dns' -State 'Available' -Evidence $evidence -DurationMs $stopwatch.ElapsedMilliseconds
    }
    catch {
        # Task.Wait wraps the resolver error in an AggregateException, and Windows PowerShell 5.1
        # does not show the inner message. Report the underlying cause instead.
        $baseException = $_.Exception.GetBaseException()
        $reason = [string]$baseException.Message
        if ([string]::IsNullOrWhiteSpace($reason)) {
            $reason = [string]$_.Exception.Message
        }
        $technicalMessage = [string]$_
        if (-not $technicalMessage.Contains($reason)) {
            $technicalMessage = '{0} ({1})' -f $technicalMessage, $reason
        }
        $code = if ($baseException -is [System.Net.Sockets.SocketException]) { [string]$baseException.SocketErrorCode } else { [string]$baseException.HResult }
        $errorRecord = New-KNATErrorRecord `
            -Category 'NameResolution' `
            -Summary $reason `
            -Code $code `
            -TechnicalMessage $technicalMessage `
            -ExceptionType $baseException.GetType().FullName `
            -FullyQualifiedErrorId ([string]$_.FullyQualifiedErrorId) `
            -Target $Target.ComputerName `
            -Provider 'System.Net.Dns'
        return New-KNATCapabilityResult -Name 'Dns' -State 'Unavailable' -Reason $reason -Error $errorRecord -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
    }
}
