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

        Returns a KNAT.RemoteSessionOutcome: ExitCode, Output, Details, and StagedPath.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,252})$')][string]$ComputerName,
        [Parameter(Mandatory)][bool]$IsLocal,
        [Parameter(Mandatory)][ValidateSet('UninstallSoftware', 'InstallUpdatePackage', 'RunScript', 'CopyFile')][string]$Operation,
        [AllowNull()][hashtable]$Arguments,
        [AllowNull()][string]$LocalFile,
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
    $fileName = $null
    if (-not [string]::IsNullOrWhiteSpace($LocalFile)) {
        if (-not (Test-Path -LiteralPath $LocalFile -PathType Leaf)) { throw "The file '$LocalFile' was not found." }
        $fileName = [IO.Path]::GetFileName($LocalFile)
    }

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
            $outcome = & $block $Arguments
        }
        finally {
            if ($null -ne $stageFolder) { & $removeFolder $stageFolder }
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
            $outcome = Invoke-Command -Session $session -ScriptBlock $block -ArgumentList $Arguments -ErrorAction Stop
        }
        finally {
            if ($null -ne $stageFolder) {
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
        StagedPath = $(if ($Operation -eq 'CopyFile') { $stagedPath } else { $null })
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.RemoteSessionOutcome')
    return $result
}
