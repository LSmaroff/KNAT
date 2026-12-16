#Requires -Version 5.1
<#
.SYNOPSIS
    TEMPORARY field test for KNAT 0.23.0: runs the checks that only a NIPR workstation can answer
    and writes one report to send back.

.DESCRIPTION
    Run this from the package on an authorized workstation. It is never run by the Pester suite
    or the self-tests, and it will be removed once the open questions are answered.

    Stages (choose with -Stage, or use -All for every stage except Disruptive):

      Environment  PowerShell, language mode, execution policy, fonts, display, services. Local only.
      Identity     How KNAT sees this account: admin suffix, elevation, admin features. Local only.
      Endpoint     Connect overview and signed-in users for this computer and for -TestComputer,
                   with the Active Directory name lookup. Read-only.
      Build        The Pester suite, the self-tests and the launcher check. Local only; several minutes.
      Fixes        On -TestComputer only: every fix that does not interrupt a user, first with
                   -WhatIf and then for real, plus two refusals that must hold. Needs an elevated
                   admin account.
      Disruptive   On -TestComputer only, each one only when its own parameter is given:
                   end a process (-TestProcessName), log off a user (-PickLogOffUser picks from the signed-in list; or -LogOffUserName), restart
                   (-IncludeRestart, with a typed confirmation). Needs an elevated admin account.
      Console      Opens the remote PowerShell window for -TestComputer.
      Tanium       The Tanium smoke test plus the two open checks (the installed-applications
                   name filter and a known group membership). Needs -TaniumServerUrl; asks for
                   the API token with hidden input.
      Gui          Opens the real window, then lists what to look at (asks for answers with
                   -Interactive).

    Nothing is changed on this computer. Fixes and Disruptive act on -TestComputer only, so name
    a computer you are allowed to restart and whose user knows.

    Output goes to -OutputRoot, which must be outside Documents\KNAT and outside the package:
      knat-fieldtest-<time>.txt        the full report
      knat-fieldtest-<time>-share.txt  the same with names, IDs and thumbprints replaced; send this one
      knat-fieldtest-<time>.json       the raw records

.EXAMPLE
    .\Tests\Manual\Invoke-KNATFieldTest.ps1
    Environment, Identity, Endpoint (this computer) and Build.

.EXAMPLE
    .\Tests\Manual\Invoke-KNATFieldTest.ps1 -All -TestComputer WKS-TEST-01 -Interactive
    Everything except the disruptive fixes, against one test computer.

.EXAMPLE
    .\Tests\Manual\Invoke-KNATFieldTest.ps1 -Stage Disruptive -TestComputer WKS-TEST-01 -TestProcessName notepad.exe -PickLogOffUser -IncludeRestart -Interactive
#>
[CmdletBinding()]
param (
    [string]$OutputRoot = (Join-Path -Path $env:TEMP -ChildPath 'KnatFieldTest'),

    [ValidateSet('Environment', 'Identity', 'Endpoint', 'Build', 'Fixes', 'Disruptive', 'Console', 'Tanium', 'Gui')]
    [string[]]$Stage = @('Environment', 'Identity', 'Endpoint', 'Build'),

    [switch]$All,

    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$')]
    [string]$TestComputer,

    [ValidatePattern('^[A-Za-z0-9_.$ -]{1,256}$')]
    [string]$TestServiceName = 'Spooler',

    [ValidatePattern('^[A-Za-z0-9_.-]{1,260}$')]
    [string]$TestProcessName,

    [ValidatePattern('^([A-Za-z0-9_.-]{1,64}\\)?[A-Za-z0-9_.$-]{1,104}$')]
    [string]$LogOffUserName,

    [switch]$PickLogOffUser,

    [switch]$IncludeRestart,

    [string]$TaniumServerUrl,

    [ValidatePattern('^[0-9A-Fa-f]{40}$')]
    [string]$TaniumCertificateThumbprint,

    [ValidateLength(1, 256)]
    [string]$TaniumKnownGroup,

    [System.Security.SecureString]$TaniumApiToken,

    [switch]$Interactive,

    [switch]$PlanOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$packageRoot = [IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '..\..'))
$manifestPath = Join-Path -Path $packageRoot -ChildPath 'Source\KNAT\KNAT.psd1'
if ($All) { $Stage = @('Environment', 'Identity', 'Endpoint', 'Build', 'Fixes', 'Console', 'Tanium', 'Gui') }
$stageOrder = @('Environment', 'Identity', 'Endpoint', 'Build', 'Fixes', 'Disruptive', 'Console', 'Tanium', 'Gui')
$stages = @($stageOrder | Where-Object { $Stage -contains $_ })

