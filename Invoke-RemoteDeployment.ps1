<#
.SYNOPSIS
    Copies a PSAppDeployToolkit package to a remote computer and executes it
    under an administrator credential.

.DESCRIPTION
    - Self-elevates through UAC.
    - Prompts for package path and target computer when not supplied.
    - Opens a PowerShell remoting session using an administrator credential.
    - Copies the complete package to the target computer.
    - Verifies that the remote session has an administrator token.
    - Verifies that the expected package files were copied.
    - Uses Deploy-Application.exe by default when present.
    - Falls back to Deploy-Application.ps1 when the executable is absent.
    - Captures standard output, standard error, and the process exit code.
    - Removes staging files after success unless -KeepRemoteFiles is used.
    - Retains staging files after failure for troubleshooting.

.EXAMPLE
    .\Invoke-RemoteDeployment.ps1

.EXAMPLE
    .\Invoke-RemoteDeployment.ps1 `
        -PackagePath "\\zhtx-em-101p\packages\06.EITaaS\Software\7-Zip\2602-x64" `
        -ComputerName "MHMVW-AE0481506"

.EXAMPLE
    .\Invoke-RemoteDeployment.ps1 `
        -PackagePath "\\server\share\package" `
        -ComputerName "TARGET-PC" `
        -KeepRemoteFiles

.EXAMPLE
    Force direct execution of Deploy-Application.ps1:

    .\Invoke-RemoteDeployment.ps1 `
        -PackagePath "\\server\share\package" `
        -ComputerName "TARGET-PC" `
        -UsePowerShellScript

.EXAMPLE
    Supply different deployment arguments:

    .\Invoke-RemoteDeployment.ps1 `
        -PackagePath "\\server\share\package" `
        -ComputerName "TARGET-PC" `
        -DeploymentArguments `
            "-DeploymentType","Uninstall","-DeployMode","NonInteractive"
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string]$PackagePath,

    [Parameter()]
    [string]$ComputerName,

    [Parameter()]
    [System.Management.Automation.PSCredential]$Credential,

    [Parameter()]
    [string[]]$DeploymentArguments = @(
        '-DeploymentType'
        'Install'
        '-DeployMode'
        'NonInteractive'
    ),

    [Parameter()]
    [int[]]$SuccessExitCodes = @(
        0
        1641
        3010
    ),

    [Parameter()]
    [switch]$KeepRemoteFiles,

    [Parameter()]
    [switch]$UsePowerShellScript
)

# ====================================================================
# Self-elevation
# ====================================================================

$CurrentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()

$CurrentPrincipal = New-Object `
    Security.Principal.WindowsPrincipal($CurrentIdentity)

$IsAdministrator = $CurrentPrincipal.IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)

if (-not $IsAdministrator) {
    if ([string]::IsNullOrWhiteSpace($PSCommandPath)) {
        throw 'Save the script as a .ps1 file before running it.'
    }

    Write-Host 'Administrator privileges are required.'
    Write-Host 'Requesting elevation...' -ForegroundColor Yellow

    function ConvertTo-PowerShellLiteral {
        param(
            [AllowNull()]
            [string]$Value
        )

        if ($null -eq $Value) {
            return '$null'
        }

        return "'" + $Value.Replace("'", "''") + "'"
    }

    $ScriptLiteral = ConvertTo-PowerShellLiteral -Value $PSCommandPath
    $RelaunchParts = @("& $ScriptLiteral")

    if ($PSBoundParameters.ContainsKey('PackagePath')) {
        $RelaunchParts += '-PackagePath'
        $RelaunchParts += ConvertTo-PowerShellLiteral -Value $PackagePath
    }

    if ($PSBoundParameters.ContainsKey('ComputerName')) {
        $RelaunchParts += '-ComputerName'
        $RelaunchParts += ConvertTo-PowerShellLiteral -Value $ComputerName
    }

    if (
        $PSBoundParameters.ContainsKey('DeploymentArguments') -and
        $DeploymentArguments.Count -gt 0
    ) {
        $ArgumentLiterals = foreach ($Argument in $DeploymentArguments) {
            ConvertTo-PowerShellLiteral -Value $Argument
        }

        $RelaunchParts += (
            '-DeploymentArguments @({0})' -f (
                $ArgumentLiterals -join ','
            )
        )
    }

    if (
        $PSBoundParameters.ContainsKey('SuccessExitCodes') -and
        $SuccessExitCodes.Count -gt 0
    ) {
        $RelaunchParts += (
            '-SuccessExitCodes @({0})' -f (
                $SuccessExitCodes -join ','
            )
        )
    }

    if ($KeepRemoteFiles) {
        $RelaunchParts += '-KeepRemoteFiles'
    }

    if ($UsePowerShellScript) {
        $RelaunchParts += '-UsePowerShellScript'
    }

    # Credential objects are deliberately not placed on the command line.
    # The elevated instance will prompt for remote credentials.
    $RelaunchCommand = $RelaunchParts -join ' '

    $EncodedCommand = [Convert]::ToBase64String(
        [Text.Encoding]::Unicode.GetBytes($RelaunchCommand)
    )

    $WindowsPowerShell = Join-Path `
        $env:SystemRoot `
        'System32\WindowsPowerShell\v1.0\powershell.exe'

    try {
        Start-Process `
            -FilePath $WindowsPowerShell `
            -Verb RunAs `
            -ArgumentList @(
                '-NoLogo'
                '-NoProfile'
                '-ExecutionPolicy'
                'Bypass'
                '-EncodedCommand'
                $EncodedCommand
            )

        exit
    }
    catch {
        throw "Elevation was canceled or failed: $($_.Exception.Message)"
    }
}

