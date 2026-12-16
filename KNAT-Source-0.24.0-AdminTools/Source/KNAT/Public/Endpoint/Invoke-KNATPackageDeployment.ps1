function Invoke-KNATPackageDeployment {
    <#
    .SYNOPSIS
        Installs (or uninstalls or repairs) a PSAppDeployToolkit package on a computer.

    .DESCRIPTION
        Copies the package folder (for example from the share drive) from this PC to a new
        folder under the target's Windows\Temp over PowerShell remoting, unblocks the copied
        files, and runs the package's Deploy-Application.ps1 (toolkit 3) or
        Invoke-AppDeployToolkit.ps1 (toolkit 4) as SYSTEM through a temporary scheduled task:
        -DeploymentType Install|Uninstall|Repair -DeployMode NonInteractive|Silent. KNAT waits
        up to -TimeoutMinutes, reads the last 200 lines of the toolkit log the run wrote, and
        removes the task. The staged copy is removed after success and kept after a failure
        (or always with -KeepRemoteFiles) for troubleshooting.

        Uses the Windows identity of the KNAT session; KNAT never asks for other credentials.
        Exit codes 0, 1641, and 3010 count as success (3010 and 1641 need a restart, which
        KNAT never starts). The command needs an elevated session of an administrative account
        and writes one ToolInvoked event to the KNAT application log.

    .OUTPUTS
        KNAT.PackageDeploymentResult: ComputerName, Package, DeploymentType, DeployMode,
        ExitCode, Succeeded, RestartRequired, TimedOut, Message, ToolkitLogPath, StagedPath,
        ToolkitLog, DurationSeconds, CompletedAt.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [Parameter(Mandatory, Position = 1)][ValidateNotNullOrEmpty()][string]$PackagePath,
        [ValidateSet('Install', 'Uninstall', 'Repair')][string]$DeploymentType = 'Install',
        [ValidateSet('NonInteractive', 'Silent')][string]$DeployMode = 'NonInteractive',
        [ValidateRange(1, 240)][int]$TimeoutMinutes = 30,
        [switch]$KeepRemoteFiles,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    $folder = $PackagePath.Trim().TrimEnd('\')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { throw "The package folder '$PackagePath' was not found or cannot be opened." }
    $folder = (Resolve-Path -LiteralPath $folder).ProviderPath
    $deployScript = @('Deploy-Application.ps1', 'Invoke-AppDeployToolkit.ps1' | Where-Object { Test-Path -LiteralPath (Join-Path $folder $_) -PathType Leaf }) | Select-Object -First 1
    if ($null -eq $deployScript) { throw 'The package folder has neither Deploy-Application.ps1 nor Invoke-AppDeployToolkit.ps1 in its root.' }
    $packageName = Split-Path -Path $folder -Leaf
    $resolved = Resolve-KNATRemoteOperationTarget -ComputerName $ComputerName -Configuration $Configuration
    if (-not $PSCmdlet.ShouldProcess($resolved.ComputerName, ('{0} package {1} ({2})' -f $DeploymentType, $packageName, $DeployMode))) { return }

    $arguments = @{ DeploymentType = $DeploymentType; DeployMode = $DeployMode; TimeoutMinutes = $TimeoutMinutes; KeepRemoteFiles = [bool]$KeepRemoteFiles }
    $outcome = Invoke-KNATRemoteSessionOperation -ComputerName $resolved.ComputerName -IsLocal $resolved.IsLocal `
        -Operation DeployPackage -LocalFolder $folder -Arguments $arguments -TimeoutSeconds ([math]::Min(14400, ($TimeoutMinutes * 60) + 600))
    $details = $outcome.Details
    $readDetail = { param ($Name) if ($null -eq $details -or $null -eq $details.PSObject.Properties[$Name]) { $null } else { $details.PSObject.Properties[$Name].Value } }
    $timedOut = [bool](& $readDetail 'TimedOut')
    $succeeded = (-not $timedOut -and $outcome.ExitCode -in @(0, 1641, 3010))
    $restart = ($outcome.ExitCode -in @(1641, 3010))
    $message = if ($timedOut) { "The deployment did not finish within $TimeoutMinutes minutes and was stopped." }
    elseif ($outcome.ExitCode -eq 0) { 'The deployment completed.' }
    elseif ($restart) { ('The deployment completed. A restart is needed to finish ({0}).' -f $outcome.ExitCode) }
    elseif ($outcome.ExitCode -eq 60008) { 'The toolkit could not start (60008). Check the toolkit log on the computer.' }
    else { ('The deployment ended with exit code {0}. See the toolkit log.' -f $outcome.ExitCode) }

    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Invoke-KNATPackageDeployment' `
            -Status $(if ($succeeded) { 'Succeeded' } else { 'Failed' }) -TargetCount 1 `
            -SucceededCount $(if ($succeeded) { 1 } else { 0 }) -FailedCount $(if ($succeeded) { 0 } else { 1 }) `
            -Message ('{0} of {1} on {2}: {3}' -f $DeploymentType, $packageName, $resolved.ComputerName, $message) `
            -Data @{ ComputerName = $resolved.ComputerName; Package = $packageName; DeploymentType = $DeploymentType; ExitCode = $outcome.ExitCode }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }

    $result = [pscustomobject]@{
        SchemaVersion   = '1.0'
        ComputerName    = $resolved.ComputerName
        Package         = $packageName
        DeploymentType  = $DeploymentType
        DeployMode      = $DeployMode
        ExitCode        = $outcome.ExitCode
        Succeeded       = $succeeded
        RestartRequired = $restart
        TimedOut        = $timedOut
        Message         = $message
        ToolkitLogPath  = & $readDetail 'ToolkitLogPath'
        StagedPath      = $(if ($succeeded -and -not $KeepRemoteFiles) { $null } else { $outcome.StagedPath })
        ToolkitLog      = [string]$outcome.Output
        DurationSeconds = & $readDetail 'DurationSeconds'
        CompletedAt     = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.PackageDeploymentResult')
    return $result
}
