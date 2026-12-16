function Wait-KNATEndpointServiceState {
    <#
    .SYNOPSIS
        Waits until a service on an endpoint reaches a state.

    .DESCRIPTION
        Polls Win32_Service with read-only queries until the service reports the wanted state
        or the wait time is used up. Never changes the service. Returns Reached, the last
        state that was read, and the time waited.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ServiceName,
        [ValidateSet('Stopped', 'Running')][string]$State = 'Stopped',
        [ValidateRange(0, 86400)][int]$TimeoutSeconds = 60,
        [ValidateRange(50, 10000)][int]$PollMilliseconds = 500
    )

    $clock = [Diagnostics.Stopwatch]::StartNew()
    $filter = 'Name = {0}' -f (ConvertTo-KNATWqlStringLiteral -Value $ServiceName)
    $lastState = $null
    $failure = $null
    $reached = $false
    while ($true) {
        try {
            $service = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Service' -Filter $filter -Property @('Name', 'State') |
                Select-Object -First 1
            $lastState = if ($null -eq $service) { $null } else { [string]$service.State }
        }
        catch {
            $failure = [string]$_.Exception.Message
            break
        }
        if ($lastState -eq $State) { $reached = $true; break }
        if ($clock.Elapsed.TotalSeconds -ge $TimeoutSeconds) { break }
        Start-Sleep -Milliseconds $PollMilliseconds
    }
    $clock.Stop()

    return [pscustomobject]@{
        Reached        = $reached
        State          = $lastState
        WaitedSeconds  = [int][Math]::Round($clock.Elapsed.TotalSeconds)
        Failure        = $failure
    }
}