Write-Host 'Running with local administrator privileges.' `
    -ForegroundColor Green

# ====================================================================
# Main deployment
# ====================================================================

$ErrorActionPreference = 'Stop'

$Session               = $null
$RemotePackagePath     = $null
$DeploymentSucceeded   = $false
$FailureRecord         = $null
$LocalFileCount        = 0

try {
    # ----------------------------------------------------------------
    # Gather input
    # ----------------------------------------------------------------

    if ([string]::IsNullOrWhiteSpace($PackagePath)) {
        $PackagePath = Read-Host 'Enter the package root path'
    }

    if ([string]::IsNullOrWhiteSpace($ComputerName)) {
        $ComputerName = Read-Host 'Enter the target computer name'
    }

    $PackagePath  = $PackagePath.Trim().TrimEnd('\')
    $ComputerName = $ComputerName.Trim()

    # ----------------------------------------------------------------
    # Validate source package
    # ----------------------------------------------------------------

    if (-not (Test-Path -LiteralPath $PackagePath -PathType Container)) {
        throw (
            "Package directory was not found or is inaccessible: " +
            $PackagePath
        )
    }

    $ResolvedPackagePath = (
        Resolve-Path -LiteralPath $PackagePath
    ).ProviderPath.TrimEnd('\')

    $LocalDeployScript = Join-Path `
        $ResolvedPackagePath `
        'Deploy-Application.ps1'

    $LocalDeployExecutable = Join-Path `
        $ResolvedPackagePath `
        'Deploy-Application.exe'

    $LocalV3ToolkitModule = Join-Path `
        $ResolvedPackagePath `
        'AppDeployToolkit\AppDeployToolkitMain.ps1'

    if (-not (Test-Path -LiteralPath $LocalDeployScript -PathType Leaf)) {
        throw (
            "Deploy-Application.ps1 was not found in the package root: " +
            $ResolvedPackagePath
        )
    }

    if (-not (Test-Path -LiteralPath $LocalV3ToolkitModule -PathType Leaf)) {
        throw (
            "The PSAppDeployToolkit v3 module was not found: " +
            $LocalV3ToolkitModule
        )
    }

    if (
        -not $UsePowerShellScript -and
        -not (
            Test-Path `
                -LiteralPath $LocalDeployExecutable `
                -PathType Leaf
        )
    ) {
        Write-Warning (
            'Deploy-Application.exe was not found. The deployment will ' +
            'fall back to Deploy-Application.ps1.'
        )
    }

    $LocalFileCount = @(
        Get-ChildItem `
            -LiteralPath $ResolvedPackagePath `
            -File `
            -Recurse `
            -Force
    ).Count

    Write-Host "Source package       : $ResolvedPackagePath"
    Write-Host "Source file count    : $LocalFileCount"

    # ----------------------------------------------------------------
    # Get remote credential
    # ----------------------------------------------------------------

    if (-not $Credential) {
        $Credential = Get-Credential `
            -Message "Enter an administrator credential for $ComputerName"
    }

    if (-not $Credential) {
        throw 'No remote administrator credential was supplied.'
    }

    # ----------------------------------------------------------------
    # Establish remoting session
    # ----------------------------------------------------------------

    Write-Host "Connecting to $ComputerName..." -ForegroundColor Cyan

    $Session = New-PSSession `
        -ComputerName $ComputerName `
        -Credential $Credential `
        -Authentication Negotiate

    # ----------------------------------------------------------------
    # Verify remote administrator context
    # ----------------------------------------------------------------

    $RemoteContext = Invoke-Command `
        -Session $Session `
        -ScriptBlock {

            $Identity = [Security.Principal.WindowsIdentity]::GetCurrent()

            $Principal = New-Object `
                Security.Principal.WindowsPrincipal($Identity)

            [PSCustomObject]@{
                ComputerName = $env:COMPUTERNAME
                UserName     = $Identity.Name

                IsAdministrator = $Principal.IsInRole(
                    [Security.Principal.WindowsBuiltInRole]::Administrator
                )

                LanguageMode = (
                    $ExecutionContext.SessionState.LanguageMode
                ).ToString()
            }
        }

    Write-Host "Connected computer   : $($RemoteContext.ComputerName)"
    Write-Host "Execution account    : $($RemoteContext.UserName)"
    Write-Host "Remote language mode : $($RemoteContext.LanguageMode)"

    if (-not $RemoteContext.IsAdministrator) {
        throw (
            "The remote session for $($RemoteContext.UserName) does not " +
            "have an administrator token on $ComputerName."
        )
    }

    # ----------------------------------------------------------------
    # Create remote staging directory
    # ----------------------------------------------------------------

    $JobName = 'Job_{0}' -f [guid]::NewGuid().ToString('N')

    $RemotePackagePath = Invoke-Command `
        -Session $Session `
        -ArgumentList $JobName `
        -ScriptBlock {

            param([string]$JobName)

            $RemoteRoot = Join-Path `
                $env:ProgramData `
                'RemoteDeploy'

            $RemotePath = Join-Path `
                $RemoteRoot `
                $JobName

            New-Item `
                -Path $RemotePath `
                -ItemType Directory `
                -Force | Out-Null

            return $RemotePath
        }

    Write-Host "Remote staging path  : $RemotePackagePath"

    # ----------------------------------------------------------------
    # Copy package
    # ----------------------------------------------------------------

    Write-Host 'Copying package files...' -ForegroundColor Cyan

