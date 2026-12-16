function Install-KNATUpdatePackage {
    <#
    .SYNOPSIS
        Installs a Windows update package (.msu or .cab) on a computer.

    .DESCRIPTION
        Copies the package from this computer to a new folder under the target's
        Windows\Temp, installs it silently without a restart (.msu with wusa.exe /quiet
        /norestart, .cab with dism.exe /online /add-package /quiet /norestart), and removes
        the copy. Use Find-KNATUpdateCatalog and Save-KNATUpdateCatalogFile to get a package
        from the Microsoft Update Catalog, or give a package you downloaded yourself.

        The command runs over PowerShell remoting and needs an elevated session of an
        administrative account. It does not restart the computer; RestartRequired says when a
        restart is needed. One ToolInvoked event is written to the KNAT application log.

    .PARAMETER Path
        The .msu or .cab file on this computer.

    .OUTPUTS
        KNAT.UpdateInstallResult: ComputerName, PackageName, Sha256, Tool, ExitCode,
        Succeeded, RestartRequired, Message, CompletedAt.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [Parameter(Mandatory, Position = 1)][ValidateNotNullOrEmpty()][string]$Path,
        [ValidateRange(60, 14400)][int]$TimeoutSeconds = 3600,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    $fullPath = [IO.Path]::GetFullPath($Path)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) { throw "The update package '$Path' was not found." }
    $extension = [IO.Path]::GetExtension($fullPath).ToLowerInvariant()
    if ($extension -notin @('.msu', '.cab')) { throw 'An update package must be an .msu or .cab file.' }
    $packageName = [IO.Path]::GetFileName($fullPath)
    if ($packageName -notmatch '^[A-Za-z0-9._ ()+-]{1,200}$') { throw "The package file name '$packageName' contains characters KNAT does not pass to an installer." }
    $resolved = Resolve-KNATRemoteOperationTarget -ComputerName $ComputerName -Configuration $Configuration
    if (-not $PSCmdlet.ShouldProcess($resolved.ComputerName, ('Install update package {0}' -f $packageName))) { return }

    $sha256 = (Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash
    $outcome = Invoke-KNATRemoteSessionOperation -ComputerName $resolved.ComputerName -IsLocal $resolved.IsLocal `
        -Operation InstallUpdatePackage -LocalFile $fullPath -TimeoutSeconds $TimeoutSeconds
    $exit = ConvertTo-KNATInstallerExitText -ExitCode $outcome.ExitCode
    $tool = if ($null -ne $outcome.Details -and $null -ne $outcome.Details.PSObject.Properties['Tool']) { [string]$outcome.Details.Tool } else { $null }

    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Install-KNATUpdatePackage' `
            -Status $(if ($exit.Succeeded) { 'Succeeded' } else { 'Failed' }) -TargetCount 1 `
            -SucceededCount $(if ($exit.Succeeded) { 1 } else { 0 }) -FailedCount $(if ($exit.Succeeded) { 0 } else { 1 }) `
            -Message ('Install of {0} on {1}: {2}' -f $packageName, $resolved.ComputerName, $exit.Text) `
            -Data @{ ComputerName = $resolved.ComputerName; PackageName = $packageName; Sha256 = $sha256; ExitCode = $outcome.ExitCode }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }

    $result = [pscustomobject]@{
        SchemaVersion   = '1.0'
        ComputerName    = $resolved.ComputerName
        PackageName     = $packageName
        Sha256          = $sha256
        Tool            = $tool
        ExitCode        = $outcome.ExitCode
        Succeeded       = $exit.Succeeded
        RestartRequired = $exit.RestartRequired
        Message         = $exit.Text
        CompletedAt     = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.UpdateInstallResult')
    return $result
}
