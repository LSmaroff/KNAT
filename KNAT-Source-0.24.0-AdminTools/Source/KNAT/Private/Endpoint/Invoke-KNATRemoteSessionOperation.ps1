function Invoke-KNATRemoteSessionOperation {
    <#
    .SYNOPSIS
        Runs one fixed KNAT operation on a computer over PowerShell remoting.

    .DESCRIPTION
        The only function that opens a PowerShell remoting session for the 0.24.0 commands
        (software uninstall, update package install, script run, file copy, drive scan). Unit
        tests replace it, so no test changes a computer.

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
          ScanStorage           Arguments.Drive, MaximumNodes, MaximumSeconds. Adds up the file
                                sizes of every folder on the drive and returns the largest
                                folders and files as text lines. Reads folder listings only:
                                no file is opened and nothing is changed. Junctions and
                                folder links are not followed; cloud files that are not
                                downloaded count as zero.

        Returns a KNAT.RemoteSessionOutcome: ExitCode, Output, Details, and StagedPath.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,252})$')][string]$ComputerName,
        [Parameter(Mandatory)][bool]$IsLocal,
        [Parameter(Mandatory)][ValidateSet('UninstallSoftware', 'InstallUpdatePackage', 'RunScript', 'CopyFile', 'RemoveUserProfiles', 'DeployPackage', 'ScanStorage')][string]$Operation,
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
        ScanStorage          = {
            param ([hashtable]$Arguments)
            $letter = ([string]$Arguments['Drive']).Substring(0, 1).ToUpperInvariant()
            $root = $letter + ':\'
            $maxNodes = [int]$Arguments['MaximumNodes']
            $maxSeconds = [int]$Arguments['MaximumSeconds']
            $drive = New-Object System.IO.DriveInfo $letter
            if (-not $drive.IsReady) { throw ('Drive {0}: was not found or is not ready.' -f $letter) }
            if ([string]$drive.DriveType -notin @('Fixed', 'Removable')) { throw ('Drive {0}: is a {1} drive. Only drives inside or attached to the computer can be scanned.' -f $letter, $drive.DriveType) }
            $clock = [Diagnostics.Stopwatch]::StartNew()
            $method = 'Native'
            $scan = $null
            # The quick way: one small compiled class that lists folders through Windows directly.
            $source = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public sealed class KNATStorageScanner1
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct FindData
    {
        public uint Attributes;
        public uint CreationLow;
        public uint CreationHigh;
        public uint AccessLow;
        public uint AccessHigh;
        public uint WriteLow;
        public uint WriteHigh;
        public uint SizeHigh;
        public uint SizeLow;
        public uint Reserved0;
        public uint Reserved1;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string ShortName;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr FindFirstFileExW(string name, int infoLevel, out FindData data, int searchOp, IntPtr filter, int flags);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool FindNextFileW(IntPtr handle, out FindData data);
    [DllImport("kernel32.dll")]
    private static extern bool FindClose(IntPtr handle);

    private static readonly IntPtr Invalid = new IntPtr(-1);
    private readonly List<string> names = new List<string>();
    private readonly List<int> parents = new List<int>();
    private readonly List<long> sizes = new List<long>();
    private readonly List<long> counts = new List<long>();
    private List<int> fileFolders = new List<int>();
    private List<string> fileNames = new List<string>();
    private List<long> fileSizes = new List<long>();
    private readonly Stack<KeyValuePair<int, string>> pending = new Stack<KeyValuePair<int, string>>();
    private readonly StringBuilder unreadable = new StringBuilder();
    private long fileFloor = 1048576;

    public long FileCount;
    public long UnreadableCount;
    public long CloudOnlyBytes;
    public long CloudOnlyFiles;
    public long LinkCount;
    public long MeasuredBytes;
    public long FolderCount { get { return names.Count - 1; } }
    public string Unreadable { get { return unreadable.ToString(); } }

    public KNATStorageScanner1(string root)
    {
        names.Add(root); parents.Add(-1); sizes.Add(0); counts.Add(0);
        pending.Push(new KeyValuePair<int, string>(0, root));
    }

    // Lists folders for up to the given time. Returns true when the whole drive is done.
    public bool Step(int milliseconds)
    {
        Stopwatch clock = Stopwatch.StartNew();
        while (pending.Count > 0)
        {
            if (clock.ElapsedMilliseconds >= milliseconds) { return false; }
            KeyValuePair<int, string> entry = pending.Pop();
            int folder = entry.Key;
            string path = entry.Value;
            FindData data;
            IntPtr handle = FindFirstFileExW("\\\\?\\" + path + "*", 1, out data, 0, IntPtr.Zero, 2);
            if (handle == Invalid)
            {
                int error = Marshal.GetLastWin32Error();
                if (error != 2 && error != 18)
                {
                    UnreadableCount++;
                    if (UnreadableCount <= 10) { unreadable.Append(path).Append('\n'); }
                }
                continue;
            }
            try
            {
                do
                {
                    uint attributes = data.Attributes;
                    string name = data.Name;
                    if ((attributes & 0x10) != 0)
                    {
                        if (name == "." || name == "..") { continue; }
                        // Junctions and folder links point somewhere else; following them would count files twice.
                        if ((attributes & 0x400) != 0 && (data.Reserved0 & 0x20000000) != 0) { LinkCount++; continue; }
                        int id = names.Count;
                        names.Add(name); parents.Add(folder); sizes.Add(0); counts.Add(0);
                        pending.Push(new KeyValuePair<int, string>(id, path + name + "\\"));
                    }
                    else
                    {
                        long size = ((long)data.SizeHigh << 32) | (long)data.SizeLow;
                        // Cloud files that are not downloaded take no room on the drive.
                        if ((attributes & 0x00401000) != 0) { CloudOnlyBytes += size; CloudOnlyFiles++; size = 0; }
                        sizes[folder] += size;
                        counts[folder]++;
                        FileCount++;
                        MeasuredBytes += size;
                        if (size >= fileFloor)
                        {
                            fileFolders.Add(folder); fileNames.Add(name); fileSizes.Add(size);
                            if (fileSizes.Count > 300000) { RaiseFileFloor(); }
                        }
                    }
                }
                while (FindNextFileW(handle, out data));
            }
            finally { FindClose(handle); }
        }
        return true;
    }

    private void RaiseFileFloor()
    {
        fileFloor *= 4;
        List<int> folders = new List<int>(); List<string> keptNames = new List<string>(); List<long> keptSizes = new List<long>();
        for (int i = 0; i < fileSizes.Count; i++)
        {
            if (fileSizes[i] >= fileFloor) { folders.Add(fileFolders[i]); keptNames.Add(fileNames[i]); keptSizes.Add(fileSizes[i]); }
        }
        fileFolders = folders; fileNames = keptNames; fileSizes = keptSizes;
    }

    // The largest folders and files as lines: D<tab>id<tab>parent<tab>bytes<tab>files<tab>name, F<tab>parent<tab>bytes<tab>name.
    public string GetText(int maximumNodes)
    {
        int folderCount = names.Count;
        long[] totals = sizes.ToArray();
        long[] files = counts.ToArray();
        for (int i = folderCount - 1; i > 0; i--) { totals[parents[i]] += totals[i]; files[parents[i]] += files[i]; }
        long[] all = new long[folderCount - 1 + fileSizes.Count];
        for (int i = 1; i < folderCount; i++) { all[i - 1] = totals[i]; }
        for (int i = 0; i < fileSizes.Count; i++) { all[folderCount - 1 + i] = fileSizes[i]; }
        Array.Sort(all);
        long floor = 1;
        if (all.Length > maximumNodes) { floor = Math.Max(1, all[all.Length - maximumNodes]); }
        StringBuilder text = new StringBuilder();
        text.Append("D\t0\t-1\t").Append(totals[0]).Append('\t').Append(files[0]).Append('\t').Append(names[0]).Append('\n');
        for (int i = 1; i < folderCount; i++)
        {
            if (totals[i] >= floor)
            {
                text.Append("D\t").Append(i).Append('\t').Append(parents[i]).Append('\t').Append(totals[i]).Append('\t').Append(files[i]).Append('\t').Append(names[i]).Append('\n');
            }
        }
        for (int i = 0; i < fileSizes.Count; i++)
        {
            if (fileSizes[i] >= floor)
            {
                text.Append("F\t").Append(fileFolders[i]).Append('\t').Append(fileSizes[i]).Append('\t').Append(fileNames[i]).Append('\n');
            }
        }
        return text.ToString();
    }
}
'@
            $truncated = $false
            try {
                if ($null -eq ('KNATStorageScanner1' -as [type])) { Add-Type -TypeDefinition $source -ErrorAction Stop }
                $scanner = New-Object KNATStorageScanner1 $root
                # Short steps, so a cancelled scan stops within a second.
                while (-not $scanner.Step(400)) {
                    if ($clock.Elapsed.TotalSeconds -ge $maxSeconds) { $truncated = $true; break }
                }
                $scan = [pscustomobject]@{
                    Text = $scanner.GetText($maxNodes); MeasuredBytes = $scanner.MeasuredBytes; FileCount = $scanner.FileCount
                    FolderCount = $scanner.FolderCount; UnreadableCount = $scanner.UnreadableCount; Unreadable = $scanner.Unreadable
                    CloudOnlyBytes = $scanner.CloudOnlyBytes; CloudOnlyFiles = $scanner.CloudOnlyFiles; LinkCount = $scanner.LinkCount
                }
            }
            catch {
                if ($null -ne ('KNATStorageScanner1' -as [type])) { throw }
                $scan = $null
            }
            if ($null -eq $scan) {
                # The slower way, for a computer that does not allow compiling: the same walk in PowerShell.
                $method = 'PowerShell'
                $names = New-Object 'System.Collections.Generic.List[string]'
                $parents = New-Object 'System.Collections.Generic.List[int]'
                $sizes = New-Object 'System.Collections.Generic.List[long]'
                $counts = New-Object 'System.Collections.Generic.List[long]'
                $fileFolders = New-Object 'System.Collections.Generic.List[int]'
                $fileNames = New-Object 'System.Collections.Generic.List[string]'
                $fileSizes = New-Object 'System.Collections.Generic.List[long]'
                $pending = New-Object 'System.Collections.Generic.Stack[object]'
                $unreadable = New-Object 'System.Collections.Generic.List[string]'
                $names.Add($root); $parents.Add(-1); $sizes.Add(0); $counts.Add(0)
                $pending.Push(@(0, $root))
                $fileCount = [long]0; $unreadableCount = [long]0; $cloudBytes = [long]0; $cloudFiles = [long]0; $linkCount = [long]0; $measured = [long]0
                $fileFloor = [long]8388608
                $reparse = [IO.FileAttributes]::ReparsePoint
                $directory = [IO.FileAttributes]::Directory
                while ($pending.Count -gt 0) {
                    if ($clock.Elapsed.TotalSeconds -ge $maxSeconds) { $truncated = $true; break }
                    $entry = $pending.Pop()
                    $folder = [int]$entry[0]
                    $path = [string]$entry[1]
                    try {
                        $own = [long]0; $ownCount = [long]0
                        foreach ($item in (New-Object System.IO.DirectoryInfo $path).EnumerateFileSystemInfos()) {
                            $attributes = $item.Attributes
                            if (($attributes -band $directory) -ne 0) {
                                if (($attributes -band $reparse) -ne 0) { $linkCount++; continue }
                                $id = $names.Count
                                $names.Add($item.Name); $parents.Add($folder); $sizes.Add(0); $counts.Add(0)
                                $pending.Push(@($id, ($path + $item.Name + '\')))
                            }
                            else {
                                $size = [long]$item.Length
                                if (([int]$attributes -band 0x00401000) -ne 0) { $cloudBytes += $size; $cloudFiles++; $size = 0 }
                                $own += $size; $ownCount++
                                if ($size -ge $fileFloor) { $fileFolders.Add($folder); $fileNames.Add($item.Name); $fileSizes.Add($size) }
                            }
                        }
                        $sizes[$folder] = $own; $counts[$folder] = $ownCount
                        $fileCount += $ownCount; $measured += $own
                    }
                    catch {
                        $unreadableCount++
                        if ($unreadableCount -le 10) { $unreadable.Add($path) }
                    }
                }
                for ($i = $names.Count - 1; $i -gt 0; $i--) { $sizes[$parents[$i]] += $sizes[$i]; $counts[$parents[$i]] += $counts[$i] }
                $all = New-Object 'System.Collections.Generic.List[long]'
                for ($i = 1; $i -lt $names.Count; $i++) { $all.Add($sizes[$i]) }
                $all.AddRange($fileSizes)
                $all.Sort()
                $floor = [long]1
                if ($all.Count -gt $maxNodes) { $floor = [math]::Max([long]1, $all[$all.Count - $maxNodes]) }
                $text = New-Object System.Text.StringBuilder
                $null = $text.Append("D`t0`t-1`t").Append($sizes[0]).Append("`t").Append($counts[0]).Append("`t").Append($names[0]).Append("`n")
                for ($i = 1; $i -lt $names.Count; $i++) {
                    if ($sizes[$i] -ge $floor) { $null = $text.Append("D`t").Append($i).Append("`t").Append($parents[$i]).Append("`t").Append($sizes[$i]).Append("`t").Append($counts[$i]).Append("`t").Append($names[$i]).Append("`n") }
                }
                for ($i = 0; $i -lt $fileSizes.Count; $i++) {
                    if ($fileSizes[$i] -ge $floor) { $null = $text.Append("F`t").Append($fileFolders[$i]).Append("`t").Append($fileSizes[$i]).Append("`t").Append($fileNames[$i]).Append("`n") }
                }
                $scan = [pscustomobject]@{
                    Text = $text.ToString(); MeasuredBytes = $measured; FileCount = $fileCount
                    FolderCount = ($names.Count - 1); UnreadableCount = $unreadableCount; Unreadable = ($unreadable -join "`n")
                    CloudOnlyBytes = $cloudBytes; CloudOnlyFiles = $cloudFiles; LinkCount = $linkCount
                }
            }
            $label = ''
            try { $label = [string]$drive.VolumeLabel } catch { $label = '' }
            [pscustomobject]@{
                ExitCode = 0
                Output   = [string]$scan.Text
                Details  = [pscustomobject]@{
                    Drive = ($letter + ':'); VolumeLabel = $label; FileSystem = [string]$drive.DriveFormat
                    TotalBytes = [long]$drive.TotalSize; FreeBytes = [long]$drive.TotalFreeSpace
                    MeasuredBytes = [long]$scan.MeasuredBytes; FileCount = [long]$scan.FileCount; FolderCount = [long]$scan.FolderCount
                    UnreadableFolderCount = [long]$scan.UnreadableCount; UnreadableFolders = [string]$scan.Unreadable
                    CloudOnlyBytes = [long]$scan.CloudOnlyBytes; CloudOnlyFileCount = [long]$scan.CloudOnlyFiles
                    SkippedLinkCount = [long]$scan.LinkCount; Truncated = [bool]$truncated; Method = $method
                    DurationSeconds = [math]::Round($clock.Elapsed.TotalSeconds, 1)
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
