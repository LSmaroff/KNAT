function Start-KNATRemoteTool {
    <#
    .SYNOPSIS
        Opens a Windows management tool that is pointed at one computer.

    .DESCRIPTION
        Starts one of the standard Windows tools for the computer, as a separate window:

          RemoteDesktop        mstsc.exe /v:<computer>
          ComputerManagement   mmc.exe compmgmt.msc /computer:<computer>
          EventViewer          eventvwr.exe <computer>
          Services             mmc.exe services.msc /computer:<computer>
          AdminShare           explorer.exe \\<computer>\C$

        The tools run with the Windows identity of the KNAT session; KNAT never asks for or
        passes credentials. Remote Desktop to the computer KNAT runs on is refused. The other
        tools open for the local computer too.

        The command needs an elevated session of an administrative account (see
        Get-KNATIdentityContext). The computer name must pass the KNAT target rules and a
        second check that allows only letters, digits, hyphens, and dots, so it can never
        add an argument to the tool's command line. One ToolInvoked event is written to the
        KNAT application log. Nothing is returned unless -PassThru is given.

    .PARAMETER ComputerName
        One computer. '.' is the local computer.

    .PARAMETER Tool
        RemoteDesktop, ComputerManagement, EventViewer, Services, or AdminShare.

    .PARAMETER PassThru
        Returns a KNAT.RemoteTool record (ComputerName, Tool, ProcessId, FilePath, StartedAt).

    .PARAMETER LogPath
        The application log file to write the event to. The default is the KNAT application
        log of the day.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [Parameter(Mandatory, Position = 1)]
        [ValidateSet('RemoteDesktop', 'ComputerManagement', 'EventViewer', 'Services', 'AdminShare')]
        [string]$Tool,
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
    if ($isLocal) {
        if ($Tool -eq 'RemoteDesktop') {
            throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_TOOL_LOCAL' `
                    -Category InvalidOperation -TargetObject $ComputerName `
                    -Message 'Remote Desktop cannot connect to the computer KNAT is running on.')
        }
        $resolvedName = [string]$env:COMPUTERNAME
    }
    # Second check, independent of target resolution: nothing but these characters may reach
    # the command line of the tool.
    if ($resolvedName -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,252})$') {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name." -f $ComputerName))
    }

    $system32 = Join-Path -Path $env:SystemRoot -ChildPath 'System32'
    $definition = switch ($Tool) {
        'RemoteDesktop' { @{ File = (Join-Path $system32 'mstsc.exe'); Arguments = ('/v:{0}' -f $resolvedName); Text = 'Open Remote Desktop' } }
        'ComputerManagement' { @{ File = (Join-Path $system32 'mmc.exe'); Arguments = ('compmgmt.msc /computer:{0}' -f $resolvedName); Text = 'Open Computer Management' } }
        'EventViewer' { @{ File = (Join-Path $system32 'eventvwr.exe'); Arguments = $resolvedName; Text = 'Open Event Viewer' } }
        'Services' { @{ File = (Join-Path $system32 'mmc.exe'); Arguments = ('services.msc /computer:{0}' -f $resolvedName); Text = 'Open the Services console' } }
        'AdminShare' { @{ File = (Join-Path $env:SystemRoot 'explorer.exe'); Arguments = ('\\{0}\C$' -f $resolvedName); Text = 'Open the C$ administrative share' } }
    }

    if (-not $PSCmdlet.ShouldProcess($resolvedName, [string]$definition.Text)) {
        return
    }

    $process = Start-KNATConsoleProcess -FilePath $definition.File -ArgumentList $definition.Arguments
    $startedAt = [datetimeoffset]::Now
    $processId = $null
    if ($null -ne $process) {
        $idProperty = $process.PSObject.Properties['Id']
        if ($null -ne $idProperty -and $null -ne $idProperty.Value) { $processId = [int]$idProperty.Value }
    }

    # The tool is already open, so a log failure is reported as a warning, not an error.
    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Start-KNATRemoteTool' -Status 'Started' `
            -TargetCount 1 -SucceededCount 1 `
            -Message ('{0} was opened for {1}.' -f $Tool, $resolvedName) `
            -Data @{ ComputerName = $resolvedName; Tool = $Tool; FilePath = $definition.File; ToolProcessId = $processId }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The tool was opened, but the application log event could not be written. {0}" -f $_.Exception.Message)
    }

    if ($PassThru) {
        $result = [pscustomobject]@{
            SchemaVersion = '1.0'
            ComputerName  = $resolvedName
            Tool          = $Tool
            ProcessId     = $processId
            FilePath      = [string]$definition.File
            StartedAt     = $startedAt
        }
        $result.PSObject.TypeNames.Insert(0, 'KNAT.RemoteTool')
        return $result
    }
}
