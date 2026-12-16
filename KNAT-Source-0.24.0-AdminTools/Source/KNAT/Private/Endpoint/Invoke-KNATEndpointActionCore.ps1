function Invoke-KNATEndpointActionCore {
    <#
    .SYNOPSIS
        Carries out one endpoint action over an open CIM query context.

    .DESCRIPTION
        Called by Invoke-KNATEndpointAction after the administrative gate, the parameter
        checks, and the signed-in rule. Reads what it needs with read-only CIM queries and
        makes every change through Invoke-KNATEndpointCimMethod. It never uses PowerShell
        remoting or the computer, process, and service cmdlets. Returns a
        KNAT.EndpointActionOutcome; a connection or provider error is thrown to the caller.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Action,
        [AllowNull()][string]$Name,
        [AllowNull()][object]$SessionId,
        [AllowNull()][object]$ProcessId,
        [bool]$IsLocalComputer = $false,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 120
    )

    $computer = [string]$Context.ComputerName
    $configMgrSchedules = @{
        ConfigMgrMachinePolicy            = @('{00000000-0000-0000-0000-000000000021}', 'machine policy retrieval')
        ConfigMgrHardwareInventory        = @('{00000000-0000-0000-0000-000000000001}', 'hardware inventory')
        ConfigMgrSoftwareInventory        = @('{00000000-0000-0000-0000-000000000002}', 'software inventory')
        ConfigMgrSoftwareUpdateScan       = @('{00000000-0000-0000-0000-000000000113}', 'software update scan')
        ConfigMgrSoftwareUpdateEvaluation = @('{00000000-0000-0000-0000-000000000108}', 'software update deployment evaluation')
        ConfigMgrApplicationEvaluation    = @('{00000000-0000-0000-0000-000000000121}', 'application deployment evaluation')
    }

    # Before a restart, a shutdown, or a sign-out, ask the endpoint for its own name. A DNS
    # alias of the computer KNAT runs on is then refused like the local name itself.
    if ($Action -in @('RestartComputer', 'ShutDownComputer', 'LogOffSession')) {
        $operatingSystem = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_OperatingSystem' -Property @('CSName', 'Caption') |
            Select-Object -First 1
        if ($null -eq $operatingSystem) { throw 'Win32_OperatingSystem returned no data.' }
        $reportedName = [string](Get-KNATObjectPropertyValue -InputObject $operatingSystem -Name 'CSName')
        $answersAsLocal = ($IsLocalComputer -or (
                -not [string]::IsNullOrWhiteSpace($reportedName) -and
                [string]::Equals($reportedName, [Environment]::MachineName, [StringComparison]::OrdinalIgnoreCase)))
        if ($answersAsLocal -and $Action -ne 'LogOffSession') {
            return New-KNATEndpointActionOutcome -Succeeded $false -Target $computer -ErrorCategory PreconditionFailed `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED' `
                -Message ("{0} is the computer that KNAT is running on. KNAT does not restart or shut down its own computer." -f $computer)
        }
        if ($answersAsLocal -and $null -ne $SessionId -and
            [int]$SessionId -eq [Diagnostics.Process]::GetCurrentProcess().SessionId) {
            return New-KNATEndpointActionOutcome -Succeeded $false -Target ('Session {0}' -f $SessionId) -ErrorCategory PreconditionFailed `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED' `
                -Message ("Session {0} on {1} is the session that KNAT is running in. KNAT does not sign out its own session." -f $SessionId, $computer)
        }
    }

    switch ($Action) {
        { $_ -eq 'RestartComputer' -or $_ -eq 'ShutDownComputer' } {
            # Win32Shutdown flags: 6 = forced reboot (2 + 4), 12 = forced power off (8 + 4).
            $flags = if ($Action -eq 'RestartComputer') { 6 } else { 12 }
            $methodResult = Invoke-KNATEndpointCimMethod -Context $Context -ClassName 'Win32_OperatingSystem' `
                -Filter 'Primary = TRUE' -MethodName 'Win32Shutdown' -Arguments @{ Flags = [int32]$flags }
            $code = Get-KNATEndpointMethodReturnCode -MethodResult $methodResult
            $verb = if ($Action -eq 'RestartComputer') { 'restart' } else { 'shutdown' }
            if ($code -eq 0) {
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target $computer `
                    -Message ("{0} accepted the forced {1}. Open programs are closed without saving." -f $computer, $verb)
            }
            $text = ConvertTo-KNATEndpointReturnCodeText -Kind Windows -ReturnCode $code
            $category = if ($code -eq 5 -or $code -eq 1314) { 'Authorization' } else { 'OperationFailed' }
            return New-KNATEndpointActionOutcome -Succeeded $false -ReturnCode $code -Target $computer -ErrorCategory $category `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_POWER_FAILED' `
                -Message ("{0} did not accept the {1}. {2}" -f $computer, $verb, $text)
        }

        'LogOffSession' {
            $sessionNumber = [int]$SessionId
            $targetText = 'Session {0}' -f $sessionNumber
            $command = Invoke-KNATEndpointProcessCommand -Context $Context -CommandLine ('logoff.exe {0}' -f $sessionNumber)
            if ($command.Accepted) {
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target $targetText `
                    -Message ("The sign-out of session {0} on {1} was started. Unsaved work in that session is lost." -f $sessionNumber, $computer)
            }
            $category = if ($command.ReturnCode -eq 2 -or $command.ReturnCode -eq 3) { 'Authorization' } else { 'OperationFailed' }
            return New-KNATEndpointActionOutcome -Succeeded $false -ReturnCode $command.ReturnCode -Target $targetText -ErrorCategory $category `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_COMMAND_FAILED' `
                -Message ("The sign-out of session {0} on {1} was not started. {2}" -f $sessionNumber, $computer, $command.Text)
        }

        'StartService' { return Invoke-KNATEndpointServiceAction -Context $Context -ServiceName $Name -Operation Start -TimeoutSeconds $TimeoutSeconds }
        'StopService' { return Invoke-KNATEndpointServiceAction -Context $Context -ServiceName $Name -Operation Stop -TimeoutSeconds $TimeoutSeconds }
        'RestartService' { return Invoke-KNATEndpointServiceAction -Context $Context -ServiceName $Name -Operation Restart -TimeoutSeconds $TimeoutSeconds }
        'RestartTaniumClient' { return Invoke-KNATEndpointServiceAction -Context $Context -ServiceName 'Tanium Client' -Operation Restart -TimeoutSeconds $TimeoutSeconds }

        'StopProcess' {
            $byId = ($null -ne $ProcessId)
            $filter = if ($byId) {
                'ProcessId = {0}' -f [long]$ProcessId
            }
            else {
                $imageName = $Name.Trim()
                $literal = ConvertTo-KNATWqlStringLiteral -Value $imageName
                if ($imageName -notmatch '\.[A-Za-z0-9]{1,4}$') {
                    'Name = {0} OR Name = {1}' -f $literal, (ConvertTo-KNATWqlStringLiteral -Value ($imageName + '.exe'))
                }
                else {
                    'Name = {0}' -f $literal
                }
            }
            $requestText = if ($byId) { 'process ID {0}' -f [long]$ProcessId } else { "the name '{0}'" -f $Name.Trim() }
            $processes = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Process' -Filter $filter `
                    -Property @('Name', 'ProcessId', 'SessionId') | Where-Object { $null -ne $_ })
            if ($processes.Count -eq 0) {
                return New-KNATEndpointActionOutcome -Succeeded $false -Target $requestText -ErrorCategory NotFound `
                    -ErrorCode 'KNAT_ENDPOINT_ACTION_PROCESS_NOT_FOUND' `
                    -Message ("No process with {0} is running on {1}." -f $requestText, $computer)
            }

            $steps = New-Object System.Collections.Generic.List[object]
            $skipped = New-Object System.Collections.Generic.List[string]
            $toEnd = New-Object System.Collections.Generic.List[object]
            foreach ($process in $processes) {
                $candidateId = [long]$process.ProcessId
                $candidateName = [string]$process.Name
                if (Test-KNATEndpointProtectedProcess -ProcessId $candidateId -Name $candidateName) {
                    return New-KNATEndpointActionOutcome -Succeeded $false -Target ('{0} (PID {1})' -f $candidateName, $candidateId) `
                        -ErrorCategory PreconditionFailed -ErrorCode 'KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS' `
                        -Message ("{0} (process ID {1}) on {2} is a Windows system process. KNAT does not end it. Nothing was changed." -f $candidateName, $candidateId, $computer)
                }
                if ($IsLocalComputer -and $candidateId -eq $PID) {
                    if ($byId) {
                        return New-KNATEndpointActionOutcome -Succeeded $false -Target ('{0} (PID {1})' -f $candidateName, $candidateId) `
                            -ErrorCategory PreconditionFailed -ErrorCode 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED' `
                            -Message ("Process ID {0} is KNAT itself. KNAT does not end its own process." -f $candidateId)
                    }
                    $skipped.Add(('{0} (PID {1}, KNAT itself)' -f $candidateName, $candidateId))
                    continue
                }
                $toEnd.Add($process)
            }
            if ($toEnd.Count -eq 0) {
                return New-KNATEndpointActionOutcome -Succeeded $false -Target $requestText -ErrorCategory PreconditionFailed `
                    -ErrorCode 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED' `
                    -Message ("The only process with {0} on {1} is KNAT itself. KNAT does not end its own process." -f $requestText, $computer)
            }

            $endedCount = 0
            $firstFailureCode = $null
            $failures = New-Object System.Collections.Generic.List[string]
            foreach ($process in $toEnd) {
                $candidateId = [long]$process.ProcessId
                $candidateName = [string]$process.Name
                $methodResult = Invoke-KNATEndpointCimMethod -Context $Context -ClassName 'Win32_Process' `
                    -Filter ('ProcessId = {0}' -f $candidateId) -MethodName 'Terminate'
                $code = Get-KNATEndpointMethodReturnCode -MethodResult $methodResult
                $text = ConvertTo-KNATEndpointReturnCodeText -Kind Process -ReturnCode $code
                $steps.Add([pscustomobject]@{ Step = ('Terminate {0} (PID {1})' -f $candidateName, $candidateId); ReturnCode = $code; Message = $text })
                if ($code -eq 0) {
                    $endedCount++
                }
                else {
                    if ($null -eq $firstFailureCode) { $firstFailureCode = $code }
                    $failures.Add(('{0} (PID {1}): {2}' -f $candidateName, $candidateId, $text))
                }
            }

            $firstProcess = $toEnd[0]
            $targetText = if ($toEnd.Count -eq 1) { '{0} (PID {1})' -f [string]$firstProcess.Name, [long]$firstProcess.ProcessId } else { '{0} ({1} processes)' -f [string]$firstProcess.Name, $toEnd.Count }
            $skippedNote = if ($skipped.Count -gt 0) { ' Not ended: {0}.' -f ($skipped.ToArray() -join ', ') } else { '' }
            if ($failures.Count -eq 0) {
                $message = if ($toEnd.Count -eq 1) {
                    "{0} (process ID {1}) on {2} was ended.{3}" -f [string]$firstProcess.Name, [long]$firstProcess.ProcessId, $computer, $skippedNote
                }
                else {
                    "{0} processes named {1} on {2} were ended.{3}" -f $endedCount, [string]$firstProcess.Name, $computer, $skippedNote
                }
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target $targetText -Steps $steps.ToArray() -Message $message
            }
            $category = if ($firstFailureCode -eq 2 -or $firstFailureCode -eq 3) { 'Authorization' } else { 'OperationFailed' }
            return New-KNATEndpointActionOutcome -Succeeded $false -Changed ($endedCount -gt 0) -ReturnCode $firstFailureCode -Target $targetText `
                -ErrorCategory $category -ErrorCode 'KNAT_ENDPOINT_ACTION_PROCESS_NOT_ENDED' -Steps $steps.ToArray() `
                -Message ("{0} of {1} processes on {2} were ended. Not ended: {3}.{4}" -f $endedCount, $toEnd.Count, $computer, ($failures.ToArray() -join '; '), $skippedNote)
        }

        'ClearPrintQueue' {
            if (-not [string]::IsNullOrWhiteSpace($Name)) {
                $printerName = $Name.Trim()
                $printerFilter = 'Name = {0}' -f (ConvertTo-KNATWqlStringLiteral -Value $printerName)
                $printer = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Printer' -Filter $printerFilter -Property @('Name') |
                    Select-Object -First 1
                if ($null -eq $printer) {
                    return New-KNATEndpointActionOutcome -Succeeded $false -Target $printerName -ErrorCategory NotFound `
                        -ErrorCode 'KNAT_ENDPOINT_ACTION_PRINTER_NOT_FOUND' `
                        -Message ("No printer named '{0}' was found on {1}." -f $printerName, $computer)
                }
                $methodResult = Invoke-KNATEndpointCimMethod -Context $Context -ClassName 'Win32_Printer' -Filter $printerFilter -MethodName 'CancelAllJobs'
                $code = Get-KNATEndpointMethodReturnCode -MethodResult $methodResult
                if ($code -eq 0) {
                    return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target $printerName `
                        -Message ("Every print job of printer '{0}' on {1} was cancelled." -f $printerName, $computer)
                }
                $text = ConvertTo-KNATEndpointReturnCodeText -Kind Windows -ReturnCode $code
                $category = if ($code -eq 5) { 'Authorization' } else { 'OperationFailed' }
                return New-KNATEndpointActionOutcome -Succeeded $false -ReturnCode $code -Target $printerName -ErrorCategory $category `
                    -ErrorCode 'KNAT_ENDPOINT_ACTION_PRINT_QUEUE_FAILED' `
                    -Message ("The print jobs of printer '{0}' on {1} were not cancelled. {2}" -f $printerName, $computer, $text)
            }

            $steps = New-Object System.Collections.Generic.List[object]
            $spoolerFilter = "Name = 'Spooler'"
            $spooler = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Service' -Filter $spoolerFilter -Property @('Name', 'State') |
                Select-Object -First 1
            if ($null -eq $spooler) {
                return New-KNATEndpointActionOutcome -Succeeded $false -Target 'Print spooler' -ErrorCategory NotFound `
                    -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_NOT_FOUND' `
                    -Message ("The print spooler service was not found on {0}." -f $computer)
            }
            $changed = $false
            if ([string]$spooler.State -ne 'Stopped') {
                $stopResult = Invoke-KNATEndpointCimMethod -Context $Context -ClassName 'Win32_Service' -Filter $spoolerFilter -MethodName 'StopService'
                $stopCode = Get-KNATEndpointMethodReturnCode -MethodResult $stopResult
                $stopText = ConvertTo-KNATEndpointReturnCodeText -Kind Service -ReturnCode $stopCode
                $steps.Add([pscustomobject]@{ Step = 'StopService Spooler'; ReturnCode = $stopCode; Message = $stopText })
                if ($stopCode -ne 0 -and $stopCode -ne 6) {
                    $category = if ($stopCode -eq 2) { 'Authorization' } else { 'OperationFailed' }
                    return New-KNATEndpointActionOutcome -Succeeded $false -ReturnCode $stopCode -Target 'Print spooler' -ErrorCategory $category `
                        -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_STOP_FAILED' -Steps $steps.ToArray() `
                        -Message ("The print spooler on {0} was not stopped, so the queue was not cleared. {1}" -f $computer, $stopText)
                }
                if ($stopCode -eq 0) { $changed = $true }
                $waitSeconds = [int][Math]::Max(1, [Math]::Min(60, $TimeoutSeconds))
                $wait = Wait-KNATEndpointServiceState -Context $Context -ServiceName 'Spooler' -State Stopped -TimeoutSeconds $waitSeconds
                if (-not $wait.Reached) {
                    return New-KNATEndpointActionOutcome -Succeeded $false -Changed $changed -ReturnCode $stopCode -Target 'Print spooler' `
                        -ErrorCategory Timeout -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_STOP_TIMEOUT' -Steps $steps.ToArray() `
                        -Message ("The print spooler on {0} did not stop within {1} seconds, so the queue was not cleared. Check the spooler on the computer." -f $computer, $waitSeconds)
                }
            }

            # cmd.exe on the endpoint expands %SystemRoot%. Only the files in the PRINTERS
            # folder are deleted; the folder itself stays.
            $deleteCommand = 'cmd.exe /c del /q /f "%SystemRoot%\System32\spool\PRINTERS\*.*"'
            $delete = Invoke-KNATEndpointProcessCommand -Context $Context -CommandLine $deleteCommand -WaitForExitSeconds 30
            $steps.Add([pscustomobject]@{ Step = 'Delete spool files'; ReturnCode = $delete.ReturnCode; Message = $delete.Text })
            if ($delete.Accepted) { $changed = $true }

            # The spooler is started again whether or not the delete command was accepted.
            $startResult = Invoke-KNATEndpointCimMethod -Context $Context -ClassName 'Win32_Service' -Filter $spoolerFilter -MethodName 'StartService'
            $startCode = Get-KNATEndpointMethodReturnCode -MethodResult $startResult
            $startText = ConvertTo-KNATEndpointReturnCodeText -Kind Service -ReturnCode $startCode
            $steps.Add([pscustomobject]@{ Step = 'StartService Spooler'; ReturnCode = $startCode; Message = $startText })
            $started = ($startCode -eq 0 -or $startCode -eq 10)
            if ($startCode -eq 0) { $changed = $true }

            if ($delete.Accepted -and $started) {
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target 'Print spooler' -Steps $steps.ToArray() `
                    -Message ("The print queue on {0} was cleared: the print spooler was stopped, the waiting jobs were deleted, and the spooler was started again." -f $computer)
            }
            if (-not $started) {
                $category = if ($startCode -eq 2) { 'Authorization' } else { 'OperationFailed' }
                return New-KNATEndpointActionOutcome -Succeeded $false -Changed $changed -ReturnCode $startCode -Target 'Print spooler' -ErrorCategory $category `
                    -ErrorCode 'KNAT_ENDPOINT_ACTION_SERVICE_START_FAILED' -Steps $steps.ToArray() `
                    -Message ("The print spooler on {0} was not started again. {1} Printing does not work on that computer until the spooler is started." -f $computer, $startText)
            }
            $category = if ($delete.ReturnCode -eq 2 -or $delete.ReturnCode -eq 3) { 'Authorization' } else { 'OperationFailed' }
            return New-KNATEndpointActionOutcome -Succeeded $false -Changed $changed -ReturnCode $delete.ReturnCode -Target 'Print spooler' -ErrorCategory $category `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_COMMAND_FAILED' -Steps $steps.ToArray() `
                -Message ("The waiting print jobs on {0} were not deleted. {1} The print spooler is running again." -f $computer, $delete.Text)
        }

        'ClearDnsCache' {
            $command = Invoke-KNATEndpointProcessCommand -Context $Context -CommandLine 'ipconfig.exe /flushdns'
            if ($command.Accepted) {
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target 'DNS resolver cache' `
                    -Message ("The DNS cache flush was started on {0}." -f $computer)
            }
            $category = if ($command.ReturnCode -eq 2 -or $command.ReturnCode -eq 3) { 'Authorization' } else { 'OperationFailed' }
            return New-KNATEndpointActionOutcome -Succeeded $false -ReturnCode $command.ReturnCode -Target 'DNS resolver cache' -ErrorCategory $category `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_COMMAND_FAILED' `
                -Message ("The DNS cache flush was not started on {0}. {1}" -f $computer, $command.Text)
        }

        'UpdateGroupPolicy' {
            $command = Invoke-KNATEndpointProcessCommand -Context $Context -CommandLine 'gpupdate.exe /target:computer /force'
            if ($command.Accepted) {
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode 0 -Target 'Computer Group Policy' `
                    -Message ("A forced refresh of computer Group Policy was started on {0}. User policy refreshes at the user's next sign-in or background refresh." -f $computer)
            }
            $category = if ($command.ReturnCode -eq 2 -or $command.ReturnCode -eq 3) { 'Authorization' } else { 'OperationFailed' }
            return New-KNATEndpointActionOutcome -Succeeded $false -ReturnCode $command.ReturnCode -Target 'Computer Group Policy' -ErrorCategory $category `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_COMMAND_FAILED' `
                -Message ("The Group Policy refresh was not started on {0}. {1}" -f $computer, $command.Text)
        }

        { $configMgrSchedules.ContainsKey($_) } {
            $scheduleId = [string]$configMgrSchedules[$Action][0]
            $scheduleName = [string]$configMgrSchedules[$Action][1]
            $targetText = 'ConfigMgr {0}' -f $scheduleName
            try {
                # SMS_Client methods fail with 0x8004101E (illegal operation) through a remote
                # CIM session, so a remote computer runs the call itself over PowerShell
                # remoting. The computer KNAT runs on is called through local CIM.
                if ($null -eq $Context.CimSession) {
                    $methodResult = Invoke-KNATEndpointCimMethod -Context $Context -Namespace 'root\ccm' -ClassName 'SMS_Client' `
                        -MethodName 'TriggerSchedule' -Arguments @{ sScheduleID = $scheduleId }
                }
                else {
                    $methodResult = Invoke-KNATEndpointRemoteCommand -Context $Context -Operation ConfigMgrTriggerSchedule -ScheduleId $scheduleId
                }
            }
            catch {
                # A computer without the ConfigMgr client has no root\ccm namespace (or no
                # SMS_Client class). Every other error is passed on.
                $missingClient = $false
                $failure = $_.Exception
                while ($null -ne $failure) {
                    $nativeCode = Get-KNATObjectPropertyValue -InputObject $failure -Name 'NativeErrorCode'
                    if ([string]$nativeCode -in @('InvalidNamespace', 'InvalidClass') -or
                        [string]$failure.Message -match '(?i)invalid namespace|invalid class|0x8004100e|0x80041010') {
                        $missingClient = $true
                        break
                    }
                    $failure = $failure.InnerException
                }
                if (-not $missingClient) { throw }
                return New-KNATEndpointActionOutcome -Succeeded $false -Target $targetText -ErrorCategory ProviderUnavailable `
                    -ErrorCode 'KNAT_ENDPOINT_ACTION_CONFIGMGR_NOT_INSTALLED' `
                    -Message ("The ConfigMgr client is not installed on {0} (the root\ccm WMI namespace is missing), so the {1} cycle was not started." -f $computer, $scheduleName)
            }
            $code = Get-KNATEndpointMethodReturnCode -MethodResult $methodResult
            if ($null -eq $code -or $code -eq 0) {
                return New-KNATEndpointActionOutcome -Succeeded $true -Changed $true -ReturnCode $code -Target $targetText `
                    -Message ("The ConfigMgr client on {0} accepted the {1} cycle (schedule {2}). The cycle runs in the background." -f $computer, $scheduleName, $scheduleId)
            }
            return New-KNATEndpointActionOutcome -Succeeded $false -ReturnCode $code -Target $targetText `
                -ErrorCode 'KNAT_ENDPOINT_ACTION_CONFIGMGR_FAILED' `
                -Message ("The ConfigMgr client on {0} did not accept the {1} cycle (code {2})." -f $computer, $scheduleName, $code)
        }

        default {
            throw "Endpoint action '$Action' is not supported."
        }
    }
}