# ---- output root: absolute, local, outside Documents\KNAT and outside the package ----
if (-not [IO.Path]::IsPathRooted($OutputRoot) -or $OutputRoot.StartsWith('\\')) {
    throw '-OutputRoot must be an absolute path on a local drive.'
}
$outputRootFull = [IO.Path]::GetFullPath($OutputRoot).TrimEnd('\')
$isInside = {
    param([string]$Path, [string]$Parent)
    $parentFull = [IO.Path]::GetFullPath($Parent).TrimEnd('\')
    return ([string]::Equals($Path, $parentFull, [StringComparison]::OrdinalIgnoreCase) -or
        $Path.StartsWith($parentFull + '\', [StringComparison]::OrdinalIgnoreCase))
}
$knatDataRoot = Join-Path -Path ([Environment]::GetFolderPath('MyDocuments')) -ChildPath 'KNAT'
if ((& $isInside $outputRootFull $knatDataRoot) -or (& $isInside $outputRootFull $packageRoot)) {
    throw "-OutputRoot must be outside $knatDataRoot and outside the KNAT package."
}

# ---- report ----
$records = New-Object 'System.Collections.Generic.List[object]'
$counts = @{ PASS = 0; FAIL = 0; INFO = 0; SKIP = 0 }
$sensitive = New-Object 'System.Collections.Generic.List[object]'
$addSensitive = {
    param([AllowNull()][string]$Value, [Parameter(Mandatory)][string]$Label)
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value.Trim().Length -lt 3) { return }
    $text = $Value.Trim()
    foreach ($entry in $sensitive) { if ([string]::Equals($entry.Value, $text, [StringComparison]::OrdinalIgnoreCase)) { return } }
    $sensitive.Add([pscustomobject]@{ Value = $text; Label = $Label })
}
$write = {
    param([Parameter(Mandatory)][string]$Result, [Parameter(Mandatory)][string]$StageName, [Parameter(Mandatory)][string]$Text)
    $counts[$Result]++
    $records.Add([pscustomobject]@{ Result = $Result; Stage = $StageName; Text = $Text; At = [datetimeoffset]::Now.ToString('o') })
    Write-Host ('[{0}] {1}: {2}' -f $Result, $StageName, $Text)
}
$describeError = {
    param($ErrorRecord)
    # One line, at most 400 characters: WinRM errors run to a dozen lines.
    $text = ('{0} {1}' -f (([string]$ErrorRecord.FullyQualifiedErrorId) -split ',')[0], [string]$ErrorRecord.Exception.Message) -replace '\s+', ' '
    $text = $text.Trim()
    if ($text.Length -gt 400) { $text = $text.Substring(0, 400) + '...' }
    return $text
}
# Names, IDs and thumbprints are replaced in the copy that is meant to be sent.
$protectText = {
    param([AllowEmptyString()][string]$Text)
    $result = $Text
    foreach ($entry in @($sensitive | Sort-Object -Property { $_.Value.Length } -Descending)) {
        $result = [regex]::Replace($result, [regex]::Escape($entry.Value), ('[{0}]' -f $entry.Label), 'IgnoreCase')
    }
    $result = [regex]::Replace($result, '\b[0-9A-Fa-f]{40}\b', '[THUMBPRINT]')
    $result = [regex]::Replace($result, '\b\d{16}\b', '[PIV-ID]')
    $result = [regex]::Replace($result, '\b\d{10}\b', '[DOD-ID]')
    $result = [regex]::Replace($result, 'CN=[^,;)]+', 'CN=[NAME]')
    return $result
}
$ask = {
    param([Parameter(Mandatory)][string]$StageName, [Parameter(Mandatory)][string]$Question)
    if ($Interactive) {
        $answer = [string](Read-Host -Prompt $Question)
        if ([string]::IsNullOrWhiteSpace($answer)) { $answer = '(no answer)' }
        & $write 'INFO' $StageName ('Q: {0}  A: {1}' -f $Question, $answer.Trim())
    }
    else {
        & $write 'INFO' $StageName ('Check by hand and tell: {0}' -f $Question)
    }
}

& $addSensitive $env:COMPUTERNAME 'THIS-PC'
& $addSensitive $env:USERNAME 'USER'
& $addSensitive $env:USERDNSDOMAIN 'DNS-DOMAIN'
& $addSensitive $env:USERDOMAIN 'DOMAIN'
& $addSensitive $TestComputer 'TEST-PC'
& $addSensitive $LogOffUserName 'LOGOFF-USER'
if ($TaniumServerUrl) { try { & $addSensitive ([uri]$TaniumServerUrl).Host 'TANIUM-SERVER' } catch { $null = $_ } }

# ---- plan ----
$needsTestComputer = @('Fixes', 'Disruptive', 'Console')
$planLines = New-Object 'System.Collections.Generic.List[string]'
foreach ($stageName in $stages) {
    $note = switch ($stageName) {
        'Environment' { 'local facts only' }
        'Identity' { 'local facts only' }
        'Endpoint' { if ($TestComputer) { "reads this computer and $TestComputer" } else { 'reads this computer only (no -TestComputer)' } }
        'Build' { 'runs Pester, the self-tests and the launcher check in child processes; several minutes' }
        'Fixes' { if ($TestComputer) { "CHANGES $TestComputer`: DNS flush, Group Policy update, six ConfigMgr actions, restart of service '$TestServiceName', Tanium client restart, print queue clear" } else { 'SKIPPED: needs -TestComputer' } }
        'Disruptive' {
            if (-not $TestComputer) { 'SKIPPED: needs -TestComputer' }
            else {
                $parts = @()
                if ($TestProcessName) { $parts += "end process $TestProcessName" }
                if ($LogOffUserName) { $parts += "log off $LogOffUserName" }
                elseif ($PickLogOffUser) { $parts += 'log off a user you pick from the signed-in list' }
                if ($IncludeRestart) { $parts += 'RESTART (typed confirmation)' }
                if ($parts.Count -eq 0) { 'nothing: give -TestProcessName, -LogOffUserName, -PickLogOffUser or -IncludeRestart' } else { "CHANGES $TestComputer`: " + ($parts -join ', ') }
            }
        }
        'Console' { if ($TestComputer) { "opens a PowerShell window connected to $TestComputer" } else { 'SKIPPED: needs -TestComputer' } }
        'Tanium' { if ($TaniumServerUrl) { 'contacts the Tanium Server, read-only' } else { 'SKIPPED: needs -TaniumServerUrl' } }
        'Gui' { 'opens the KNAT window; close it to continue' }
    }
    $planLines.Add(('{0,-12} {1}' -f $stageName, $note))
}
Write-Host 'KNAT field test plan:'
foreach ($line in $planLines) { Write-Host "  $line" }
Write-Host "  Output: $outputRootFull"
if ($PlanOnly) {
    return [pscustomobject]@{ PlanOnly = $true; Stages = $stages; Plan = $planLines.ToArray(); OutputRoot = $outputRootFull }
}

$null = New-Item -Path $outputRootFull -ItemType Directory -Force
$operationRoot = Join-Path -Path $outputRootFull -ChildPath 'Operations'

# Reuse KNAT when this package's copy is already loaded (FieldTestScript.Tests.ps1 does that).
$module = Get-Module -Name KNAT
$moduleRoot = [IO.Path]::GetFullPath((Join-Path -Path $packageRoot -ChildPath 'Source\KNAT')).TrimEnd('\')
if ($null -eq $module -or -not [string]::Equals([IO.Path]::GetFullPath($module.ModuleBase).TrimEnd('\'), $moduleRoot, [StringComparison]::OrdinalIgnoreCase)) {
    Import-Module -Name $manifestPath -Force
    $module = Get-Module -Name KNAT
}
$hostPath = [string][Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
$started = Get-Date
& $write 'INFO' 'Start' ('KNAT {0}; stages: {1}' -f $module.Version, ($stages -join ', '))

$identity = $null
$adminAvailable = $false
try {
    $identity = Get-KNATIdentityContext
    $adminAvailable = ($identity.AdministrativeFeaturesAvailable -is [bool] -and $identity.AdministrativeFeaturesAvailable)
}
catch { & $write 'FAIL' 'Identity' ('Get-KNATIdentityContext failed: {0}' -f (& $describeError $_)) }

# Runs this PowerShell host as a child process and returns its output lines. A child that
# writes to its error stream must not stop this script (it would under 'Stop' in 5.1), so
# the preference is relaxed for the call; $LASTEXITCODE carries the outcome.
$invokeChild = {
    param([Parameter(Mandatory)][string[]]$Arguments)
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { return @(& $hostPath @Arguments 2>&1 | ForEach-Object { [string]$_ }) }
    finally { $ErrorActionPreference = $previousPreference }
}
# Reads a property that may be missing.
$read = {
    param([AllowNull()][object]$Object, [Parameter(Mandatory)][string]$Name)
    if ($null -eq $Object) { return $null }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}
$describeAction = {
    param([AllowNull()][object]$Result)
    if ($null -eq $Result) { return 'no result' }
    $data = & $read $Result 'Data'
    $errorInfo = & $read $Result 'Error'
    $text = 'Status={0}; Succeeded={1}; Changed={2}' -f (& $read $Result 'Status'), (& $read $Result 'Succeeded'), (& $read $Result 'Changed')
    if ($null -ne $data) {
        $text += '; ReturnCode={0}; SignedInCheck={1}; Message={2}' -f (& $read $data 'ReturnCode'), (& $read $data 'SignedInCheck'), (& $read $data 'Message')
    }
    if ($null -ne $errorInfo) { $text += '; Error={0} {1}' -f (& $read $errorInfo 'Code'), (& $read $errorInfo 'Summary') }
    return $text
}

# =========================== Environment ===========================
if ($stages -contains 'Environment') {
    $s = 'Environment'
    try {
        $runtime = Get-KNATRuntime
        & $write 'INFO' $s ('PowerShell {0} {1}; 64-bit={2}; LanguageMode={3}' -f $runtime.PowerShellEdition, $runtime.PowerShellVersion, $runtime.Is64BitProcess, $runtime.LanguageMode)
        $result = if ([string]$runtime.LanguageMode -eq 'FullLanguage') { 'PASS' } else { 'FAIL' }
        & $write $result $s ('Language mode is {0} (KNAT needs FullLanguage)' -f $runtime.LanguageMode)
        & $write 'INFO' $s ('OS: {0}' -f $runtime.OperatingSystem)
    }
    catch { & $write 'FAIL' $s (& $describeError $_) }
    try {
        $policies = @(Get-ExecutionPolicy -List | ForEach-Object { '{0}={1}' -f $_.Scope, $_.ExecutionPolicy }) -join '; '
        & $write 'INFO' $s "Execution policy: $policies"
    }
    catch { & $write 'INFO' $s ('Execution policy could not be read: {0}' -f (& $describeError $_)) }
    try {
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        $families = @((New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name })
        foreach ($font in @('Corbel', 'Segoe UI Black', 'Segoe UI', 'Cascadia Mono', 'Consolas')) {
            $present = ($families -contains $font)
            # Cascadia Mono falls back to Consolas, so only the other three are required.
            $result = if ($present) { 'PASS' } elseif ($font -eq 'Cascadia Mono') { 'INFO' } else { 'FAIL' }
            & $write $result $s ('Font {0}: {1}' -f $font, $(if ($present) { 'installed' } else { 'missing' }))
        }
    }
    catch { & $write 'INFO' $s ('Fonts could not be listed: {0}' -f (& $describeError $_)) }
    try {
        Add-Type -AssemblyName PresentationFramework -ErrorAction Stop
        $dipWidth = [Windows.SystemParameters]::PrimaryScreenWidth
        $dipHeight = [Windows.SystemParameters]::PrimaryScreenHeight
        $workArea = [Windows.SystemParameters]::WorkArea
        $pixelWidth = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop | Where-Object { $_.CurrentHorizontalResolution } | Select-Object -First 1 -ExpandProperty CurrentHorizontalResolution)
        $scale = if ($pixelWidth.Count -gt 0 -and $dipWidth -gt 0) { '{0:0}%' -f (100 * [double]$pixelWidth[0] / $dipWidth) } else { 'unknown' }
        & $write 'INFO' $s ('Display: {0:0} x {1:0} units, work area {2:0} x {3:0}, scaling {4}, High Contrast={5}' -f $dipWidth, $dipHeight, $workArea.Width, $workArea.Height, $scale, [Windows.SystemParameters]::HighContrast)
        $result = if ($workArea.Width -ge 1240 -and $workArea.Height -ge 860) { 'PASS' } else { 'INFO' }
        & $write $result $s 'The window opens at 1240 x 860 when the work area allows it; smaller work areas shrink it.'
    }
    catch { & $write 'INFO' $s ('Display could not be read: {0}' -f (& $describeError $_)) }
    foreach ($serviceName in @('WinRM', 'BDESVC', 'CcmExec', 'Tanium Client')) {
        $service = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
        & $write 'INFO' $s ('Local service {0}: {1}' -f $serviceName, $(if ($null -eq $service) { 'not installed' } else { [string]$service.Status }))
    }
    $pester = @(Get-Module -ListAvailable -Name Pester | ForEach-Object { [string]$_.Version }) -join ', '
    & $write 'INFO' $s ('Pester versions installed: {0}' -f $(if ($pester) { $pester } else { 'none' }))
}

# =========================== Identity ===========================
if ($stages -contains 'Identity') {
    $s = 'Identity'
    if ($null -ne $identity) {
        & $write 'PASS' $s ('Process identity: {0}; interactive: {1}; association: {2}' -f $identity.ProcessIdentity, $identity.InteractiveIdentity, $identity.AssociationState)
        & $write 'INFO' $s ('Admin suffixes: {0}; matched: {1}; IsAdministrativeAccount={2}; IsElevated={3}' -f (@($identity.AdministrativeAccountSuffixes) -join ' '), $identity.MatchedAdministrativeSuffix, $identity.IsAdministrativeAccount, $identity.IsElevated)
        & $write 'INFO' $s ('AdministrativeFeaturesAvailable={0}; ElevationRecommended={1}' -f $identity.AdministrativeFeaturesAvailable, $identity.ElevationRecommended)
        if ($adminAvailable) { & $write 'PASS' $s 'This session can use Remote PowerShell and the fixes.' }
        elseif ($identity.ElevationRecommended) { & $write 'INFO' $s 'Admin account, not elevated: start PowerShell as administrator to test the fixes.' }
        else { & $write 'INFO' $s 'Not an admin account: the fixes and Remote PowerShell are greyed out (expected on a normal account).' }
    }
}

# =========================== Endpoint ===========================
if ($stages -contains 'Endpoint') {
    $s = 'Endpoint'
    try {
        foreach ($provider in @(Get-KNATADProvider)) {
            & $write 'INFO' $s ('Active Directory provider {0}: Available={1}; {2}' -f $provider.Name, $provider.Available, $provider.Reason)
        }
    }
    catch { & $write 'INFO' $s ('Active Directory provider check failed: {0}' -f (& $describeError $_)) }
    $targets = @('.')
    if ($TestComputer) { $targets += $TestComputer }
    foreach ($target in $targets) {
        $label = if ($target -eq '.') { 'this computer' } else { $target }
        try {
            $watch = [Diagnostics.Stopwatch]::StartNew()
            $overviewResult = @(Get-KNATEndpointOverview -InputObject $target -OperationRoot $operationRoot -WarningAction SilentlyContinue)[0]
            $watch.Stop()
            $data = & $read $overviewResult 'Data'
            if ((& $read $overviewResult 'Succeeded') -and $null -ne $data) {
                & $addSensitive ([string]$data.ComputerName) $(if ($target -eq '.') { 'THIS-PC' } else { 'TEST-PC' })
                & $addSensitive ([string]$data.DnsHostName) 'DNS-NAME'
                & $addSensitive ([string]$data.Domain) 'DNS-DOMAIN'
                & $addSensitive ([string]$data.SerialNumber) 'SERIAL'
                & $write 'PASS' $s ('Connect to {0}: Status={1}; Reachable={2}; OS={3} {4}; Model={5}; Uptime={6}; PendingRestart={7} ({8}); {9:0} ms' -f $label,
                    $overviewResult.Status, $data.Reachable, $data.OperatingSystem, $data.OsVersion, $data.Model, $data.UptimeText, $data.PendingRestart, $data.PendingRestartState, $watch.ElapsedMilliseconds)
                foreach ($warning in @($data.Warnings)) { & $write 'INFO' $s ("Connect warning for $label`: $warning") }
            }
            else {
                $errorInfo = & $read $overviewResult 'Error'
                $summaryText = ([string](& $read $errorInfo 'Summary')) -replace '\s+', ' '
                if ($summaryText.Length -gt 400) { $summaryText = $summaryText.Substring(0, 400) + '...' }
                & $write 'FAIL' $s ('Connect to {0}: Status={1}; {2} {3}' -f $label, (& $read $overviewResult 'Status'), (& $read $errorInfo 'Code'), $summaryText)
            }
        }
        catch { & $write 'FAIL' $s ("Connect to $label`: " + (& $describeError $_)) }
        try {
            $report = Get-KNATSignedInUser -ComputerName $target -WarningAction SilentlyContinue
            $sessions = @($report.Sessions)
            & $write $(if ($report.Reachable) { 'PASS' } else { 'FAIL' }) $s ('Signed-in users on {0}: Reachable={1}; count={2}; active={3}; DirectoryLookup={4}; provider={5}' -f $label,
                $report.Reachable, $report.SignedInCount, $report.ActiveCount, $report.DirectoryLookup, $report.CollectionProvider)
            $index = 0
            foreach ($session in $sessions) {
                $index++
                & $addSensitive ([string]$session.UserName) "SESSION-USER-$index"
                & $addSensitive ([string]$session.DisplayName) "AD-NAME-$index"
                & $addSensitive ([string]$session.Title) "AD-TITLE-$index"
                $hasName = -not [string]::IsNullOrWhiteSpace([string]$session.DisplayName)
                $hasTitle = -not [string]::IsNullOrWhiteSpace([string]$session.Title)
                $result = if ($hasName -or $session.IsLocalAccount) { 'PASS' } else { 'FAIL' }
                & $write $result $s ('  session {0}: user={1}; state={2}; id={3}; local account={4}; AD name found={5} ({6}); AD title found={7} ({8})' -f $index,
                    $session.UserName, $session.State, $session.SessionId, $session.IsLocalAccount, $hasName, $session.DisplayName, $hasTitle, $session.Title)
            }
            foreach ($warning in @($report.Warnings)) { & $write 'INFO' $s ("Signed-in warning for $label`: $warning") }
        }
        catch { & $write 'FAIL' $s ("Signed-in users on $label`: " + (& $describeError $_)) }
    }
    & $write 'INFO' $s 'Compare the names above with what you expect: is "AD name" the full display name with rank and office, and is "AD title" useful or empty?'
}

# =========================== Build ===========================
if ($stages -contains 'Build') {
    $s = 'Build'
    $unitRoot = Join-Path -Path $packageRoot -ChildPath 'Tests\Unit'
    $pesterOut = Join-Path -Path $outputRootFull -ChildPath 'pester-result.json'
    try {
        if (Test-Path -LiteralPath $pesterOut) { Remove-Item -LiteralPath $pesterOut -Force }
        $pesterCommand = "Import-Module Pester -RequiredVersion 3.4.0; `$r = Invoke-Pester -Path '$($unitRoot.Replace("'", "''"))' -PassThru -Quiet; " +
            "[pscustomobject]@{ Total = `$r.TotalCount; Passed = `$r.PassedCount; Failed = `$r.FailedCount; " +
            "Failures = @(`$r.TestResult | Where-Object { `$_.Result -ne 'Passed' } | ForEach-Object { `$_.Describe + ' > ' + `$_.Name + ' :: ' + `$_.FailureMessage }) } | " +
            "ConvertTo-Json -Depth 4 | Set-Content -LiteralPath '$($pesterOut.Replace("'", "''"))' -Encoding UTF8"
        & $write 'INFO' $s 'Running the Pester suite in a child process (this takes a few minutes)...'
        $null = & $invokeChild @('-NoProfile', '-Command', $pesterCommand)
        $pester = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($pesterOut))
        & $write $(if ([int]$pester.Failed -eq 0 -and [int]$pester.Total -gt 0) { 'PASS' } else { 'FAIL' }) $s ('Pester: Total={0} Passed={1} Failed={2}' -f $pester.Total, $pester.Passed, $pester.Failed)
        foreach ($failure in @($pester.Failures)) { & $write 'FAIL' $s ('  failed: {0}' -f ([string]$failure -replace '\s+', ' ')) }
    }
    catch { & $write 'FAIL' $s ('Pester could not be run: {0}' -f (& $describeError $_)) }
    try {
        & $write 'INFO' $s 'Running the self-tests in a child process...'
        $selfOutput = @(& $invokeChild @('-NoProfile', '-File', (Join-Path -Path $packageRoot -ChildPath 'Tests\Invoke-KNATAllSelfTests.ps1')))
        $selfExit = $LASTEXITCODE
        $passCount = @($selfOutput | Where-Object { $_ -like '`[PASS`]*' }).Count
        & $write $(if ($selfExit -eq 0 -and $passCount -gt 0) { 'PASS' } else { 'FAIL' }) $s ('Self-tests: exit={0}; PASS lines={1} (171 expected)' -f $selfExit, $passCount)
        foreach ($line in @($selfOutput | Where-Object { $_ -notlike '`[PASS`]*' -and -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -First 4)) {
            & $write 'INFO' $s ('  self-test output: {0}' -f (([string]$line) -replace '\s+', ' '))
        }
    }
    catch { & $write 'FAIL' $s ('The self-tests could not be run: {0}' -f (& $describeError $_)) }
    try {
        $launcher = Join-Path -Path $packageRoot -ChildPath 'Launcher\KNAT.ps1'
        $launcherCommand = "`$r = & '$($launcher.Replace("'", "''"))' -Mode Gui -NoGuiShow -PassThru; 'ModeState=' + `$r.ModeState"
        $launcherOutput = @(& $invokeChild @('-NoProfile', '-Command', $launcherCommand))
        $stateLine = @($launcherOutput | Where-Object { $_ -like 'ModeState=*' })[-1]
        & $write $(if ($stateLine -eq 'ModeState=Ready') { 'PASS' } else { 'FAIL' }) $s ('Launcher GUI check: {0}' -f $(if ($stateLine) { $stateLine } else { ($launcherOutput | Select-Object -Last 2) -join ' | ' }))
    }
    catch { & $write 'FAIL' $s ('The launcher check could not be run: {0}' -f (& $describeError $_)) }
}

# =========================== Fixes ===========================
$runAction = {
    param([string]$StageName, [string]$Label, [hashtable]$Parameters, [string]$ExpectError)
    try {
        $result = @(Invoke-KNATEndpointAction @Parameters -OperationRoot $operationRoot -WarningAction SilentlyContinue)[0]
        $text = & $describeAction $result
        $ok = [bool](& $read $result 'Succeeded') -or ([string](& $read $result 'Status') -eq 'WhatIf')
        if ($ExpectError) { & $write 'FAIL' $StageName ("$Label`: expected $ExpectError but got: $text") }
        else { & $write $(if ($ok) { 'PASS' } else { 'FAIL' }) $StageName ("$Label`: $text") }
        return $result
    }
    catch {
        $errorText = & $describeError $_
        if ($ExpectError -and $errorText -like "$ExpectError*") { & $write 'PASS' $StageName ("$Label`: refused as it should be ($ExpectError)") }
        else { & $write 'FAIL' $StageName ("$Label`: $errorText") }
        return $null
    }
}
if ($stages -contains 'Fixes') {
    $s = 'Fixes'
    if (-not $TestComputer) { & $write 'SKIP' $s 'No -TestComputer was given.' }
    elseif (-not $adminAvailable) { & $write 'SKIP' $s 'This session is not an elevated admin account, so KNAT refuses every fix (that refusal is checked below).' }
    if ($TestComputer -and -not $adminAvailable) {
        $null = & $runAction $s 'Refusal on a non-admin session (WhatIf)' @{ ComputerName = $TestComputer; Action = 'ClearDnsCache'; WhatIf = $true } $(if ($null -ne $identity -and $identity.ElevationRecommended) { 'KNAT_ELEVATION_REQUIRED' } else { 'KNAT_ADMIN_ACCOUNT_REQUIRED' })
    }
    if ($TestComputer -and $adminAvailable) {
        # Two refusals that must hold. -WhatIf is passed too, so nothing can happen even if one did not.
        $null = & $runAction $s 'Restart of this computer is refused (WhatIf)' @{ ComputerName = '.'; Action = 'RestartComputer'; WhatIf = $true } 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED'
        $null = & $runAction $s 'Ending lsass.exe is refused (WhatIf)' @{ ComputerName = $TestComputer; Action = 'StopProcess'; Name = 'lsass.exe'; WhatIf = $true } 'KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS'
        $fixes = @(
            @{ Label = 'Flush DNS cache'; Parameters = @{ Action = 'ClearDnsCache' } }
            @{ Label = 'Update Group Policy'; Parameters = @{ Action = 'UpdateGroupPolicy' } }
            @{ Label = 'ConfigMgr machine policy'; Parameters = @{ Action = 'ConfigMgrMachinePolicy' } }
            @{ Label = 'ConfigMgr hardware inventory'; Parameters = @{ Action = 'ConfigMgrHardwareInventory' } }
            @{ Label = 'ConfigMgr software inventory'; Parameters = @{ Action = 'ConfigMgrSoftwareInventory' } }
            @{ Label = 'ConfigMgr update scan'; Parameters = @{ Action = 'ConfigMgrSoftwareUpdateScan' } }
            @{ Label = 'ConfigMgr update evaluation'; Parameters = @{ Action = 'ConfigMgrSoftwareUpdateEvaluation' } }
            @{ Label = 'ConfigMgr application evaluation'; Parameters = @{ Action = 'ConfigMgrApplicationEvaluation' } }
            @{ Label = "Restart service $TestServiceName"; Parameters = @{ Action = 'RestartService'; Name = $TestServiceName } }
            @{ Label = 'Restart Tanium client'; Parameters = @{ Action = 'RestartTaniumClient' } }
            @{ Label = 'Clear print queue'; Parameters = @{ Action = 'ClearPrintQueue' } }
        )
        foreach ($fix in $fixes) {
            $whatIfParameters = @{ ComputerName = $TestComputer; WhatIf = $true } + $fix.Parameters
            $null = & $runAction $s ($fix.Label + ' (WhatIf)') $whatIfParameters $null
            $realParameters = @{ ComputerName = $TestComputer; Confirm = $false } + $fix.Parameters
            $null = & $runAction $s $fix.Label $realParameters $null
        }
        try {
            $serviceResult = @(Get-KNATService -InputObject $TestComputer -Name $TestServiceName -OperationRoot $operationRoot -WarningAction SilentlyContinue)[0]
            $services = @((& $read (& $read $serviceResult 'Data') 'Services'))
            $state = if ($services.Count -gt 0 -and $null -ne $services[0]) { [string]$services[0].State } else { 'not found' }
            & $write $(if ($state -eq 'Running') { 'PASS' } else { 'FAIL' }) $s ("Service $TestServiceName after the restart: $state")
        }
        catch { & $write 'INFO' $s ('The service state could not be read afterwards: {0}' -f (& $describeError $_)) }
        & $write 'INFO' $s 'On the test computer, check: gpupdate ran (Event Viewer, GroupPolicy), ConfigMgr actions appear in the client logs, and the Tanium client is running.'
    }
}

# =========================== Disruptive ===========================
if ($stages -contains 'Disruptive') {
    $s = 'Disruptive'
    if (-not $TestComputer) { & $write 'SKIP' $s 'No -TestComputer was given.' }
    elseif (-not $adminAvailable) { & $write 'SKIP' $s 'This session is not an elevated admin account.' }
    else {
        & $write 'INFO' $s 'These run WITHOUT -Force, so when someone is signed in KNAT itself should name them and ask. Note whether it did.'
        if ($TestProcessName) {
            $null = & $runAction $s "End process $TestProcessName" @{ ComputerName = $TestComputer; Action = 'StopProcess'; Name = $TestProcessName } $null
            & $ask $s "Did KNAT name the signed-in user (user name, AD name, title) before ending $TestProcessName, and did the process end?"
        }
        else { & $write 'SKIP' $s 'End process: no -TestProcessName.' }
        if ($LogOffUserName -or $PickLogOffUser) {
            try {
                $report = Get-KNATSignedInUser -ComputerName $TestComputer -WarningAction SilentlyContinue
                $withId = @($report.Sessions | Where-Object { $null -ne $_.SessionId })
                $chosen = $null
                if ($LogOffUserName) {
                    # A smart card sign-in still has a Windows user name; DOMAIN\name also matches.
                    $wanted = ($LogOffUserName -split '\\')[-1]
                    $chosen = @($withId | Where-Object { [string]$_.UserName -eq $wanted -or [string]$_.AccountName -eq $LogOffUserName -or [string]$_.AccountName -eq $wanted }) | Select-Object -First 1
                    if ($null -eq $chosen) { & $write 'FAIL' $s "Log off: no session with an ID was found for $LogOffUserName on $TestComputer." }
                }
                elseif ($withId.Count -eq 0) {
                    & $write 'SKIP' $s "Log off: nobody with a session ID is signed in on $TestComputer."
                }
                else {
                    Write-Host "Signed-in users on $TestComputer`:"
                    for ($index = 0; $index -lt $withId.Count; $index++) {
                        $entry = $withId[$index]
                        $nameText = if ($entry.DisplayName) { ' ({0})' -f $entry.DisplayName } else { '' }
                        Write-Host ('  {0}. {1}{2} - {3}, session {4}' -f ($index + 1), $entry.UserName, $nameText, $entry.State, $entry.SessionId)
                    }
                    $pick = [string](Read-Host -Prompt 'Type the number of the user to log off (their unsaved work is lost), or press Enter to skip')
                    $number = 0
                    if ([int]::TryParse($pick.Trim(), [ref]$number) -and $number -ge 1 -and $number -le $withId.Count) { $chosen = $withId[$number - 1] }
                    else { & $write 'SKIP' $s 'Log off: no user was picked.' }
                }
                if ($null -ne $chosen) {
                    $chosenName = [string]$chosen.UserName
                    & $addSensitive $chosenName 'LOGOFF-USER'
                    & $addSensitive ([string]$chosen.DisplayName) 'LOGOFF-NAME'
                    $null = & $runAction $s "Log off $chosenName (session $($chosen.SessionId))" @{ ComputerName = $TestComputer; Action = 'LogOffSession'; SessionId = [int]$chosen.SessionId } $null
                    Start-Sleep -Seconds 10
                    $after = Get-KNATSignedInUser -ComputerName $TestComputer -SkipDirectoryLookup -WarningAction SilentlyContinue
                    $still = @($after.Sessions | Where-Object { [string]$_.UserName -eq $chosenName }).Count
                    & $write $(if ($still -eq 0) { 'PASS' } else { 'FAIL' }) $s "After the log off, sessions left for $chosenName`: $still"
                }
            }
            catch { & $write 'FAIL' $s ('Log off: {0}' -f (& $describeError $_)) }
        }
        else { & $write 'SKIP' $s 'Log off: no -LogOffUserName or -PickLogOffUser.' }
        if ($IncludeRestart) {
            $typed = [string](Read-Host -Prompt "This RESTARTS $TestComputer. Type RESTART $TestComputer to continue")
            if ($typed -ceq "RESTART $TestComputer") {
                $bootBefore = $null
                try { $bootBefore = (@(Get-KNATEndpointOverview -InputObject $TestComputer -OperationRoot $operationRoot -SkipDirectoryLookup -WarningAction SilentlyContinue)[0]).Data.LastBoot } catch { $null = $_ }
                $restart = & $runAction $s "Restart $TestComputer" @{ ComputerName = $TestComputer; Action = 'RestartComputer' } $null
                if ($null -ne $restart -and [bool](& $read $restart 'Succeeded')) {
                    & $write 'INFO' $s 'Waiting up to 10 minutes for the computer to come back...'
                    $deadline = (Get-Date).AddMinutes(10)
                    $cameBack = $false
                    while ((Get-Date) -lt $deadline) {
                        Start-Sleep -Seconds 20
                        try {
                            $now = @(Get-KNATEndpointOverview -InputObject $TestComputer -OperationRoot $operationRoot -SkipDirectoryLookup -WarningAction SilentlyContinue)[0]
                            $bootNow = & $read (& $read $now 'Data') 'LastBoot'
                            if ((& $read $now 'Succeeded') -and $null -ne $bootNow -and ($null -eq $bootBefore -or $bootNow -gt $bootBefore)) { $cameBack = $true; break }
                        }
                        catch { $null = $_ }
                    }
                    & $write $(if ($cameBack) { 'PASS' } else { 'FAIL' }) $s $(if ($cameBack) { "$TestComputer restarted and answers again (new boot time)." } else { "$TestComputer did not answer with a new boot time within 10 minutes." })
                }
            }
            else { & $write 'SKIP' $s 'Restart: the confirmation text was not typed.' }
        }
        else { & $write 'SKIP' $s 'Restart: no -IncludeRestart.' }
        & $write 'INFO' $s 'Shut down is not tested here: it uses the same call as restart with another flag.'
    }
}

# =========================== Console ===========================
if ($stages -contains 'Console') {
    $s = 'Console'
    if (-not $TestComputer) { & $write 'SKIP' $s 'No -TestComputer was given.' }
    elseif (-not $adminAvailable) { & $write 'SKIP' $s 'This session is not an elevated admin account.' }
    else {
        try {
            $console = Start-KNATRemoteConsole -ComputerName $TestComputer -PassThru -LogPath (Join-Path -Path $outputRootFull -ChildPath 'fieldtest-app.log') -Confirm:$false
            & $write 'PASS' $s ('Remote PowerShell window started: process {0}, host {1}' -f $console.ProcessId, [IO.Path]::GetFileName([string]$console.HostExecutable))
            & $ask $s "Did the new window connect and show a prompt that starts with [$TestComputer]? If it showed an error, what was it?"
        }
        catch { & $write 'FAIL' $s (& $describeError $_) }
    }
}

# Asks for the Tanium API token, hidden. Pasting works (Ctrl+V or a right-click in the console
# window), but some consoles do not paste into a hidden prompt, so an empty answer offers the
# token on the clipboard: one token-... value is used and the clipboard is then cleared. The
# token is never shown or written; only the number of characters received is shown.
$readTaniumToken = {
    $prompt = 'Tanium API token (paste with Ctrl+V or a right-click; it stays hidden. Press Enter on an empty line to use the token on the clipboard)'
    $typed = Read-Host -Prompt $prompt -AsSecureString
    if ($null -ne $typed -and $typed.Length -gt 0) {
        Write-Host ('Received {0} characters.' -f $typed.Length)
        return $typed
    }
    $clipboardText = $null
    try { $clipboardText = [string](Get-Clipboard -Raw -ErrorAction Stop) } catch { $clipboardText = $null }
    $candidate = if ($null -ne $clipboardText) { $clipboardText.Trim() } else { '' }
    $clipboardText = $null
    if ($candidate -notmatch '^token-\S+$') {
        $candidate = $null
        throw 'No Tanium API token was entered, and the clipboard does not hold one (copy the token-... value and try again).'
    }
    $fromClipboard = New-Object System.Security.SecureString
    foreach ($character in $candidate.ToCharArray()) { $fromClipboard.AppendChar($character) }
    $fromClipboard.MakeReadOnly()
    $candidate = $null
    try { Set-Clipboard -Value $null -ErrorAction Stop; $cleared = 'the clipboard was cleared' } catch { $cleared = 'clear the clipboard yourself' }
    Write-Host ('Used the token on the clipboard ({0} characters); {1}.' -f $fromClipboard.Length, $cleared)
    return $fromClipboard
}

# =========================== Tanium ===========================
if ($stages -contains 'Tanium') {
    $s = 'Tanium'
    if (-not $TaniumServerUrl) { & $write 'SKIP' $s 'No -TaniumServerUrl was given.' }
    else {
        if ($null -eq $TaniumApiToken) { $TaniumApiToken = & $readTaniumToken }
        $smokeRoot = Join-Path -Path $outputRootFull -ChildPath 'TaniumSmoke'
        $certificateMode = if ($TaniumCertificateThumbprint) { 'SmartCard' } else { 'None' }
        try {
            $smokeParameters = @{ ServerUrl = $TaniumServerUrl; OperationRoot = $smokeRoot; AcknowledgeTaniumContact = $true; ApiToken = $TaniumApiToken; ClientCertificateMode = $certificateMode }
            if ($TaniumCertificateThumbprint) { $smokeParameters.ClientCertificateThumbprint = $TaniumCertificateThumbprint }
            & (Join-Path -Path $PSScriptRoot -ChildPath 'Invoke-KNATTaniumSmokeTest.ps1') @smokeParameters
            $smokeReport = @(Get-ChildItem -LiteralPath $smokeRoot -Filter 'tanium-smoke-*.txt' | Sort-Object -Property LastWriteTime | Select-Object -Last 1)
            if ($smokeReport.Count -eq 1) {
                foreach ($line in [IO.File]::ReadAllLines($smokeReport[0].FullName)) {
                    if ($line -match '^\[(PASS|FAIL|INFO)\]\s*(.*)$') { & $write $Matches[1] $s ('smoke: ' + $Matches[2]) }
                }
            }
            else { & $write 'FAIL' $s 'The Tanium smoke test wrote no report.' }
        }
        catch { & $write 'FAIL' $s ('Tanium smoke test: {0}' -f (& $describeError $_)) }

        # The two open checks, with a configuration that exists only in memory.
        try {
            $unused = Join-Path -Path $outputRootFull -ChildPath 'config-not-used'
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $unused 'knat.user.json') -LastValidConfigurationPath (Join-Path $unused 'knat.last-valid.json') -DoNotUpdateLastValid
            $api = $configuration.EffectiveConfiguration['Tanium']['api']
            $configuration.EffectiveConfiguration['Tanium']['enabled'] = $true
            $api['enabled'] = $true
            $api['serverUrl'] = $TaniumServerUrl
            $api['clientCertificateMode'] = $certificateMode
            $api['clientCertificateThumbprint'] = if ($TaniumCertificateThumbprint) { $TaniumCertificateThumbprint.ToUpperInvariant() } else { '' }
            $common = @{ Configuration = $configuration; ApiToken = $TaniumApiToken; SecretRoot = (Join-Path $outputRootFull 'no-saved-token'); OperationRoot = $operationRoot }
            $shortName = $env:COMPUTERNAME
            $allApps = @(Get-KNATTaniumInstalledApplication -ComputerName $shortName -MaximumResults 5000 @common -WarningAction SilentlyContinue)
            $localMatches = @($allApps | Where-Object { [string]$_.Name -like '*tanium*' })
            $serverMatches = @(Get-KNATTaniumInstalledApplication -ComputerName $shortName -NameFilter 'Tanium' -MaximumResults 5000 @common -WarningVariable filterWarnings -WarningAction SilentlyContinue)
            $clientSide = @($filterWarnings | Where-Object { ([string]$_) -match 'KNAT_TANIUM_CLIENT_FILTER' }).Count -gt 0
            & $write 'INFO' $s ('Installed applications for this computer: {0} in total; {1} with "tanium" in the name when filtered here; {2} when Tanium filters (client-side fallback used: {3})' -f $allApps.Count, $localMatches.Count, $serverMatches.Count, $clientSide)
            if ($localMatches.Count -eq $serverMatches.Count) { & $write 'PASS' $s 'The name filter gives the same rows as filtering the full list.' }
            else { & $write 'FAIL' $s ('The name filter disagrees with the full list: names found here: {0}' -f (@($localMatches | ForEach-Object { [string]$_.Name } | Select-Object -Unique) -join '; ')) }
            if ($TaniumKnownGroup) {
                $membership = @(Get-KNATTaniumComputerGroup -ComputerName $shortName -GroupName $TaniumKnownGroup @common -WarningAction SilentlyContinue)
                $isMember = ($membership.Count -gt 0 -and [bool]$membership[0].IsMember)
                & $write $(if ($isMember) { 'PASS' } else { 'FAIL' }) $s ("Membership of this computer in the known group '$TaniumKnownGroup': IsMember=$isMember")
            }
            else { & $write 'SKIP' $s 'Known group membership: no -TaniumKnownGroup (name a group the Console shows this computer in).' }
        }
        catch { & $write 'FAIL' $s ('Tanium extra checks: {0}' -f (& $describeError $_)) }
        & $ask $s 'Did the CAC PIN prompt appear, how many times, and was it in front of other windows?'
    }
}

# =========================== Gui ===========================
if ($stages -contains 'Gui') {
    $s = 'Gui'
    try {
        $launcher = Join-Path -Path $packageRoot -ChildPath 'Launcher\KNAT.ps1'
        & $write 'INFO' $s 'Opening the KNAT window. Try the items below, then close it to continue.'
        foreach ($item in @(
                'Type a computer name in the top bar and press Enter: does it connect and show who is signed in?',
                'Open two tiles and use Back (Alt+Left).',
                'On an admin account: are Remote PowerShell and the fix buttons enabled? On a normal account: are they greyed out with a reason?',
                'Start one harmless fix (Flush DNS cache) and one that asks (Restart, then answer No).')) {
            Write-Host "    - $item"
        }
        $null = & $invokeChild @('-NoProfile', '-File', $launcher, '-Mode', 'Gui')
        & $write 'PASS' $s ('The window was opened and closed (exit code {0}).' -f $LASTEXITCODE)
    }
    catch { & $write 'FAIL' $s ('The window could not be opened: {0}' -f (& $describeError $_)) }
    foreach ($question in @(
            'On an admin account that was not elevated: did KNAT offer to relaunch as administrator, and did the relaunch work?',
            'Did typing a computer name in the top bar and pressing Enter connect, and did the signed-in user show with the AD name?',
            'Before the restart question, did the dialog name the signed-in user correctly (user name, AD name, title, Active or Disconnected)?',
            'Does the text look like the chosen design (Corbel text, heavy headings), with nothing cut off or overlapping at this display scaling?',
            'Anything that looked wrong, was slow, or was confusing?')) {
        & $ask $s $question
    }
}

# =========================== report ===========================
$summary = 'Finished in {0:0} s: {1} PASS, {2} FAIL, {3} INFO, {4} SKIP' -f ((Get-Date) - $started).TotalSeconds, $counts.PASS, $counts.FAIL, $counts.INFO, $counts.SKIP
Write-Host $summary
$stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
$lines = @($records | ForEach-Object { '[{0}] {1}: {2}' -f $_.Result, $_.Stage, $_.Text }) + $summary
$encoding = New-Object Text.UTF8Encoding($false)
$fullPath = Join-Path -Path $outputRootFull -ChildPath "knat-fieldtest-$stamp.txt"
$sharePath = Join-Path -Path $outputRootFull -ChildPath "knat-fieldtest-$stamp-share.txt"
$jsonPath = Join-Path -Path $outputRootFull -ChildPath "knat-fieldtest-$stamp.json"
# No report may hold a Tanium API token (they start with 'token-').
$fullText = ($lines -join [Environment]::NewLine) -replace 'token-[A-Za-z0-9]{6,}', 'token-[REMOVED]'
[IO.File]::WriteAllText($fullPath, $fullText + [Environment]::NewLine, $encoding)
$shareHeader = 'KNAT field test, shareable copy: computer, user and directory names, IDs and thumbprints are replaced. Read it before sending.'
[IO.File]::WriteAllText($sharePath, $shareHeader + [Environment]::NewLine + (& $protectText $fullText) + [Environment]::NewLine, $encoding)
# ToArray: wrapping a generic list in @() makes ConvertTo-Json fail ("Argument types do not match").
$jsonText = (ConvertTo-Json -InputObject $records.ToArray() -Depth 4) -replace 'token-[A-Za-z0-9]{6,}', 'token-[REMOVED]'
[IO.File]::WriteAllText($jsonPath, $jsonText, $encoding)
Write-Host "Full report:      $fullPath"
Write-Host "Shareable report: $sharePath   <- send this one"
return [pscustomobject]@{
    PlanOnly    = $false
    Stages      = $stages
    Pass        = $counts.PASS
    Fail        = $counts.FAIL
    Info        = $counts.INFO
    Skip        = $counts.SKIP
    ReportPath  = $fullPath
    SharePath   = $sharePath
    JsonPath    = $jsonPath
}
