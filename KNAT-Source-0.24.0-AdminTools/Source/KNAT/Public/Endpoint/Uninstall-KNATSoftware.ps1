function Uninstall-KNATSoftware {
    <#
    .SYNOPSIS
        Uninstalls one program from a computer silently.

    .DESCRIPTION
        Finds exactly one program under the computer's Uninstall registry keys, by its exact
        display name or its product code (the {GUID} that Installed software shows), and
        removes it without showing anything to the signed-in user: Windows Installer
        programs with msiexec /x <product code> /qn /norestart, other programs with their own
        QuietUninstallString. A program without a silent uninstall command is refused.
        KNAT never runs an uninstall command typed by the operator.

        The command runs over PowerShell remoting and needs an elevated session of an
        administrative account. It does not restart the computer; RestartRequired says when a
        restart is needed. One ToolInvoked event is written to the KNAT application log.

    .PARAMETER DisplayName
        The program's exact display name, as Installed software shows it.

    .PARAMETER ProductCode
        The program's product code, for example {12345678-1234-1234-1234-123456789012}.

    .OUTPUTS
        KNAT.SoftwareUninstallResult: ComputerName, DisplayName, Version, Method, ExitCode,
        Succeeded, RestartRequired, Message, CompletedAt.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High', DefaultParameterSetName = 'ByName')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [Parameter(Mandatory, ParameterSetName = 'ByName')][ValidateLength(1, 260)][string]$DisplayName,
        [Parameter(Mandatory, ParameterSetName = 'ByProductCode')][ValidatePattern('^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$')][string]$ProductCode,
        [ValidateRange(60, 14400)][int]$TimeoutSeconds = 1800,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    $resolved = Resolve-KNATRemoteOperationTarget -ComputerName $ComputerName -Configuration $Configuration
    $what = if ($PSCmdlet.ParameterSetName -eq 'ByProductCode') { $ProductCode } else { $DisplayName.Trim() }
    if (-not $PSCmdlet.ShouldProcess($resolved.ComputerName, ('Uninstall {0}' -f $what))) { return }

    $arguments = if ($PSCmdlet.ParameterSetName -eq 'ByProductCode') { @{ ProductCode = $ProductCode } } else { @{ DisplayName = $DisplayName.Trim() } }
    $outcome = Invoke-KNATRemoteSessionOperation -ComputerName $resolved.ComputerName -IsLocal $resolved.IsLocal `
        -Operation UninstallSoftware -Arguments $arguments -TimeoutSeconds $TimeoutSeconds
    $exit = ConvertTo-KNATInstallerExitText -ExitCode $outcome.ExitCode
    $details = $outcome.Details
    $readDetail = { param ($Name) if ($null -eq $details -or $null -eq $details.PSObject.Properties[$Name]) { $null } else { [string]$details.PSObject.Properties[$Name].Value } }
    $programName = & $readDetail 'DisplayName'
    if ([string]::IsNullOrWhiteSpace($programName)) { $programName = $what }

    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Uninstall-KNATSoftware' `
            -Status $(if ($exit.Succeeded) { 'Succeeded' } else { 'Failed' }) -TargetCount 1 `
            -SucceededCount $(if ($exit.Succeeded) { 1 } else { 0 }) -FailedCount $(if ($exit.Succeeded) { 0 } else { 1 }) `
            -Message ('Uninstall of {0} on {1}: {2}' -f $programName, $resolved.ComputerName, $exit.Text) `
            -Data @{ ComputerName = $resolved.ComputerName; DisplayName = $programName; Method = (& $readDetail 'Method'); ExitCode = $outcome.ExitCode }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }

    $result = [pscustomobject]@{
        SchemaVersion   = '1.0'
        ComputerName    = $resolved.ComputerName
        DisplayName     = $programName
        Version         = & $readDetail 'Version'
        Method          = & $readDetail 'Method'
        ExitCode        = $outcome.ExitCode
        Succeeded       = $exit.Succeeded
        RestartRequired = $exit.RestartRequired
        Message         = $exit.Text
        CompletedAt     = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.SoftwareUninstallResult')
    return $result
}
