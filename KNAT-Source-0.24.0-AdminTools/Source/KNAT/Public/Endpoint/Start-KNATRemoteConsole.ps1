function Start-KNATRemoteConsole {
    <#
    .SYNOPSIS
        Opens a new PowerShell window that is connected to one computer.

    .DESCRIPTION
        Starts a separate console window with the same PowerShell executable that runs KNAT
        (powershell.exe or pwsh.exe) and, for a remote computer, runs
        Enter-PSSession -ComputerName '<name>' in it. For the computer that KNAT runs on, the
        window is a plain local console. The window signs in with the Windows identity of the
        KNAT session; KNAT never asks for or passes credentials.

        The command needs an elevated session of an administrative account (see
        Get-KNATIdentityContext). The computer name must pass the KNAT target rules, which
        allow only letters, digits, hyphens, and dots, and it is placed in single quotes, so
        it can never add a command to the new window. One ToolInvoked event is written to the
        KNAT application log. Nothing is returned unless -PassThru is given.

    .PARAMETER ComputerName
        One computer. '.' is the local computer.

    .PARAMETER PassThru
        Returns a KNAT.RemoteConsole record (ComputerName, ProcessId, HostExecutable,
        StartedAt) for the new window.

    .PARAMETER LogPath
        The application log file to write the event to. The default is the KNAT application
        log of the day.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [AllowNull()][object]$Configuration,
        [switch]$PassThru,
        [string]$LogPath
    )

    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $null = Assert-KNATAdministrativeSession -Configuration $Configuration

    $target = @(Resolve-KNATTarget -InputObject @($ComputerName) -MaximumTargets 1)[0]
    if ($target.ValidationStatus -ne 'Valid' -or -not $target.EligibleForExecution) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name. {1}" -f $ComputerName, [string]$target.ValidationMessage).Trim())
    }
    $isLocal = Test-KNATEndpointIsLocalComputer -Target $target
    $resolvedName = [string]$target.ComputerName
    # Second check, independent of target resolution: nothing but these characters may reach
    # the command line of the new window.
    if (-not $isLocal -and $resolvedName -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,252})$') {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name." -f $ComputerName))
    }

    $hostExecutable = Get-KNATHostExecutablePath
    $argumentList = if ($isLocal) {
        '-NoExit -NoProfile'
    }
    else {
        '-NoExit -NoProfile -Command "Enter-PSSession -ComputerName ''{0}''"' -f $resolvedName
    }

    $actionText = if ($isLocal) { 'Open a local PowerShell console window' } else { 'Open a PowerShell console window and enter a remote session' }
    if (-not $PSCmdlet.ShouldProcess($resolvedName, $actionText)) {
        return
    }

    $process = Start-KNATConsoleProcess -FilePath $hostExecutable -ArgumentList $argumentList
    $startedAt = [datetimeoffset]::Now
    $processId = $null
    if ($null -ne $process) {
        $idProperty = $process.PSObject.Properties['Id']
        if ($null -ne $idProperty -and $null -ne $idProperty.Value) { $processId = [int]$idProperty.Value }
    }

    # The window is already open, so a log failure is reported as a warning, not an error.
    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Start-KNATRemoteConsole' -Status 'Started' `
            -TargetCount 1 -SucceededCount 1 `
            -Message ('A PowerShell console window was opened for {0}.' -f $resolvedName) `
            -Data @{
                ComputerName   = $resolvedName
                IsLocal        = $isLocal
                HostExecutable = $hostExecutable
                ConsoleProcessId = $processId
            }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The console window was opened, but the application log event could not be written. {0}" -f $_.Exception.Message)
    }

    if ($PassThru) {
        $result = [pscustomobject]@{
            SchemaVersion  = '1.0'
            ComputerName   = $resolvedName
            ProcessId      = $processId
            HostExecutable = $hostExecutable
            IsLocal        = $isLocal
            StartedAt      = $startedAt
        }
        $result.PSObject.TypeNames.Insert(0, 'KNAT.RemoteConsole')
        return $result
    }
}
