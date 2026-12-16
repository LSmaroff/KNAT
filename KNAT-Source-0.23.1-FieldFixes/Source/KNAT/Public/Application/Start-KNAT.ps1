function Start-KNAT {
    <#
    .SYNOPSIS
        Initializes a KNAT application session.

    .DESCRIPTION
        Loads the effective configuration, writes application lifecycle events,
        and selects command-line or WPF graphical mode. GUI startup performs no
        endpoint, network, or directory operation until an operator selects a
        read-only action.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [ValidateSet('Auto', 'CommandLine', 'Gui')]
        [string]$Mode = 'Auto',
        [string]$UserConfigurationPath,
        [string]$LastValidConfigurationPath,
        [string]$LogPath,
        [switch]$NoGuiShow,
        [switch]$PassThru
    )

    $sessionId = [guid]::NewGuid()
    $startTime = [datetimeoffset]::Now
    $logPaths = New-Object System.Collections.Generic.List[string]
    $applicationStarted = $false
    $version = $null
    $runtime = $null
    $configuration = $null
    $identityContext = $null
    $guiAvailability = $null
    $guiResult = $null
    $selectedMode = 'CommandLine'
    $modeState = 'Ready'
    $modeMessage = 'The KNAT command-line foundation is ready.'
    $guiSessionStarted = $false
    $sessionFailed = $false

    try {
        $version = Get-KNATVersion
        $runtime = Get-KNATRuntime
        $configuration = Get-KNATConfiguration `
            -UserConfigurationPath $UserConfigurationPath `
            -LastValidConfigurationPath $LastValidConfigurationPath
        $identityContext = Get-KNATIdentityContext -Configuration $configuration

        if ($Mode -eq 'Gui') {
            $selectedMode = 'Gui'
            $guiAvailability = Get-KNATGuiAvailability
            if ($guiAvailability.IsAvailable) {
                $modeState = 'Ready'
                $modeMessage = 'The KNAT WPF shell is ready.'
            }
            else {
                $modeState = 'Unavailable'
                $modeMessage = $guiAvailability.Message
            }
        }
        elseif ($Mode -eq 'Auto') {
            $selectedMode = 'CommandLine'
            $modeMessage = 'Auto mode selected the available command-line foundation.'
        }

        $startedEvent = New-KNATLogEvent `
            -EventType 'ApplicationStarted' `
            -OperationId $sessionId `
            -FunctionName 'Start-KNAT' `
            -Status 'Starting' `
            -Message 'KNAT application initialization started.' `
            -Data @{
                RequestedMode = $Mode
                SelectedMode  = $selectedMode
                ModulePath       = $version.ModuleBase
                AssociationState = $identityContext.AssociationState
                IsElevated       = $identityContext.IsElevated
            }
        $startedWrite = Write-KNATLogEvent -Event $startedEvent -Path $LogPath
        $logPaths.Add([string]$startedWrite.Path)
        $applicationStarted = $true

        $configurationEvent = New-KNATLogEvent `
            -EventType 'ConfigurationLoaded' `
            -OperationId $sessionId `
            -FunctionName 'Start-KNAT' `
            -Status $configuration.Source `
            -Message 'KNAT configuration loaded.' `
            -Data @{
                Source     = $configuration.Source
                IsFallback = $configuration.IsFallback
                Warnings   = @($configuration.Warnings)
            }
        $configurationWrite = Write-KNATLogEvent -Event $configurationEvent -Path $LogPath
        $logPaths.Add([string]$configurationWrite.Path)

        # The window shows configuration warnings at startup; without a window they go to
        # the warning stream so a console user sees them.
        $windowShowsWarnings = ($selectedMode -eq 'Gui' -and $modeState -eq 'Ready' -and -not $NoGuiShow)
        if (-not $windowShowsWarnings) {
            foreach ($configurationWarning in @($configuration.Warnings)) {
                if (-not [string]::IsNullOrWhiteSpace([string]$configurationWarning)) {
                    Write-Warning ([string]$configurationWarning)
                }
            }
        }

        if ($selectedMode -eq 'Gui' -and $modeState -eq 'Ready') {
            if ($NoGuiShow) {
                $modeMessage = 'The KNAT WPF shell and required assemblies validated successfully; the window was not shown.'
            }
            else {
                $guiSessionStarted = $true
                $guiResult = Show-KNATMainWindow -Version $version -IdentityContext $identityContext -Configuration $configuration
                $modeMessage = 'The KNAT read-only WPF shell closed normally.'
            }
        }
    }
    catch {
        $sessionFailed = $true
        try {
            # Show-KNATMainWindow runs after initialization has finished, so a failure there
            # is a GUI session failure, not a startup failure.
            $failureEventType = if ($guiSessionStarted) { 'FunctionFailed' } else { 'ApplicationStartupFailed' }
            $failureFunctionName = if ($guiSessionStarted) { 'Show-KNATMainWindow' } else { 'Start-KNAT' }
            $failureMessage = if ($guiSessionStarted) { 'The KNAT GUI session failed.' } else { 'KNAT application initialization failed.' }
            $failureEvent = New-KNATLogEvent `
                -EventType $failureEventType `
                -OperationId $sessionId `
                -FunctionName $failureFunctionName `
                -Status 'Failed' `
                -Message $failureMessage `
                -Data @{
                    ErrorType    = $_.Exception.GetType().FullName
                    ErrorMessage = $_.Exception.Message
                }
            $failureWrite = Write-KNATLogEvent -Event $failureEvent -Path $LogPath
            $logPaths.Add([string]$failureWrite.Path)
        }
        catch {
            # Preserve the original startup error if failure logging is unavailable.
        }
        throw
    }
    finally {
        if ($applicationStarted) {
            $endTime = [datetimeoffset]::Now
            try {
                $closedStatus = if ($sessionFailed) { 'Failed' } else { 'Initialized' }
                $closedMessage = if ($sessionFailed) { 'KNAT application session ended after a failure.' } else { 'KNAT application session completed.' }
                $closedModeState = if ($sessionFailed) { 'Failed' } else { $modeState }
                # A GUI session that failed did not report how many actions ran, so the count
                # is logged as unknown (null) rather than 0.
                $closedGuiActionCount = if ($null -ne $guiResult) {
                    [int]$guiResult.ActionCount
                }
                elseif ($guiSessionStarted) {
                    $null
                }
                else {
                    0
                }
                $closedEvent = New-KNATLogEvent `
                    -EventType 'ApplicationClosed' `
                    -OperationId $sessionId `
                    -FunctionName 'Start-KNAT' `
                    -Status $closedStatus `
                    -DurationMs ([long]($endTime - $startTime).TotalMilliseconds) `
                    -Message $closedMessage `
                    -Data @{
                        SelectedMode = $selectedMode
                        ModeState    = $closedModeState
                        GuiActionCount = $closedGuiActionCount
                    }
                $closedWrite = Write-KNATLogEvent -Event $closedEvent -Path $LogPath
                $logPaths.Add([string]$closedWrite.Path)
            }
            catch {
                # Initialization has completed; surface log-write issues in the session paths only.
            }
        }
    }

    $completedAt = [datetimeoffset]::Now
    $session = New-KNATApplicationSession `
        -SessionId $sessionId `
        -StartTime $startTime `
        -EndTime $completedAt `
        -RequestedMode $Mode `
        -SelectedMode $selectedMode `
        -ModeState $modeState `
        -ModeMessage $modeMessage `
        -Version $version `
        -Runtime $runtime `
        -Configuration $configuration `
        -IdentityContext $identityContext `
        -LogPaths $logPaths.ToArray() `
        -Status 'Initialized'

    if ($PassThru) {
        return $session
    }

    return $session
}