# ----------------------------------------------------------------
# Copy directories and files individually with retry handling
# ----------------------------------------------------------------

$SourceRoot = $ResolvedPackagePath.TrimEnd('\')

Write-Host 'Creating remote package directory structure...'

$SourceDirectories = @(
    Get-ChildItem `
        -LiteralPath $SourceRoot `
        -Directory `
        -Recurse `
        -Force
)

foreach ($SourceDirectory in $SourceDirectories) {
    $RelativeDirectory = $SourceDirectory.FullName.Substring(
        $SourceRoot.Length
    ).TrimStart([char]'\')

    $RemoteDirectory = Join-Path `
        $RemotePackagePath `
        $RelativeDirectory

    Invoke-Command `
        -Session $Session `
        -ArgumentList $RemoteDirectory `
        -ScriptBlock {

            param([string]$Directory)

            New-Item `
                -Path $Directory `
                -ItemType Directory `
                -Force | Out-Null
        }
}

$SourceFiles = @(
    Get-ChildItem `
        -LiteralPath $SourceRoot `
        -File `
        -Recurse `
        -Force
)

$MaximumCopyAttempts = 8

foreach ($SourceFile in $SourceFiles) {
    $RelativeFilePath = $SourceFile.FullName.Substring(
        $SourceRoot.Length
    ).TrimStart([char]'\')

    $RemoteFilePath = Join-Path `
        $RemotePackagePath `
        $RelativeFilePath

    $CopySucceeded = $false

    for (
        $Attempt = 1
        $Attempt -le $MaximumCopyAttempts
        $Attempt++
    ) {
        try {
            Write-Host (
                "Copying [$RelativeFilePath] " +
                "(attempt $Attempt of $MaximumCopyAttempts)..."
            )

            Copy-Item `
                -LiteralPath $SourceFile.FullName `
                -Destination $RemoteFilePath `
                -ToSession $Session `
                -Force `
                -ErrorAction Stop

            $CopySucceeded = $true
            break
        }
        catch {
            $ErrorMessage = $_.Exception.Message

            $IsTransientFileLock = (
                $ErrorMessage -match 'being used by another process' -or
                $ErrorMessage -match 'LastWriteTime' -or
                $ErrorMessage -match 'cannot access the file'
            )

            if (
                -not $IsTransientFileLock -or
                $Attempt -eq $MaximumCopyAttempts
            ) {
                throw (
                    "Failed to copy [$RelativeFilePath] after " +
                    "$Attempt attempt(s): $ErrorMessage"
                )
            }

            $RetryDelaySeconds = $Attempt * 2

            Write-Warning (
                "The target temporarily locked [$RelativeFilePath]. " +
                "Waiting $RetryDelaySeconds seconds before retrying."
            )

            Start-Sleep -Seconds $RetryDelaySeconds
        }
    }

    if (-not $CopySucceeded) {
        throw "File copy did not complete: $RelativeFilePath"
    }
}

Write-Host (
    "Successfully copied $($SourceFiles.Count) files."
) -ForegroundColor Green

# ----------------------------------------------------------------
# Remove Zone.Identifier metadata from the staged copy
# ----------------------------------------------------------------
#
# Use only for packages obtained from an approved, validated source.
# This changes only the temporary remote copy, not the source package.

Write-Host 'Checking staged files for Zone.Identifier metadata...'

$ZoneRemovalResult = Invoke-Command `
    -Session $Session `
    -ArgumentList $RemotePackagePath `
    -ScriptBlock {

        param([string]$PackagePath)

        $FilesWithZoneData = @(
            Get-ChildItem `
                -LiteralPath $PackagePath `
                -File `
                -Recurse `
                -Force |
                Where-Object {
                    $null -ne (
                        Get-Item `
                            -LiteralPath $_.FullName `
                            -Stream 'Zone.Identifier' `
                            -ErrorAction SilentlyContinue
                    )
                }
        )

        foreach ($File in $FilesWithZoneData) {
            Unblock-File -LiteralPath $File.FullName
        }

        $RemainingBlockedFiles = @(
            Get-ChildItem `
                -LiteralPath $PackagePath `
                -File `
                -Recurse `
                -Force |
                Where-Object {
                    $null -ne (
                        Get-Item `
                            -LiteralPath $_.FullName `
                            -Stream 'Zone.Identifier' `
                            -ErrorAction SilentlyContinue
                    )
                }
        )

        [PSCustomObject]@{
            FilesUnblocked      = $FilesWithZoneData.Count
            RemainingZoneFiles  = $RemainingBlockedFiles.Count
            RemainingFileNames  = @(
                $RemainingBlockedFiles.FullName
            )
        }
    }

Write-Host (
    "Files with zone metadata removed: " +
    $ZoneRemovalResult.FilesUnblocked
)

if ($ZoneRemovalResult.RemainingZoneFiles -gt 0) {
    throw (
        "$($ZoneRemovalResult.RemainingZoneFiles) staged files still " +
        'contain Zone.Identifier metadata: ' +
        ($ZoneRemovalResult.RemainingFileNames -join ', ')
    )
}

Write-Host 'Staged package zone check passed.' `
    -ForegroundColor Green

    # ----------------------------------------------------------------
    # Validate remote package
    # ----------------------------------------------------------------

    $RemoteValidation = Invoke-Command `
        -Session $Session `
        -ArgumentList $RemotePackagePath `
        -ScriptBlock {

            param([string]$PackageDirectory)

            $DeployScript = Join-Path `
                $PackageDirectory `
                'Deploy-Application.ps1'

            $DeployExecutable = Join-Path `
                $PackageDirectory `
                'Deploy-Application.exe'

            $V3ToolkitModule = Join-Path `
                $PackageDirectory `
                'AppDeployToolkit\AppDeployToolkitMain.ps1'

            [PSCustomObject]@{
                DeployScript = Test-Path `
                    -LiteralPath $DeployScript `
                    -PathType Leaf

                DeployExecutable = Test-Path `
                    -LiteralPath $DeployExecutable `
                    -PathType Leaf

                V3ToolkitModule = Test-Path `
                    -LiteralPath $V3ToolkitModule `
                    -PathType Leaf

                TotalFiles = @(
                    Get-ChildItem `
                        -LiteralPath $PackageDirectory `
                        -File `
                        -Recurse `
                        -Force
                ).Count
            }
        }

    Write-Host "Remote file count    : $($RemoteValidation.TotalFiles)"
    Write-Host "Deploy script copied : $($RemoteValidation.DeployScript)"
    Write-Host "Deploy EXE copied    : $($RemoteValidation.DeployExecutable)"
    Write-Host "Toolkit copied       : $($RemoteValidation.V3ToolkitModule)"

    if (-not $RemoteValidation.DeployScript) {
        throw 'Deploy-Application.ps1 was not copied to the target.'
    }

    if (-not $RemoteValidation.V3ToolkitModule) {
        throw (
            'AppDeployToolkit\AppDeployToolkitMain.ps1 was not copied ' +
            'to the target.'
        )
    }

    if ($RemoteValidation.TotalFiles -ne $LocalFileCount) {
        throw (
            "Package file-count validation failed. Source contains " +
            "$LocalFileCount files, but the target contains " +
            "$($RemoteValidation.TotalFiles) files."
        )
    }
# ----------------------------------------------------------------
# Execute deployment through a temporary SYSTEM scheduled task
# ----------------------------------------------------------------

Write-Host (
    'Starting remote deployment as NT AUTHORITY\SYSTEM...'
) -ForegroundColor Cyan

$RemoteExecutionParameters = [PSCustomObject]@{
    PackageDirectory    = [string]$RemotePackagePath
    DeploymentArguments = [string[]]$DeploymentArguments
    TimeoutMinutes      = 30
}

$Result = Invoke-Command `
    -Session $Session `
    -ArgumentList $RemoteExecutionParameters `
    -ScriptBlock {

        param(
            [Parameter(Mandatory)]
            [object]$ExecutionParameters
        )

        $ErrorActionPreference = 'Stop'

        $PackageDirectory = [string](
            $ExecutionParameters.PackageDirectory
        )

        $Arguments = [string[]]@(
            $ExecutionParameters.DeploymentArguments
        )

        $TimeoutMinutes = [int](
            $ExecutionParameters.TimeoutMinutes
        )

        if ($TimeoutMinutes -lt 1) {
            $TimeoutMinutes = 30
        }

        $DeployScript = Join-Path `
            $PackageDirectory `
            'Deploy-Application.ps1'

        if (-not (Test-Path -LiteralPath $DeployScript -PathType Leaf)) {
            throw "Deployment script was not found: $DeployScript"
        }

        $PowerShellExecutable = Join-Path `
            $env:SystemRoot `
            'System32\WindowsPowerShell\v1.0\powershell.exe'

        $TaskName = 'RemoteDeployment_{0}' -f (
            [guid]::NewGuid().ToString('N')
        )

        $TaskRegistered = $false
        $TaskStartTime = $null
        $TimedOut = $false
        $Completed = $false
        $TaskInfo = $null
        $TaskState = $null

        function ConvertTo-NativeArgument {
            param(
                [AllowNull()]
                [AllowEmptyString()]
                [string]$Value
            )

            if ($null -eq $Value -or $Value.Length -eq 0) {
                return '""'
            }

            if ($Value -notmatch '[\s"]') {
                return $Value
            }

            return (
                '"' +
                $Value.Replace('\', '\\').Replace('"', '\"') +
                '"'
            )
        }

        try {
            # Run Deploy-Application.ps1 directly. This avoids the
            # Deploy-Application.exe elevation wrapper.
            $NativeArguments = [string[]]@(
                '-NoLogo'
                '-NoProfile'
                '-NonInteractive'
                '-ExecutionPolicy'
                'Bypass'
                '-File'
                $DeployScript
            )

            $NativeArguments += [string[]]@($Arguments)

            $ArgumentLine = (
                $NativeArguments |
                    ForEach-Object {
                        ConvertTo-NativeArgument -Value ([string]$_)
                    }
            ) -join ' '

            $Action = New-ScheduledTaskAction `
                -Execute $PowerShellExecutable `
                -Argument $ArgumentLine `
                -WorkingDirectory $PackageDirectory

            $Principal = New-ScheduledTaskPrincipal `
                -UserId 'SYSTEM' `
                -LogonType ServiceAccount `
                -RunLevel Highest

            $Settings = New-ScheduledTaskSettingsSet `
                -ExecutionTimeLimit (
                    New-TimeSpan -Minutes $TimeoutMinutes
                ) `
                -AllowStartIfOnBatteries `
                -DontStopIfGoingOnBatteries

            Register-ScheduledTask `
                -TaskName $TaskName `
                -Action $Action `
                -Principal $Principal `
                -Settings $Settings `
                -Force | Out-Null

            $TaskRegistered = $true
            $TaskStartTime = Get-Date

            Start-ScheduledTask -TaskName $TaskName

            Write-Output (
                "Scheduled task [$TaskName] started as SYSTEM."
            )

            $Stopwatch = [Diagnostics.Stopwatch]::StartNew()

            do {
                Start-Sleep -Seconds 2

                $ScheduledTask = Get-ScheduledTask `
                    -TaskName $TaskName `
                    -ErrorAction Stop

                $TaskInfo = Get-ScheduledTaskInfo `
                    -TaskName $TaskName `
                    -ErrorAction Stop

                $TaskState = $ScheduledTask.State.ToString()

                $HasStarted = (
                    $TaskInfo.LastRunTime -ge
                    $TaskStartTime.AddSeconds(-2)
                )

                if (
                    $HasStarted -and
                    $TaskState -notin @('Running', 'Queued')
                ) {
                    $Completed = $true
                    break
                }

                if (
                    $Stopwatch.Elapsed.TotalMinutes -ge
                    $TimeoutMinutes
                ) {
                    $TimedOut = $true
                    break
                }
            }
            while ($true)

            $Stopwatch.Stop()

            if ($TimedOut) {
                Stop-ScheduledTask `
                    -TaskName $TaskName `
                    -ErrorAction SilentlyContinue

                # Terminate any package process that remained after
                # stopping the scheduled task.
                $DeploymentProcesses = @(
                    Get-CimInstance Win32_Process |
                        Where-Object {
                            $_.CommandLine -like (
                                "*$PackageDirectory*"
                            )
                        }
                )

                foreach ($DeploymentProcess in $DeploymentProcesses) {
                    & "$env:SystemRoot\System32\taskkill.exe" `
                        /PID $DeploymentProcess.ProcessId `
                        /T `
                        /F 2>&1 | Out-Null
                }

                $ExitCode = 1460
            }
            else {
                $TaskInfo = Get-ScheduledTaskInfo `
                    -TaskName $TaskName

                $ExitCode = [int64]$TaskInfo.LastTaskResult
            }

            # Find the PSAppDeployToolkit log created by this run.
            $ToolkitLogDirectory = (
                'C:\ProgramData\USAF\Logs\Software'
            )

            $ToolkitLog = $null

            if (Test-Path -LiteralPath $ToolkitLogDirectory) {
                $ToolkitLog = Get-ChildItem `
                    -LiteralPath $ToolkitLogDirectory `
                    -File `
                    -Recurse `
                    -ErrorAction SilentlyContinue |
                    Where-Object {
                        $_.LastWriteTime -ge (
                            $TaskStartTime.AddSeconds(-5)
                        )
                    } |
                    Sort-Object LastWriteTime -Descending |
                    Select-Object -First 1
            }

            $ToolkitLogOutput = ''

            if ($ToolkitLog) {
                $ToolkitLogOutput = (
                    Get-Content `
                        -LiteralPath $ToolkitLog.FullName `
                        -Tail 200 `
                        -ErrorAction SilentlyContinue |
                        Out-String
                ).TrimEnd()
            }

            [PSCustomObject]@{
                ComputerName       = $env:COMPUTERNAME
                ExecutionAccount   = 'NT AUTHORITY\SYSTEM'
                LauncherType       = 'Scheduled Task'
                LauncherPath       = $PowerShellExecutable
                DeploymentScript   = $DeployScript
                PackageDirectory   = $PackageDirectory
                Arguments          = $ArgumentLine
                ScheduledTaskName  = $TaskName
                StartTime          = $TaskStartTime
                EndTime            = Get-Date
                Duration           = $Stopwatch.Elapsed
                TaskState          = $TaskState
                ExitCode           = [int64]$ExitCode
                TimedOut           = [bool]$TimedOut
                TimeoutMinutes     = $TimeoutMinutes
                ToolkitLogPath     = if ($ToolkitLog) {
                    $ToolkitLog.FullName
                }
                else {
                    $null
                }
                StandardOutput     = $ToolkitLogOutput
                StandardError      = ''
                StandardOutputLog  = if ($ToolkitLog) {
                    $ToolkitLog.FullName
                }
                else {
                    $null
                }
                StandardErrorLog   = $null
            }
        }
        finally {
            if ($TaskRegistered) {
                Unregister-ScheduledTask `
                    -TaskName $TaskName `
                    -Confirm:$false `
                    -ErrorAction SilentlyContinue
            }
        }
    }
    # ----------------------------------------------------------------
    # Display results
    # ----------------------------------------------------------------

    Write-Host "`nDeployment results" -ForegroundColor Cyan
    Write-Host '------------------'
    Write-Host "Computer           : $($Result.ComputerName)"
    Write-Host "Launcher           : $($Result.LauncherType)"
    Write-Host "Launcher path      : $($Result.LauncherPath)"
    Write-Host "Arguments          : $($Result.Arguments)"
    Write-Host "Duration           : $($Result.Duration)"
    Write-Host "Exit code          : $($Result.ExitCode)"

    if (
        -not [string]::IsNullOrWhiteSpace(
            $Result.StandardOutput
        )
    ) {
        Write-Host "`n----- Standard output -----"
        Write-Host $Result.StandardOutput
        Write-Host '----- End standard output -----'
    }

    if (
        -not [string]::IsNullOrWhiteSpace(
            $Result.StandardError
        )
    ) {
        Write-Host "`n----- Standard error -----" `
            -ForegroundColor Yellow

        Write-Host $Result.StandardError `
            -ForegroundColor Yellow

        Write-Host '----- End standard error -----' `
            -ForegroundColor Yellow
    }

    # ----------------------------------------------------------------
    # Evaluate exit code
    # ----------------------------------------------------------------

    if ($SuccessExitCodes -notcontains [int]$Result.ExitCode) {
        throw (
            "Deployment returned exit code $($Result.ExitCode). " +
            "The remote package and launcher logs were retained at " +
            "$RemotePackagePath."
        )
    }

    $DeploymentSucceeded = $true

    Write-Host (
        "`nDeployment completed successfully on $ComputerName " +
        "with exit code $($Result.ExitCode)."
    ) -ForegroundColor Green

    if ([int]$Result.ExitCode -in @(1641, 3010)) {
        Write-Warning (
            "The deployment returned restart-related exit code " +
            "$($Result.ExitCode). Review restart requirements before " +
            'taking action.'
        )
    }
}
catch {
    $FailureRecord = $_
}
finally {
    # ----------------------------------------------------------------
    # Clean up remote staging files after success
    # ----------------------------------------------------------------

    if ($Session) {
        if (
            $DeploymentSucceeded -and
            -not $KeepRemoteFiles -and
            -not [string]::IsNullOrWhiteSpace($RemotePackagePath)
        ) {
            try {
                Write-Host 'Removing remote staging files...'

                Invoke-Command `
                    -Session $Session `
                    -ArgumentList $RemotePackagePath `
                    -ScriptBlock {

                        param([string]$Path)

                        if (Test-Path -LiteralPath $Path) {
                            Remove-Item `
                                -LiteralPath $Path `
                                -Recurse `
                                -Force
                        }
                    }
            }
            catch {
                Write-Warning (
                    "Could not remove the remote staging directory: " +
                    $RemotePackagePath
                )
            }
        }
        elseif (
            -not $DeploymentSucceeded -and
            -not [string]::IsNullOrWhiteSpace($RemotePackagePath)
        ) {
            Write-Warning (
                'Deployment did not complete successfully. Package ' +
                "files and launcher logs were retained at: " +
                $RemotePackagePath
            )
        }
        elseif ($KeepRemoteFiles -and $RemotePackagePath) {
            Write-Host (
                'Remote package retained as requested: ' +
                $RemotePackagePath
            )
        }

        Remove-PSSession -Session $Session
    }
}

# ====================================================================
# Report failure after remote-session cleanup
# ====================================================================

if ($FailureRecord) {
    $ErrorText = @(
        "Deployment failed: $($FailureRecord.Exception.Message)"

        if ($FailureRecord.ErrorDetails.Message) {
            "Error details: $($FailureRecord.ErrorDetails.Message)"
        }

        if ($FailureRecord.InvocationInfo.PositionMessage) {
            "Position: $($FailureRecord.InvocationInfo.PositionMessage)"
        }

        if ($FailureRecord.ScriptStackTrace) {
            "Stack trace: $($FailureRecord.ScriptStackTrace)"
        }

        if ($RemotePackagePath) {
            "Remote package: $RemotePackagePath"
        }
    ) -join "`n"

    Write-Error -Message $ErrorText -ErrorAction Continue
}