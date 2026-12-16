function Invoke-KNATRemoteSessionOperation {
    <#
    .SYNOPSIS
        Runs one fixed KNAT operation on a computer over PowerShell remoting.

    .DESCRIPTION
        The only function that opens a PowerShell remoting session for the 0.24.0 commands
        (software uninstall, update package install, script run, file copy). Unit tests
        replace it, so no test changes a computer.

        Each operation is a fixed script block in this file. Values from the caller arrive
        as arguments, never as code. A local file given with -LocalFile is copied first to
        a new folder under the target's Windows\Temp (C:\Windows\Temp\KNAT-<id>), passed to
        the operation as Arguments.Path, and the folder is removed afterwards. CopyFile
        copies to Arguments.Destination instead and keeps the file there.

        For the computer KNAT runs on, the same script block runs in this process and no
        session is opened. The session uses the Windows identity of the KNAT session.

        Operations:
          UninstallSoftware     Arguments.DisplayName or Arguments.ProductCode. Finds exactly
                                one entry under the Uninstall registry keys and removes it
                                with msiexec /x (Windows Installer) or its QuietUninstallString.
          InstallUpdatePackage  Installs the staged .msu (wusa.exe) or .cab (dism.exe).
          RunScript             Runs the staged .ps1 with powershell.exe -File.
          CopyFile              Copies the file to Arguments.Destination (a folder) and checks
                                its SHA-256.
          RemoveUserProfiles    Runs the staged Remove-InactiveUserProfiles.ps1 (shipped in
                                Tools) with Arguments.Parameters and returns its log.
          DeployPackage         -LocalFolder: a PSAppDeployToolkit package. Runs
                                Deploy-Application.ps1 or Invoke-AppDeployToolkit.ps1 as SYSTEM
                                through a temporary scheduled task and returns the toolkit log.

        Returns a KNAT.RemoteSessionOutcome: ExitCode, Output, Details, and StagedPath.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,252})$')][string]$ComputerName,
        [Parameter(Mandatory)][bool]$IsLocal,
        [Parameter(Mandatory)][ValidateSet('UninstallSoftware', 'InstallUpdatePackage', 'RunScript', 'CopyFile', 'RemoveUserProfiles', 'DeployPackage')][string]$Operation,
        [AllowNull()][hashtable]$Arguments,
        [AllowNull()][string]$LocalFile,
        [AllowNull()][string]$LocalFolder,
        [ValidateRange(30, 14400)][int]$TimeoutSeconds = 1800
    )

    if ($null -eq $Arguments) { $Arguments = @{} }
    $operationBlocks = @{
        UninstallSoftware    = {
            param ([hashtable]$Arguments)
            $roots = @(
                'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
                'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
            )
            $found = New-Object System.Collections.Generic.List[object]
            foreach ($root in $roots) {
                if (-not (Test-Path -LiteralPath $root)) { continue }
                foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
                    $values = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
                    if ($null -eq $values) { continue }
                    $nameProperty = $values.PSObject.Properties['DisplayName']
                    $displayName = if ($null -eq $nameProperty) { '' } else { [string]$nameProperty.Value }
                    $match = $false
                    if (-not [string]::IsNullOrWhiteSpace([string]$Arguments['ProductCode'])) {
                        $match = [string]::Equals($key.PSChildName, [string]$Arguments['ProductCode'], [StringComparison]::OrdinalIgnoreCase)
                    }
                    elseif (-not [string]::IsNullOrWhiteSpace($displayName)) {
                        $match = [string]::Equals($displayName.Trim(), ([string]$Arguments['DisplayName']).Trim(), [StringComparison]::OrdinalIgnoreCase)
                    }
                    if ($match) { $found.Add([pscustomobject]@{ Key = $key; Values = $values; DisplayName = $displayName }) }
                }
            }
            if ($found.Count -eq 0) { throw 'No installed program matches that name or product code.' }
            if ($found.Count -gt 1) { throw ('{0} installed programs match. Use the product code from Installed software.' -f $found.Count) }
            $entry = $found[0]
            $readValue = { param ($Name) $p = $entry.Values.PSObject.Properties[$Name]; if ($null -eq $p) { $null } else { $p.Value } }
            $version = [string](& $readValue 'DisplayVersion')
            $isMsi = ([string](& $readValue 'WindowsInstaller') -eq '1') -and ($entry.Key.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$')
            if ($isMsi) {
                $commandText = 'msiexec.exe /x {0} /qn /norestart' -f $entry.Key.PSChildName
                $process = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\msiexec.exe') `
                    -ArgumentList ('/x {0} /qn /norestart' -f $entry.Key.PSChildName) -Wait -PassThru -WindowStyle Hidden
                $method = 'WindowsInstaller'
            }
            else {
                $commandText = [string](& $readValue 'QuietUninstallString')
                if ([string]::IsNullOrWhiteSpace($commandText)) {
                    throw ('{0} has no silent uninstall command. Remove it with its own uninstaller or with Software Center.' -f $entry.DisplayName)
                }
                $process = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\cmd.exe') `
                    -ArgumentList ('/d /s /c "{0}"' -f $commandText) -Wait -PassThru -WindowStyle Hidden
                $method = 'QuietUninstallString'
            }
            [pscustomobject]@{
                ExitCode = [int]$process.ExitCode
                Output   = ''
                Details  = [pscustomobject]@{ DisplayName = $entry.DisplayName; Version = $version; Method = $method; Command = $commandText }
            }
        }
        InstallUpdatePackage = {
            param ([hashtable]$Arguments)
            $path = [string]$Arguments['Path']
            if ($path -like '*.msu') {
                $process = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wusa.exe') `
                    -ArgumentList ('"{0}" /quiet /norestart' -f $path) -Wait -PassThru -WindowStyle Hidden
                $tool = 'wusa.exe'
            }
            else {
                $process = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\dism.exe') `
                    -ArgumentList ('/online /add-package /packagepath:"{0}" /quiet /norestart' -f $path) -Wait -PassThru -WindowStyle Hidden
                $tool = 'dism.exe'
            }
            [pscustomobject]@{ ExitCode = [int]$process.ExitCode; Output = ''; Details = [pscustomobject]@{ Tool = $tool } }
        }
        RunScript            = {
            param ([hashtable]$Arguments)
            $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $output = & $powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ([string]$Arguments['Path']) 2>&1 | Out-String
            [pscustomobject]@{ ExitCode = [int]$LASTEXITCODE; Output = $output; Details = $null }
        }
        CopyFile             = {
            param ([hashtable]$Arguments)
            $hash = (Get-FileHash -LiteralPath ([string]$Arguments['Path']) -Algorithm SHA256).Hash
            [pscustomobject]@{ ExitCode = 0; Output = ''; Details = [pscustomobject]@{ Sha256 = $hash } }
        }
        RemoveUserProfiles   = {
            param ([hashtable]$Arguments)
            try { Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction Stop } catch { }
            $logFolder = Join-Path $env:SystemRoot 'Logs\UserProfileCleanup'
            $logPath = Join-Path $logFolder ('UserProfileCleanup_{0}_KNAT.log' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
            $parameters = @{}
            foreach ($key in @($Arguments['Parameters'].Keys)) { $parameters[$key] = $Arguments['Parameters'][$key] }
            $parameters['LogPath'] = $logPath
            $parameters['Confirm'] = $false
            $summary = ''
            $exitCode = 0
            try {
                $summary = (@(& ([string]$Arguments['Path']) @parameters 3>$null 2>$null) | Where-Object { $_ -is [string] } | Select-Object -Last 1)
            }
            catch {
                $exitCode = 1
                $summary = $_.Exception.Message
            }
            $logText = ''
            if (Test-Path -LiteralPath $logPath -PathType Leaf) { $logText = [IO.File]::ReadAllText($logPath) }
            [pscustomobject]@{ ExitCode = $exitCode; Output = [string]$summary; Details = [pscustomobject]@{ LogPath = $logPath; LogText = $logText } }
        }
        DeployPackage        = {
            param ([hashtable]$Arguments)
            $packageFolder = [string]$Arguments['Path']
            Get-ChildItem -LiteralPath $packageFolder -File -Recurse -Force -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
            $scriptPath = $null
            foreach ($candidate in @('Deploy-Application.ps1', 'Invoke-AppDeployToolkit.ps1')) {
                $candidatePath = Join-Path $packageFolder $candidate
                if (Test-Path -LiteralPath $candidatePath -PathType Leaf) { $scriptPath = $candidatePath; break }
            }
            if ($null -eq $scriptPath) { throw 'The package has neither Deploy-Application.ps1 nor Invoke-AppDeployToolkit.ps1 in its root folder.' }
            $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $argumentLine = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -DeploymentType {1} -DeployMode {2}' -f $scriptPath, [string]$Arguments['DeploymentType'], [string]$Arguments['DeployMode']
            $timeoutMinutes = [int]$Arguments['TimeoutMinutes']
            $taskName = 'KNAT-Deploy-{0}' -f [guid]::NewGuid().ToString('N')
            $registered = $false
            $started = Get-Date
            $timedOut = $false
            $exitCode = 0
            try {
                $action = New-ScheduledTaskAction -Execute $powershell -Argument $argumentLine -WorkingDirectory $packageFolder
                $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
                $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes $timeoutMinutes) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
                $null = Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Settings $settings -Force
                $registered = $true
                $started = Get-Date
                Start-ScheduledTask -TaskName $taskName
                $clock = [Diagnostics.Stopwatch]::StartNew()
                while ($true) {
                    Start-Sleep -Seconds 2
                    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction Stop
                    $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction Stop
                    $hasRun = ($info.LastRunTime -ge $started.AddSeconds(-2))
                    if ($hasRun -and [string]$task.State -notin @('Running', 'Queued')) { break }
                    if ($clock.Elapsed.TotalMinutes -ge $timeoutMinutes) { $timedOut = $true; break }
                }
                if ($timedOut) {
                    Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
                    $exitCode = 1460
                }
                else {
                    $exitCode = [int64](Get-ScheduledTaskInfo -TaskName $taskName).LastTaskResult
                }
            }
            finally {
                if ($registered) { Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue }
            }
            # The toolkit log written by this run (PSAppDeployToolkit's default folders).
            $toolkitLog = $null
            foreach ($logFolder in @((Join-Path $env:SystemRoot 'Logs\Software'), (Join-Path $env:ProgramData 'USAF\Logs\Software'), (Join-Path $env:ProgramData 'Logs\Software'))) {
                if (-not (Test-Path -LiteralPath $logFolder -PathType Container)) { continue }
                $candidateLog = Get-ChildItem -LiteralPath $logFolder -File -Recurse -ErrorAction SilentlyContinue |
                    Where-Object { $_.LastWriteTime -ge $started.AddSeconds(-5) } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
                if ($null -ne $candidateLog -and ($null -eq $toolkitLog -or $candidateLog.LastWriteTime -gt $toolkitLog.LastWriteTime)) { $toolkitLog = $candidateLog }
            }
            $logTail = ''
            if ($null -ne $toolkitLog) { $logTail = (Get-Content -LiteralPath $toolkitLog.FullName -Tail 200 -ErrorAction SilentlyContinue | Out-String).TrimEnd() }
            [pscustomobject]@{
                ExitCode = [int]$exitCode
                Output   = $logTail
                Details  = [pscustomobject]@{
                    DeploymentScript = [IO.Path]::GetFileName($scriptPath)
                    TimedOut         = $timedOut
                    ToolkitLogPath   = $(if ($null -ne $toolkitLog) { $toolkitLog.FullName } else { $null })
                    DurationSeconds  = [int]((Get-Date) - $started).TotalSeconds
                }
            }
        }
    }
    $block = $operationBlocks[$Operation]

    $makeStageFolder = {
        $id = [guid]::NewGuid().ToString('N')
        $folder = Join-Path $env:SystemRoot ('Temp\KNAT-' + $id)
        $null = New-Item -Path $folder -ItemType Directory -Force -ErrorAction Stop
        $folder
    }
    $removeFolder = { param ([string]$Folder) Remove-Item -LiteralPath $Folder -Recurse -Force -ErrorAction SilentlyContinue }

    $stagedPath = $null
    $stageFolder = $null
    $outcome = $null
    $fileName = $null
    if (-not [string]::IsNullOrWhiteSpace($LocalFile)) {
        if (-not (Test-Path -LiteralPath $LocalFile -PathType Leaf)) { throw "The file '$LocalFile' was not found." }
        $fileName = [IO.Path]::GetFileName($LocalFile)
    }
    $hasFolder = -not [string]::IsNullOrWhiteSpace($LocalFolder)
    if ($hasFolder -and -not (Test-Path -LiteralPath $LocalFolder -PathType Container)) { throw "The folder '$LocalFolder' was not found." }
    $keepStage = ($Operation -eq 'DeployPackage' -and [bool]$Arguments['KeepRemoteFiles'])

    if ($IsLocal) {
        try {
            if ($null -ne $fileName) {
                if ($Operation -eq 'CopyFile') {
                    $destination = [string]$Arguments['Destination']
                    if (-not (Test-Path -LiteralPath $destination -PathType Container)) { $null = New-Item -Path $destination -ItemType Directory -Force -ErrorAction Stop }
                    $stagedPath = Join-Path $destination $fileName
                    Copy-Item -LiteralPath $LocalFile -Destination $stagedPath -Force -ErrorAction Stop
                }
                else {
                    $stageFolder = & $makeStageFolder
                    $stagedPath = Join-Path $stageFolder $fileName
                    Copy-Item -LiteralPath $LocalFile -Destination $stagedPath -Force -ErrorAction Stop
                }
                $Arguments['Path'] = $stagedPath
            }
            if ($hasFolder) {
                $stageFolder = & $makeStageFolder
                Copy-Item -Path (Join-Path $LocalFolder '*') -Destination $stageFolder -Recurse -Force -ErrorAction Stop
                $Arguments['Path'] = $stageFolder
            }
            $outcome = & $block $Arguments
        }
        finally {
            if ($null -ne $stageFolder -and -not ($keepStage -or ($hasFolder -and $null -ne $outcome -and [int]$outcome.ExitCode -notin @(0, 1641, 3010)))) { & $removeFolder $stageFolder }
        }
    }
    else {
        $timeoutMs = [int]([math]::Min([int]::MaxValue, [double]$TimeoutSeconds * 1000))
        $option = New-PSSessionOption -OpenTimeout 60000 -OperationTimeout $timeoutMs
        $session = New-PSSession -ComputerName $ComputerName -SessionOption $option -ErrorAction Stop
        try {
            if ($null -ne $fileName) {
                if ($Operation -eq 'CopyFile') {
                    $destination = [string]$Arguments['Destination']
                    Invoke-Command -Session $session -ErrorAction Stop -ArgumentList $destination -ScriptBlock {
                        param ($Folder)
                        if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { $null = New-Item -Path $Folder -ItemType Directory -Force -ErrorAction Stop }
                    }
                    $stagedPath = Join-Path $destination $fileName
                }
                else {
                    $stageFolder = Invoke-Command -Session $session -ScriptBlock $makeStageFolder -ErrorAction Stop
                    $stagedPath = Join-Path ([string]$stageFolder) $fileName
                }
                Copy-Item -LiteralPath $LocalFile -Destination $stagedPath -ToSession $session -Force -ErrorAction Stop
                $Arguments['Path'] = $stagedPath
            }
            if ($hasFolder) {
                $stageFolder = Invoke-Command -Session $session -ScriptBlock $makeStageFolder -ErrorAction Stop
                # A large package can break off once on a busy network; it is copied again once.
                try { Copy-Item -Path (Join-Path $LocalFolder '*') -Destination ([string]$stageFolder) -ToSession $session -Recurse -Force -ErrorAction Stop }
                catch { Copy-Item -Path (Join-Path $LocalFolder '*') -Destination ([string]$stageFolder) -ToSession $session -Recurse -Force -ErrorAction Stop }
                $Arguments['Path'] = [string]$stageFolder
            }
            $outcome = Invoke-Command -Session $session -ScriptBlock $block -ArgumentList $Arguments -ErrorAction Stop
        }
        finally {
            # A failed package deployment keeps its staged copy for troubleshooting.
            $failedDeployment = ($hasFolder -and $null -ne $outcome -and [int](@($outcome)[-1].ExitCode) -notin @(0, 1641, 3010))
            if ($null -ne $stageFolder -and -not ($keepStage -or $failedDeployment)) {
                try { Invoke-Command -Session $session -ScriptBlock $removeFolder -ArgumentList ([string]$stageFolder) -ErrorAction SilentlyContinue } catch { }
            }
            Remove-PSSession -Session $session -ErrorAction SilentlyContinue
        }
    }

    $first = @($outcome | Where-Object { $null -ne $_ -and $null -ne $_.PSObject.Properties['ExitCode'] }) | Select-Object -Last 1
    if ($null -eq $first) { throw "The $Operation operation returned no result." }
    $result = [pscustomobject]@{
        ExitCode   = [int]$first.ExitCode
        Output     = [string]$first.Output
        Details    = $first.Details
        StagedPath = $(if ($Operation -eq 'CopyFile') { $stagedPath } elseif ($hasFolder) { [string]$stageFolder } else { $null })
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.RemoteSessionOutcome')
    return $result
}
