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
        $errorRecord = New-KNATErrorRecord -InputErrorRecord $_ -Category 'NameResolution' -Target $Target.ComputerName -Provider 'System.Net.Dns'
        return New-KNATCapabilityResult -Name 'Dns' -State 'Unavailable' -Reason $_.Exception.Message -Error $errorRecord -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
    }
}
