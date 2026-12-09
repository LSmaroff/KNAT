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
        $errorRecord = New-KNATErrorRecord -InputErrorRecord $_ -Category 'Connectivity' -Target $Target.ComputerName -Provider 'ICMP'
        return New-KNATCapabilityResult -Name 'Icmp' -State 'Unavailable' -Reason $_.Exception.Message -Error $errorRecord -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $ping.Dispose()
        $stopwatch.Stop()
    }
}
