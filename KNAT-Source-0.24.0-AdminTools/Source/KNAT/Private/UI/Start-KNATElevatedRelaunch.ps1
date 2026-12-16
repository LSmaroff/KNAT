function Start-KNATElevatedRelaunch {
    <#
    .SYNOPSIS
        Starts KNAT again as administrator (the Windows elevation prompt), in GUI mode.

    .DESCRIPTION
        Used by the GUI on an admin account that is not elevated. It starts the same PowerShell
        host that is running KNAT, with the "runas" verb, on the package launcher
        (Launcher\KNAT.ps1) and this module's manifest. When the launcher is not beside the
        module (a module-only installation), it imports the manifest and calls Start-KNAT.

        The process-scope execution policy of this process, when one is set, is passed on so
        the new process starts the same way this one did; no other policy is added.

        Windows asks the operator to confirm. Declining the prompt throws
        KNAT_ELEVATION_DECLINED and nothing is started. The caller closes the current window
        only after this function returns.

    .OUTPUTS
        KNAT.ElevatedRelaunch: HostExecutable, Arguments, ProcessId, StartedAt.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ()

    $manifestPath = Join-Path -Path $script:KNATModuleRoot -ChildPath 'KNAT.psd1'
    $packageRoot = Split-Path -Path (Split-Path -Path $script:KNATModuleRoot -Parent) -Parent
    $launcherPath = $null
    if (-not [string]::IsNullOrWhiteSpace($packageRoot)) {
        $candidate = Join-Path -Path $packageRoot -ChildPath 'Launcher\KNAT.ps1'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $launcherPath = $candidate }
    }

    # Only a PowerShell host is restarted; anything else (an editor that hosts PowerShell)
    # falls back to Windows PowerShell.
    $hostPath = [string][Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    $hostName = [IO.Path]::GetFileName($hostPath)
    if ($hostName -ne 'powershell.exe' -and $hostName -ne 'pwsh.exe') {
        $hostPath = Join-Path -Path ([Environment]::GetFolderPath('System')) -ChildPath 'WindowsPowerShell\v1.0\powershell.exe'
    }

    $quote = {
        param([Parameter(Mandatory)][string]$Value)
        # Windows command-line quoting for a path: paths cannot contain a double quote.
        if ($Value.Contains('"')) { throw "The path contains a double quote and cannot be passed to PowerShell: $Value" }
        return '"{0}"' -f $Value
    }
    $arguments = New-Object 'System.Collections.Generic.List[string]'
    $arguments.Add('-NoProfile')
    $processPolicy = [string](Get-ExecutionPolicy -Scope Process)
    if (-not [string]::IsNullOrWhiteSpace($processPolicy) -and $processPolicy -ne 'Undefined') {
        $arguments.Add('-ExecutionPolicy')
        $arguments.Add($processPolicy)
    }
    if ($null -ne $launcherPath) {
        $arguments.Add('-File')
        $arguments.Add((& $quote $launcherPath))
        $arguments.Add('-Mode')
        $arguments.Add('Gui')
        $arguments.Add('-ModulePath')
        $arguments.Add((& $quote $manifestPath))
    }
    else {
        $literalManifest = $manifestPath.Replace("'", "''")
        $arguments.Add('-Command')
        $arguments.Add((& $quote ("Import-Module -Name '{0}' -Force; Start-KNAT -Mode Gui" -f $literalManifest)))
    }
    $argumentText = $arguments.ToArray() -join ' '

    try {
        $process = Start-Process -FilePath $hostPath -ArgumentList $argumentText -Verb RunAs -PassThru -ErrorAction Stop
    }
    catch {
        $exception = New-Object System.InvalidOperationException ("The elevation prompt was declined or could not be shown. {0}" -f $_.Exception.Message), $_.Exception
        $errorRecord = New-Object System.Management.Automation.ErrorRecord (
            $exception, 'KNAT_ELEVATION_DECLINED', [System.Management.Automation.ErrorCategory]::OperationStopped, $hostPath)
        throw $errorRecord
    }

    $processId = $null
    if ($null -ne $process) { $processId = $process.Id }
    $result = [pscustomobject]@{
        SchemaVersion  = '1.0'
        HostExecutable = $hostPath
        Arguments      = $argumentText
        ProcessId      = $processId
        StartedAt      = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ElevatedRelaunch')
    return $result
}
