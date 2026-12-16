function Test-KNATIcmpCapability {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(100, 60000)][int]$TimeoutMilliseconds = 3000
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ping = New-Object Net.NetworkInformation.Ping
    try {
        $reply = $ping.Send([string]$Target.ComputerName, $TimeoutMilliseconds)
        if ($reply.Status -eq [Net.NetworkInformation.IPStatus]::Success) {
            $evidence = [pscustomobject]@{
                Address         = $reply.Address.IPAddressToString
                RoundtripTimeMs = [long]$reply.RoundtripTime
                Status          = $reply.Status.ToString()
            }
            return New-KNATCapabilityResult -Name 'Icmp' -State 'Available' -Evidence $evidence -DurationMs $stopwatch.ElapsedMilliseconds
        }
        $state = if ($reply.Status -eq [Net.NetworkInformation.IPStatus]::TimedOut) { 'TimedOut' } else { 'Unavailable' }
        return New-KNATCapabilityResult -Name 'Icmp' -State $state -Reason $reply.Status.ToString() -DurationMs $stopwatch.ElapsedMilliseconds
    }
    catch {
        # Ping.Send reports a failure as PingException 'An exception occurred during a Ping request.'
        # around the real cause (for example a name that does not resolve). Report that cause.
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
            -Category 'Connectivity' `
            -Summary $reason `
            -Code $code `
            -TechnicalMessage $technicalMessage `
            -ExceptionType $baseException.GetType().FullName `
            -FullyQualifiedErrorId ([string]$_.FullyQualifiedErrorId) `
            -Target $Target.ComputerName `
            -Provider 'ICMP'
        return New-KNATCapabilityResult -Name 'Icmp' -State 'Unavailable' -Reason $reason -Error $errorRecord -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $ping.Dispose()
        $stopwatch.Stop()
    }
}
