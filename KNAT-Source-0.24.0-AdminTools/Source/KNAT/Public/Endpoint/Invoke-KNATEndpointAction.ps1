function Invoke-KNATEndpointAction {
    <#
    .SYNOPSIS
        Runs one quick fix on one computer: power, session, service, process, print, network, policy, ConfigMgr, or Tanium.

    .DESCRIPTION
        Changes the state of one endpoint and records the change. Every change is made with a
        CIM method over the same transport as the inventory commands (local CIM, or
        WS-Management for a remote computer). The command never uses PowerShell remoting.

        Rules, in this order:

        1. The command runs only in an elevated session of an administrative account (an
           account whose name ends with a suffix in Identity.administrativeAccountSuffixes).
           Otherwise it throws KNAT_ADMIN_ACCOUNT_REQUIRED or KNAT_ELEVATION_REQUIRED before
           anything else happens.
        2. A missing or unused parameter, a protected Windows process, and an action against
           the computer or session that KNAT itself runs in are refused with an error
           (KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED, KNAT_ENDPOINT_ACTION_PARAMETER_NOT_USED,
           KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS, KNAT_ENDPOINT_ACTION_LOCAL_REFUSED).
        3. -WhatIf returns a result with the status WhatIf. It contacts no computer and writes
           no operation record.
        4. RestartComputer, ShutDownComputer, LogOffSession, and StopProcess are disruptive.
           Without -Force the command first asks Get-KNATSignedInUser who is signed in. When
           nobody is signed in it continues without a question. When somebody is signed in,
           or when that cannot be determined, it asks for confirmation and lists each user as
           "username (DisplayName, Title) - State". LogOffSession always asks. A declined
           question returns a result with the status Cancelled and changes nothing. The other
           actions never ask.
        5. The action runs, and an operation record with the category EndpointAction is
           written under -OperationRoot. A failure on the endpoint is returned as a failed
           result, not thrown.

        The result is a KNAT target result. Its Data is a KNAT.EndpointActionResult with
        Action, ComputerName, Target, Succeeded, Changed, ReturnCode, Message, SignedInUsers,
        Disruptive, and CompletedAt. Changed is true only when the endpoint accepted a change.
        Most actions return as soon as the endpoint has accepted the request; a restart, a
        policy refresh, or a ConfigMgr cycle then continues on the endpoint.

    .PARAMETER ComputerName
        One computer. '.' is the local computer.

    .PARAMETER Action
        The action to run. Get-KNATEndpointActionDefinition (private) lists them for the GUI.

    .PARAMETER Name
        The service name or display name (StartService, StopService, RestartService), the
        image name of the processes to end (StopProcess, instead of -ProcessId), or the
        printer whose jobs are cancelled (ClearPrintQueue, optional).

    .PARAMETER SessionId
        The session to sign out (LogOffSession).

    .PARAMETER ProcessId
        The process to end (StopProcess).

    .PARAMETER Force
        Skips the signed-in check and its question for a disruptive action.

    .PARAMETER TimeoutSeconds
        The time budget for the CIM calls of the action.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,

        [Parameter(Mandatory, Position = 1)]
        [ValidateSet(
            'RestartComputer', 'ShutDownComputer', 'LogOffSession',
            'StartService', 'StopService', 'RestartService', 'StopProcess',
            'ClearPrintQueue', 'ClearDnsCache', 'UpdateGroupPolicy',
            'ConfigMgrMachinePolicy', 'ConfigMgrHardwareInventory', 'ConfigMgrSoftwareInventory',
            'ConfigMgrSoftwareUpdateScan', 'ConfigMgrSoftwareUpdateEvaluation',
            'ConfigMgrApplicationEvaluation', 'RestartTaniumClient'
        )]
        [string]$Action,

        [string]$Name,
        [ValidateRange(1, 65535)][int]$SessionId,
        [ValidateRange(0, [int]::MaxValue)][int]$ProcessId,
        [switch]$Force,
        [AllowNull()][object]$Configuration,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 120,
        [string]$OperationRoot
    )

    # 1. Gate: before any network activity or record.
    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $null = Assert-KNATAdministrativeSession -Configuration $Configuration

    # 2. Checks that need no network.
    $definition = @(Get-KNATEndpointActionDefinition -Name $Action) | Select-Object -First 1
    if ($null -eq $definition) { throw "Endpoint action '$Action' has no definition." }
    $target = @(Resolve-KNATTarget -InputObject @($ComputerName) -MaximumTargets 1)[0]
    if ($target.ValidationStatus -ne 'Valid' -or -not $target.EligibleForExecution) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name. {1}" -f $ComputerName, [string]$target.ValidationMessage).Trim())
    }
    $computer = [string]$target.ComputerName

    $hasName = -not [string]::IsNullOrWhiteSpace($Name)
    $hasSessionId = $PSBoundParameters.ContainsKey('SessionId')
    $hasProcessId = $PSBoundParameters.ContainsKey('ProcessId')
    $nameKindText = switch ([string]$definition.NameKind) {
        'Service' { 'the service name' }
        'Process' { 'the image name of the process' }
        'Printer' { 'the printer name' }
        default { 'a name' }
    }
    if ($definition.RequiresName -and -not $hasName) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED' -Category InvalidArgument `
                -TargetObject $Action -Message ("{0} needs -Name ({1})." -f $Action, $nameKindText))
    }
    if ($definition.RequiresSessionId -and -not $hasSessionId) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED' -Category InvalidArgument `
                -TargetObject $Action -Message ("{0} needs -SessionId (the session to sign out)." -f $Action))
    }
    if ($Action -eq 'StopProcess' -and $hasName -eq $hasProcessId) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED' -Category InvalidArgument `
                -TargetObject $Action -Message 'StopProcess needs either -ProcessId or -Name (the image name of the process), not both.')
    }
    if ($hasName -and -not $definition.AcceptsName) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_PARAMETER_NOT_USED' -Category InvalidArgument `
                -TargetObject $Action -Message ("{0} does not use -Name." -f $Action))
    }
    if ($hasSessionId -and -not $definition.RequiresSessionId) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_PARAMETER_NOT_USED' -Category InvalidArgument `
                -TargetObject $Action -Message ("{0} does not use -SessionId." -f $Action))
    }
    if ($hasProcessId -and -not $definition.AcceptsProcessId) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_PARAMETER_NOT_USED' -Category InvalidArgument `
                -TargetObject $Action -Message ("{0} does not use -ProcessId." -f $Action))
    }
    if ($hasName) {
        $Name = $Name.Trim()
        if ($Name.Length -gt 256 -or $Name -match '[\x00-\x1F\x7F]') {
            throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_PARAMETER_INVALID' -Category InvalidArgument `
                    -TargetObject $Action -Message '-Name must be at most 256 characters and cannot contain control characters.')
        }
    }

    if ($Action -eq 'StopProcess') {
        $protectedById = ($hasProcessId -and (Test-KNATEndpointProtectedProcess -ProcessId $ProcessId))
        $protectedByName = ($hasName -and (Test-KNATEndpointProtectedProcess -Name $Name))
        if ($protectedById -or $protectedByName) {
            $what = if ($hasProcessId) { 'Process ID {0}' -f $ProcessId } else { $Name }
            throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS' -Category InvalidOperation `
                    -TargetObject $what -Message ("{0} is a Windows system process. KNAT does not end it." -f $what))
        }
    }

    $isLocal = Test-KNATEndpointIsLocalComputer -Target $target
    if ($isLocal) {
        if ($Action -eq 'RestartComputer' -or $Action -eq 'ShutDownComputer') {
            throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED' -Category InvalidOperation `
                    -TargetObject $computer -Message ("{0} is the computer that KNAT is running on. KNAT does not restart or shut down its own computer." -f $computer))
        }
        if ($Action -eq 'LogOffSession' -and $SessionId -eq [Diagnostics.Process]::GetCurrentProcess().SessionId) {
            throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED' -Category InvalidOperation `
                    -TargetObject $computer -Message ("Session {0} is the session that KNAT is running in. KNAT does not sign out its own session." -f $SessionId))
        }
        if ($Action -eq 'StopProcess' -and $hasProcessId -and $ProcessId -eq $PID) {
            throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED' -Category InvalidOperation `
                    -TargetObject $computer -Message ("Process ID {0} is KNAT itself. KNAT does not end its own process." -f $ProcessId))
        }
    }

    $actionTarget = switch ($Action) {
        'LogOffSession' { 'Session {0}' -f $SessionId }
        'StopProcess' { if ($hasProcessId) { 'PID {0}' -f $ProcessId } else { $Name } }
        'RestartTaniumClient' { 'Tanium Client' }
        default { if ($hasName) { $Name } else { $computer } }
    }
    $actionText = if ([string]$actionTarget -eq $computer) { [string]$definition.DisplayName } else { '{0}: {1}' -f [string]$definition.DisplayName, $actionTarget }
    $operationId = [guid]::NewGuid()
    $disruptive = [bool]$definition.Disruptive
    $forced = [bool]$Force

    # 3. -WhatIf and -Confirm. Nothing has contacted the endpoint yet.
    if (-not $PSCmdlet.ShouldProcess($computer, $actionText)) {
        $isWhatIf = [bool]$WhatIfPreference
        $skippedStatus = if ($isWhatIf) { 'WhatIf' } else { 'Cancelled' }
        $skippedMessage = if ($isWhatIf) {
            'What if: {0} on {1}. Nothing was changed and the computer was not contacted.' -f $actionText, $computer
        }
        else {
            '{0} on {1} was cancelled. Nothing was changed.' -f $actionText, $computer
        }
        return New-KNATEndpointActionResult -OperationId $operationId -Target $target -Action $Action -ActionTarget $actionTarget `
            -Status $skippedStatus -Succeeded $false -Changed $false -Message $skippedMessage `
            -SignedInCheck $(if ($disruptive) { 'NotChecked' } else { 'NotRequired' }) -Disruptive $disruptive -Forced $forced
    }

    # 4. The signed-in rule for disruptive actions.
    $signedInUsers = @()
    $signedInCheck = if (-not $disruptive) { 'NotRequired' } elseif ($forced) { 'SkippedByForce' } else { 'Unknown' }
    if ($disruptive -and -not $forced) {
        $report = $null
        $checkFailure = $null
        try {
            $report = Get-KNATSignedInUser -ComputerName $computer -Configuration $Configuration `
                -TimeoutSeconds ([int][Math]::Min(60, $TimeoutSeconds))
        }
        catch {
            $checkFailure = [string]$_.Exception.Message
        }
        $checkKnown = $false
        if ($null -ne $report) {
            $signedInUsers = @($report.Sessions | Where-Object { $null -ne $_ })
            $reachable = $report.Reachable
            $checkKnown = ($reachable -is [bool] -and $reachable -and $null -ne $report.SignedInCount)
            if (-not $checkKnown -and [string]::IsNullOrWhiteSpace($checkFailure)) {
                $checkFailure = [string](@($report.Warnings) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Select-Object -First 1)
            }
        }

        $question = $null
        $consequence = switch ($Action) {
            'RestartComputer' { 'A restart closes every program at once. Unsaved work is lost.' }
            'ShutDownComputer' { 'A shutdown closes every program at once. Unsaved work is lost.' }
            'StopProcess' { 'Ending the process closes it at once. Unsaved work in it is lost.' }
            default { 'The sign-out closes every program of that session at once. Unsaved work is lost.' }
        }
        if (-not $checkKnown) {
            $signedInCheck = 'Unknown'
            $reasonText = if ([string]::IsNullOrWhiteSpace([string]$checkFailure)) { '' } else { ' ' + ([string]$checkFailure).Trim() }
            $knownLines = @($signedInUsers | ForEach-Object { '  ' + (Format-KNATSignedInUserText -User $_) })
            $question = (@(
                    ("KNAT could not find out who is signed in to {0}.{1}" -f $computer, $reasonText)
                    'Somebody may be signed in.'
                ) + $knownLines + @('', $consequence, ("{0} on {1} anyway?" -f $actionText, $computer))) -join [Environment]::NewLine
        }
        elseif ($Action -eq 'LogOffSession') {
            $sessionUser = $signedInUsers | Where-Object { $null -ne $_.SessionId -and [int]$_.SessionId -eq $SessionId } | Select-Object -First 1
            $unparsedRows = @($signedInUsers | Where-Object { $null -eq $_.SessionId })
            if ($null -eq $sessionUser -and $unparsedRows.Count -eq 0) {
                throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_ACTION_SESSION_NOT_FOUND' -Category ObjectNotFound `
                        -TargetObject $SessionId -Message ("No user is signed in to session {0} on {1}. Nothing was changed." -f $SessionId, $computer))
            }
            $signedInCheck = 'UsersSignedIn'
            $userLines = if ($null -ne $sessionUser) {
                @('  ' + (Format-KNATSignedInUserText -User $sessionUser))
            }
            else {
                @($unparsedRows | ForEach-Object { '  ' + (Format-KNATSignedInUserText -User $_) })
            }
            $question = (@(("This signs out session {0} on {1}:" -f $SessionId, $computer)) + $userLines +
                @('', $consequence, ("Sign out session {0} on {1}?" -f $SessionId, $computer))) -join [Environment]::NewLine
        }
        elseif ([int]$report.SignedInCount -gt 0) {
            $signedInCheck = 'UsersSignedIn'
            $userLines = @($signedInUsers | ForEach-Object { '  ' + (Format-KNATSignedInUserText -User $_) })
            $headline = if ([int]$report.SignedInCount -eq 1) { '1 user is signed in to {0}:' -f $computer } else { '{0} users are signed in to {1}:' -f [int]$report.SignedInCount, $computer }
            $question = (@($headline) + $userLines + @('', $consequence, ("{0} on {1}?" -f $actionText, $computer))) -join [Environment]::NewLine
        }
        else {
            $signedInCheck = 'NobodySignedIn'
        }

        if ($null -ne $question) {
            $confirmed = Request-KNATEndpointActionConfirmation -Cmdlet $PSCmdlet -Message $question -Caption ('KNAT - {0}' -f [string]$definition.DisplayName)
            if (-not $confirmed) {
                return New-KNATEndpointActionResult -OperationId $operationId -Target $target -Action $Action -ActionTarget $actionTarget `
                    -Status 'Cancelled' -Succeeded $false -Changed $false `
                    -Message ('{0} on {1} was cancelled at the confirmation question. Nothing was changed.' -f $actionText, $computer) `
                    -SignedInUsers $signedInUsers -SignedInCheck $signedInCheck -Disruptive $disruptive -Forced $forced
            }
        }
    }

    # 5. Run the action and record it.
    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists
    $startTime = [datetime]::Now
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $targetResult = $null
    $resultSaved = $false
    $finalized = $false
    $lastResultsPath = $null
    $context = $null
    $transport = if ($target.IsLocal) { 'LocalCim' } else { 'CimWSMan' }
    try {
        $initialOperation = New-KNATOperation -FunctionName 'Invoke-KNATEndpointAction' -Category 'EndpointAction' -StateChanging `
            -OperationId $operationId -StartTime $startTime -TargetCount 1 -Status Running
        $null = Save-KNATOperationRecord -Operation $initialOperation -OperationRoot $root
        # Written before the first CIM call. If the process is killed during the call, this
        # progress record is the local evidence that the action was being run.
        $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                -FunctionName 'Invoke-KNATEndpointAction' -Status Running -TotalCount 1 -CurrentTarget $computer `
                -Message ('Running {0}.' -f $actionText)) -OperationRoot $root

        $outcome = $null
        $technicalMessage = $null
        $coreStarted = $false
        try {
            $context = New-KNATCimQueryContext -Target $target -TimeoutSeconds $TimeoutSeconds
            $transport = [string]$context.Transport
            $coreStarted = $true
            $coreParameters = @{
                Context         = $context
                Action          = $Action
                Name            = if ($hasName) { $Name } else { $null }
                SessionId       = if ($hasSessionId) { $SessionId } else { $null }
                ProcessId       = if ($hasProcessId) { $ProcessId } else { $null }
                IsLocalComputer = $isLocal
                TimeoutSeconds  = $TimeoutSeconds
            }
            $outcome = Invoke-KNATEndpointActionCore @coreParameters
        }
        catch {
            $technicalMessage = [string]$_
            $failureText = ([string]$_.Exception.Message).Trim()
            $isTimeout = ($failureText -match 'timed out|timeout|within the time specified')
            $isAccessDenied = ($_.Exception -is [System.UnauthorizedAccessException] -or
                $failureText -match 'Access is denied|access denied|unauthorized')
            $exception = $_.Exception
            while (-not $isTimeout -and $null -ne $exception) {
                if ($exception -is [System.TimeoutException]) { $isTimeout = $true }
                $exception = $exception.InnerException
            }
            $category = if ($isAccessDenied) { 'Authorization' } elseif ($isTimeout) { 'Timeout' } elseif (-not $coreStarted) { 'TargetUnavailable' } else { 'OperationFailed' }
            $code = if ($isAccessDenied) { 'KNAT_ENDPOINT_ACTION_ACCESS_DENIED' } elseif ($isTimeout) { 'KNAT_ENDPOINT_ACTION_TIMEOUT' } elseif (-not $coreStarted) { 'KNAT_ENDPOINT_ACTION_UNREACHABLE' } else { 'KNAT_ENDPOINT_ACTION_FAILED' }
            $summary = if (-not $coreStarted) {
                '{0} could not be reached, so {1} was not run. {2}' -f $computer, $actionText, $failureText
            }
            else {
                '{0} on {1} stopped with an error. Check the computer before you try again. {2}' -f $actionText, $computer, $failureText
            }
            $outcome = New-KNATEndpointActionOutcome -Succeeded $false -Changed $false -Target $actionTarget `
                -ErrorCategory $category -ErrorCode $code -Message $summary
        }
        finally {
            if ($null -ne $context) {
                try { Remove-KNATCimQueryContext -Context $context } catch { $null = $_ }
            }
        }
        if ($null -eq $outcome -or $outcome.PSObject.TypeNames -notcontains 'KNAT.EndpointActionOutcome') {
            $outcome = New-KNATEndpointActionOutcome -Succeeded $false -Changed $false -Target $actionTarget `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_FAILED' -Message ('{0} on {1} returned no outcome. Check the computer.' -f $actionText, $computer)
        }
        $stopwatch.Stop()

        $errorRecord = $null
        if (-not $outcome.Succeeded) {
            $errorRecord = New-KNATErrorRecord -Category ([string]$outcome.ErrorCategory) -Code ([string]$outcome.ErrorCode) `
                -Summary ([string]$outcome.Message) -TechnicalMessage $technicalMessage -Target $computer `
                -Transport $transport -Provider 'KNAT.EndpointAction'
        }
        $resultTarget = if ([string]::IsNullOrWhiteSpace([string]$outcome.Target)) { $actionTarget } else { [string]$outcome.Target }
        $targetResult = New-KNATEndpointActionResult -OperationId $operationId -Target $target -Action $Action -ActionTarget $resultTarget `
            -Status $(if ($outcome.Succeeded) { 'Succeeded' } else { 'Failed' }) -Succeeded ([bool]$outcome.Succeeded) `
            -Changed ([bool]$outcome.Changed) -ReturnCode $outcome.ReturnCode -Message ([string]$outcome.Message) `
            -SignedInUsers $signedInUsers -SignedInCheck $signedInCheck -Disruptive $disruptive -Forced $forced `
            -Steps @($outcome.Steps) -DurationMs ([long]$stopwatch.ElapsedMilliseconds) -Transport $transport -ErrorRecord $errorRecord

        $write = Save-KNATTargetResult -TargetResult $targetResult -OperationRoot $root
        $resultSaved = $true
        $lastResultsPath = $write.ResultsPath

        $succeededCount = if ($outcome.Succeeded) { 1 } else { 0 }
        $failedCount = 1 - $succeededCount
        $finalStatus = if ($outcome.Succeeded) { 'Completed' } else { 'CompletedWithErrors' }
        $endTime = [datetime]::Now
        if ($endTime.ToUniversalTime() -lt $startTime.ToUniversalTime()) { $endTime = $startTime }
        $finalOperation = New-KNATOperation -FunctionName 'Invoke-KNATEndpointAction' -Category 'EndpointAction' -StateChanging `
            -OperationId $operationId -StartTime $startTime -EndTime $endTime -TargetCount 1 -CompletedCount 1 `
            -SucceededCount $succeededCount -FailedCount $failedCount -Status $finalStatus -ReportPath $lastResultsPath
        $null = Save-KNATOperationRecord -Operation $finalOperation -OperationRoot $root
        $finalized = $true
        try {
            $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                    -FunctionName 'Invoke-KNATEndpointAction' -Status $finalStatus -TotalCount 1 -CompletedCount 1 `
                    -SucceededCount $succeededCount -FailedCount $failedCount -CurrentTarget $computer `
                    -Message ([string]$outcome.Message)) -OperationRoot $root
        }
        catch {
            Write-Warning ("The final endpoint-action progress record could not be written. {0}" -f $_.Exception.Message)
        }
    }
    finally {
        if (-not $finalized) {
            # Ctrl+C (a pipeline stop) or a write error ended the command early. Close the
            # operation as Interrupted so it never stays Running. Each step is best effort and
            # writes nothing to the pipeline, which may be stopping.
            $completedCount = if ($resultSaved) { 1 } else { 0 }
            $interruptedSucceeded = if ($resultSaved -and $null -ne $targetResult -and $targetResult.Succeeded) { 1 } else { 0 }
            $interruptedFailed = $completedCount - $interruptedSucceeded
            try {
                $interruptedEndTime = [datetime]::Now
                if ($interruptedEndTime.ToUniversalTime() -lt $startTime.ToUniversalTime()) { $interruptedEndTime = $startTime }
                $interruptedOperation = New-KNATOperation -FunctionName 'Invoke-KNATEndpointAction' -Category 'EndpointAction' -StateChanging `
                    -OperationId $operationId -StartTime $startTime -EndTime $interruptedEndTime -TargetCount 1 `
                    -CompletedCount $completedCount -SucceededCount $interruptedSucceeded -FailedCount $interruptedFailed `
                    -Status Interrupted -ReportPath $lastResultsPath
                $null = Save-KNATOperationRecord -Operation $interruptedOperation -OperationRoot $root
            }
            catch { $null = $_ }
            try {
                # Progress records have no Interrupted status: Failed with this message marks the early end.
                $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $operationId `
                        -FunctionName 'Invoke-KNATEndpointAction' -Status Failed -TotalCount 1 -CompletedCount $completedCount `
                        -SucceededCount $interruptedSucceeded -FailedCount $interruptedFailed -CurrentTarget $computer `
                        -Message ('{0} was interrupted before completion. Check the computer.' -f $actionText)) -OperationRoot $root
            }
            catch { $null = $_ }
        }
    }
    return $targetResult
}
