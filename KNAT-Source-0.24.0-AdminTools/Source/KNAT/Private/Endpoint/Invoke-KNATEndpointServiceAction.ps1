function Invoke-KNATEndpointServiceAction {
    <#
    .SYNOPSIS
        Starts, stops, or restarts one Windows service on an endpoint.

    .DESCRIPTION
        Finds the service by its name or display name with a read-only query, then calls the
        Win32_Service StartService and StopService methods through Invoke-KNATEndpointCimMethod.
        A restart stops the service, waits (bounded by the timeout) until it reports Stopped,
        and starts it. A service that is already in the wanted state is left alone. Returns a
        KNAT.EndpointActionOutcome.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ServiceName,
        [Parameter(Mandatory)][ValidateSet('Start', 'Stop', 'Restart')][string]$Operation,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 120
    )

    $computer = [string]$Context.ComputerName
    $literal = ConvertTo-KNATWqlStringLiteral -Value $ServiceName
    $candidates = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Service' `
            -Filter ('Name = {0} OR DisplayName = {0}' -f $literal) `
            -Property @('Name', 'DisplayName', 'State', 'StartMode') | Where-Object { $null -ne $_ })
    if ($candidates.Count -eq 0) {
        # Name the services that look alike, so the operator can see what the computer has.
        # A read-only query; [, % and _ are literal inside the LIKE pattern.
        $similarText = ''
        try {
            $likeText = (($ServiceName -replace '\[', '[[]') -replace '%', '[%]') -replace '_', '[_]'
            $likeLiteral = ConvertTo-KNATWqlStringLiteral -Value ('%' + $likeText + '%')
            $similar = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Service' `
                    -Filter ('Name LIKE {0} OR DisplayName LIKE {0}' -f $likeLiteral) `
                    -Property @('Name', 'DisplayName') | Where-Object { $null -ne $_ } | Select-Object -First 5)
            if ($similar.Count -gt 0) {
                $similarText = ' Services with a similar name: {0}.' -f (@($similar | ForEach-Object {
                            '{0} ({1})' -f [string]$_.Name, [string]$_.DisplayName }) -join '; ')
            }
            else {
                $similarText = ' No service has a similar name either; if the program is installed, its service may hide itself from remote queries.'
            }
        }
        catch { $similarText = '' }
        return New-KNATEndpointActionOutcome -Succeeded $false -Target $ServiceName -ErrorCategory NotFound `
            -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_NOT_FOUND' `
            -Message ("No service named '{0}' was found on {1}.{2}" -f $ServiceName, $computer, $similarText)
    }
    $service = $null
    foreach ($candidate in $candidates) {
        if ([string]::Equals([string]$candidate.Name, $ServiceName, [StringComparison]::OrdinalIgnoreCase)) { $service = $candidate; break }
    }
    if ($null -eq $service) {
        if ($candidates.Count -gt 1) {
            return New-KNATEndpointActionOutcome -Succeeded $false -Target $ServiceName -ErrorCategory Validation `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_AMBIGUOUS' `
                -Message ("More than one service on {1} has the display name '{0}'. Use the service name." -f $ServiceName, $computer)
        }
        $service = $candidates[0]
    }

    $name = [string]$service.Name
    $state = [string]$service.State
    $filter = 'Name = {0}' -f (ConvertTo-KNATWqlStringLiteral -Value $name)
    $steps = New-Object System.Collections.Generic.List[object]
    $changed = $false
    $clock = [Diagnostics.Stopwatch]::StartNew()

    if ($Operation -eq 'Stop' -or $Operation -eq 'Restart') {
        if ($state -eq 'Stopped') {
            if ($Operation -eq 'Stop') {
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $false -ReturnCode 0 -Target $name `
                    -Message ("Service '{0}' on {1} was already stopped. Nothing was changed." -f $name, $computer)
            }
        }
        else {
            $stopResult = Invoke-KNATEndpointCimMethod -Context $Context -ClassName 'Win32_Service' -Filter $filter -MethodName 'StopService'
            $stopCode = Get-KNATEndpointMethodReturnCode -MethodResult $stopResult
            $stopText = ConvertTo-KNATEndpointReturnCodeText -Kind Service -ReturnCode $stopCode
            $steps.Add([pscustomobject]@{ Step = 'StopService'; ReturnCode = $stopCode; Message = $stopText })
            # Code 6 means the service stopped between the query and the request.
            if ($stopCode -ne 0 -and $stopCode -ne 6) {
                $category = if ($stopCode -eq 2) { 'Authorization' } else { 'OperationFailed' }
                return New-KNATEndpointActionOutcome -Succeeded $false -Changed $false -ReturnCode $stopCode -Target $name `
                    -ErrorCategory $category -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_STOP_FAILED' -Steps $steps.ToArray() `
                    -Message ("Service '{0}' on {1} was not stopped. {2}" -f $name, $computer, $stopText)
            }
            if ($stopCode -eq 0) { $changed = $true }

            $remainingSeconds = [int][Math]::Max(1, $TimeoutSeconds - [int]$clock.Elapsed.TotalSeconds)
            $wait = Wait-KNATEndpointServiceState -Context $Context -ServiceName $name -State Stopped -TimeoutSeconds $remainingSeconds
            if (-not $wait.Reached) {
                $stateText = if ([string]::IsNullOrWhiteSpace([string]$wait.State)) { 'unknown' } else { [string]$wait.State }
                return New-KNATEndpointActionOutcome -Succeeded $false -Changed $changed -ReturnCode $stopCode -Target $name `
                    -ErrorCategory Timeout -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_STOP_TIMEOUT' -Steps $steps.ToArray() `
                    -Message ("Service '{0}' on {1} accepted the stop request but did not report Stopped within {2} seconds (last state: {3}).{4}" -f $name, $computer, $remainingSeconds, $stateText, $(if ($Operation -eq 'Restart') { ' It was not started again.' } else { '' }))
            }
            if ($Operation -eq 'Stop') {
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $changed -ReturnCode 0 -Target $name -Steps $steps.ToArray() `
                    -Message ("Service '{0}' on {1} was stopped." -f $name, $computer)
            }
        }
    }

    if ($Operation -eq 'Start' -and $state -eq 'Running') {
        return New-KNATEndpointActionOutcome -Succeeded $true -Changed $false -ReturnCode 0 -Target $name `
            -Message ("Service '{0}' on {1} was already running. Nothing was changed." -f $name, $computer)
    }

    $startResult = Invoke-KNATEndpointCimMethod -Context $Context -ClassName 'Win32_Service' -Filter $filter -MethodName 'StartService'
    $startCode = Get-KNATEndpointMethodReturnCode -MethodResult $startResult
    $startText = ConvertTo-KNATEndpointReturnCodeText -Kind Service -ReturnCode $startCode
    $steps.Add([pscustomobject]@{ Step = 'StartService'; ReturnCode = $startCode; Message = $startText })
    if ($startCode -eq 10) {
        return New-KNATEndpointActionOutcome -Succeeded $true -Changed $changed -ReturnCode $startCode -Target $name -Steps $steps.ToArray() `
            -Message ("Service '{0}' on {1} is running. {2}" -f $name, $computer, $startText)
    }
    if ($startCode -ne 0) {
        $category = if ($startCode -eq 2) { 'Authorization' } else { 'OperationFailed' }
        $stoppedNote = if ($changed) { ' The service was stopped and is not running.' } else { '' }
        return New-KNATEndpointActionOutcome -Succeeded $false -Changed $changed -ReturnCode $startCode -Target $name `
            -ErrorCategory $category -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_START_FAILED' -Steps $steps.ToArray() `
            -Message ("Service '{0}' on {1} was not started. {2}{3}" -f $name, $computer, $startText, $stoppedNote)
    }
    $changed = $true

    # The start request returns before the service has finished starting. Read the state for
    # a short time so a service that stops again at once is not reported as running.
    $verifySeconds = [int][Math]::Max(1, [Math]::Min(15, $TimeoutSeconds - [int]$clock.Elapsed.TotalSeconds))
    $verify = Wait-KNATEndpointServiceState -Context $Context -ServiceName $name -State Running -TimeoutSeconds $verifySeconds
    $verb = if ($Operation -eq 'Restart') { 'restarted' } else { 'started' }
    if ($verify.Reached) {
        return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target $name -Steps $steps.ToArray() `
            -Message ("Service '{0}' on {1} was {2} and is running." -f $name, $computer, $verb)
    }
    if ([string]$verify.State -eq 'Stopped') {
        return New-KNATEndpointActionOutcome -Succeeded $false -Changed $true -ReturnCode 0 -Target $name `
            -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_NOT_RUNNING' -Steps $steps.ToArray() `
            -Message ("Service '{0}' on {1} accepted the start request but stopped again. Check the System event log on the computer." -f $name, $computer)
    }
    $lastState = if ([string]::IsNullOrWhiteSpace([string]$verify.State)) { 'not confirmed' } else { [string]$verify.State }
    return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target $name -Steps $steps.ToArray() `
        -Message ("Service '{0}' on {1} accepted the start request. Its state after {2} seconds: {3}." -f $name, $computer, $verify.WaitedSeconds, $lastState)
}
