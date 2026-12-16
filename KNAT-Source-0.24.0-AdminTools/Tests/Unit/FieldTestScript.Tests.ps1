#Requires -Version 5.1

# Runs the temporary NIPR field test (Tests\Manual\Invoke-KNATFieldTest.ps1) with every KNAT
# command it calls replaced by a stand-in, so its flow, its safety rules and its reports can be
# checked here. Nothing contacts or changes a computer; every file goes under $TestDrive.

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$fieldScript = Join-Path -Path $sourceRoot -ChildPath 'Tests\Manual\Invoke-KNATFieldTest.ps1'

function New-KNATFieldTestError {
    param([Parameter(Mandatory)][string]$Id)
    New-Object System.Management.Automation.ErrorRecord (
        (New-Object System.InvalidOperationException "Refused: $Id"), $Id, [System.Management.Automation.ErrorCategory]::PermissionDenied, $null)
}

Describe 'KNAT field test script' {
    BeforeAll {
        $script:FieldModule = Import-Module -Name $moduleManifest -Force -PassThru
        $global:KNATFieldTestAdminIdentity = [pscustomobject]@{
            ProcessIdentity = 'EXAMPLE\1234567890.adw'; InteractiveIdentity = 'EXAMPLE\1234567890.adw'; AssociationState = 'DirectAdministrativeSession'
            AdministrativeAccountSuffixes = @('.adw', '.adf'); MatchedAdministrativeSuffix = '.adw'; IsAdministrativeAccount = $true
            IsElevated = $true; AdministrativeFeaturesAvailable = $true; ElevationRecommended = $false
        }
        $global:KNATFieldTestSession = [pscustomobject]@{
            UserName = 'jdoe'; AccountName = 'jdoe'; State = 'Active'; SessionId = 2; IsLocalAccount = $false
            DisplayName = 'DOE, JANE A SSgt USAF 377 CS/SCOO'; Title = 'Client Systems Technician'
        }
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
        # Stand-ins read these from the global scope: a mock body does not see this file's script scope.
        Remove-Variable -Name KNATFieldTestAdminIdentity, KNATFieldTestSession, KNATFieldTestActionCalls, KNATFieldTestBootReads -Scope Global -ErrorAction SilentlyContinue
    }

    Mock Write-Host { }
    Mock Start-Sleep { }
    Mock Get-KNATADProvider { [pscustomobject]@{ Name = 'NativeLdap'; Available = $true; Reason = 'ok'; Version = '1' } }
    Mock Get-KNATService { [pscustomobject]@{ Succeeded = $true; Data = [pscustomobject]@{ Services = @([pscustomobject]@{ Name = 'Spooler'; State = 'Running' }) } } }
    Mock Start-KNATRemoteConsole { [pscustomobject]@{ ProcessId = 4242; HostExecutable = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' } }

    It 'parses without errors' {
        $parseErrors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($fieldScript, [ref]$null, [ref]$parseErrors)
        @($parseErrors).Count | Should Be 0
    }

    It 'prints the plan and does nothing else with -PlanOnly' {
        Mock Get-KNATIdentityContext { throw 'tripwire: the plan must not read the identity' }
        Mock Get-KNATEndpointOverview { throw 'tripwire: the plan must not contact a computer' }
        Mock Invoke-KNATEndpointAction { throw 'tripwire: the plan must not run a fix' }
        $root = Join-Path $TestDrive 'plan-only'
        $result = & $fieldScript -OutputRoot $root -All -TestComputer 'PC-TEST-01' -PlanOnly
        $result.PlanOnly | Should Be $true
        ($result.Stages -join ',') | Should BeExactly 'Environment,Identity,Endpoint,Build,Fixes,Console,Tanium,Gui'
        (@($result.Plan) -join "`n") | Should Match 'Fixes\s+CHANGES PC-TEST-01'
        (@($result.Plan) -join "`n") | Should Match 'Tanium\s+SKIPPED: needs -TaniumServerUrl'
        Test-Path -LiteralPath $root | Should Be $false
    }

    It 'leaves the disruptive stage out of -All and skips stages that need a test computer' {
        $result = & $fieldScript -OutputRoot (Join-Path $TestDrive 'plan-2') -Stage Fixes, Disruptive, Console -PlanOnly
        (@($result.Plan) -join "`n") | Should Match 'Fixes\s+SKIPPED: needs -TestComputer'
        (@($result.Plan) -join "`n") | Should Match 'Disruptive\s+SKIPPED: needs -TestComputer'
        $all = & $fieldScript -OutputRoot (Join-Path $TestDrive 'plan-3') -All -PlanOnly
        ($all.Stages -contains 'Disruptive') | Should Be $false
    }

    It 'refuses an output folder inside Documents\KNAT or inside the package' {
        $inside = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'KNAT\field-test-should-not-exist'
        $failure = $null
        try { $null = & $fieldScript -OutputRoot $inside -PlanOnly } catch { $failure = $_ }
        $failure.Exception.Message | Should Match 'must be outside'
        Test-Path -LiteralPath $inside | Should Be $false
        $failure = $null
        try { $null = & $fieldScript -OutputRoot (Join-Path $sourceRoot 'Tests\field-out') -PlanOnly } catch { $failure = $_ }
        $failure.Exception.Message | Should Match 'must be outside'
    }

    It 'runs every fix with -WhatIf and then for real, the disruptive ones without -Force, and writes the three reports' {
        $global:KNATFieldTestActionCalls = New-Object 'System.Collections.Generic.List[object]'
        $global:KNATFieldTestBootReads = 0
        Mock Get-KNATIdentityContext { $global:KNATFieldTestAdminIdentity }
        Mock Get-KNATEndpointOverview {
            $global:KNATFieldTestBootReads++
            # The boot time moves forward once the restart has been asked for.
            $restarted = @($global:KNATFieldTestActionCalls | Where-Object { $_.Action -eq 'RestartComputer' -and -not $_.WhatIf -and $_.ComputerName -ne '.' }).Count -gt 0
            [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = [pscustomobject]@{
                    ComputerName = 'PC-TEST-01'; DnsHostName = 'pc-test-01.example.mil'; Domain = 'example.mil'; Reachable = $true
                    OperatingSystem = 'Windows 11 Enterprise'; OsVersion = '23H2'; Model = 'Latitude 7440'; SerialNumber = 'SN123456'
                    UptimeText = '3 d 4 h'; PendingRestart = $false; PendingRestartState = 'NotPending'; Warnings = @()
                    LastBoot = $(if ($restarted) { [datetime]'2026-12-14T12:00:00' } else { [datetime]'2026-12-10T08:00:00' })
                } }
        }
        Mock Get-KNATSignedInUser {
            $loggedOff = @($global:KNATFieldTestActionCalls | Where-Object { $_.Action -eq 'LogOffSession' -and -not $_.WhatIf }).Count -gt 0
            $sessions = if ($loggedOff) { @() } else { @($global:KNATFieldTestSession) }
            [pscustomobject]@{ Reachable = $true; Sessions = $sessions; SignedInCount = @($sessions).Count; ActiveCount = @($sessions).Count
                DirectoryLookup = 'Resolved'; CollectionProvider = 'TerminalServicesApi'; Warnings = @() }
        }
        Mock Invoke-KNATEndpointAction {
            $global:KNATFieldTestActionCalls.Add([pscustomobject]@{
                    ComputerName = $ComputerName; Action = $Action; Name = $Name; SessionId = $SessionId
                    WhatIf = [bool]$WhatIfPreference; Force = [bool]$Force; ConfirmGiven = $PSBoundParameters.ContainsKey('Confirm')
                })
            if ($Action -eq 'RestartComputer' -and $ComputerName -eq '.') { throw (New-KNATFieldTestError 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED') }
            if ($Action -eq 'StopProcess' -and $Name -eq 'lsass.exe') { throw (New-KNATFieldTestError 'KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS') }
            $status = if ($WhatIfPreference) { 'WhatIf' } else { 'Succeeded' }
            [pscustomobject]@{ Status = $status; Succeeded = (-not $WhatIfPreference); Changed = (-not $WhatIfPreference)
                Data = [pscustomobject]@{ ReturnCode = 0; SignedInCheck = 'NotRequired'; Message = 'done' }; Error = $null }
        }
        Mock Read-Host { 'RESTART PC-TEST-01' }

        $root = Join-Path $TestDrive 'full'
        $result = & $fieldScript -OutputRoot $root -Stage Identity, Endpoint, Fixes, Disruptive, Console -TestComputer 'PC-TEST-01' `
            -TestProcessName 'notepad.exe' -LogOffUserName 'jdoe' -IncludeRestart

        $result.Fail | Should Be 0
        $full = [IO.File]::ReadAllText($result.ReportPath)
        $share = [IO.File]::ReadAllText($result.SharePath)
        Test-Path -LiteralPath $result.JsonPath | Should Be $true
        # Windows PowerShell 5.1 returns a JSON array as one object, so the rows are counted through the pipeline.
        $jsonRecords = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($result.JsonPath))
        @($jsonRecords | ForEach-Object { $_ }).Count | Should BeGreaterThan 20

        # Every fix that does not interrupt a user: once with -WhatIf, once for real, never forced.
        $calls = @($global:KNATFieldTestActionCalls.ToArray())
        foreach ($action in @('ClearDnsCache', 'UpdateGroupPolicy', 'ConfigMgrMachinePolicy', 'ConfigMgrHardwareInventory', 'ConfigMgrSoftwareInventory',
                'ConfigMgrSoftwareUpdateScan', 'ConfigMgrSoftwareUpdateEvaluation', 'ConfigMgrApplicationEvaluation', 'RestartService',
                'RestartTaniumClient', 'ClearPrintQueue')) {
            $forAction = @($calls | Where-Object { $_.Action -eq $action })
            $forAction.Count | Should Be 2
            $forAction[0].WhatIf | Should Be $true
            $forAction[1].WhatIf | Should Be $false
            $forAction[1].ComputerName | Should BeExactly 'PC-TEST-01'
        }
        @($calls | Where-Object { $_.Force }).Count | Should Be 0
        # Nothing real ever targets this computer, and the two refusals were asked for with -WhatIf.
        @($calls | Where-Object { $_.ComputerName -ne 'PC-TEST-01' -and -not $_.WhatIf }).Count | Should Be 0
        @($calls | Where-Object { $_.Action -eq 'RestartComputer' -and $_.ComputerName -eq '.' -and $_.WhatIf }).Count | Should Be 1
        @($calls | Where-Object { $_.Name -eq 'lsass.exe' -and $_.WhatIf }).Count | Should Be 1
        # The disruptive ones run without -Force and without -Confirm:$false, so KNAT itself can ask.
        foreach ($action in @('StopProcess', 'LogOffSession', 'RestartComputer')) {
            $real = @($calls | Where-Object { $_.Action -eq $action -and -not $_.WhatIf -and $_.ComputerName -eq 'PC-TEST-01' })
            $real.Count | Should Be 1
            $real[0].ConfirmGiven | Should Be $false
        }
        @($calls | Where-Object { $_.Action -eq 'LogOffSession' })[0].SessionId | Should Be 2
        @($calls | Where-Object { $_.Action -eq 'ShutDownComputer' }).Count | Should Be 0

        $full | Should Match '\[PASS\] Fixes: Restart of this computer is refused \(WhatIf\): refused as it should be \(KNAT_ENDPOINT_ACTION_LOCAL_REFUSED\)'
        $full | Should Match '\[PASS\] Fixes: Ending lsass.exe is refused'
        $full | Should Match '\[PASS\] Disruptive: After the log off, sessions left for jdoe: 0'
        $full | Should Match '\[PASS\] Disruptive: PC-TEST-01 restarted and answers again'
        $full | Should Match '\[PASS\] Console: Remote PowerShell window started: process 4242'
        $full | Should Match 'AD name found=True \(DOE, JANE A SSgt USAF 377 CS/SCOO\)'

        # The shareable copy names nobody and no computer.
        foreach ($secret in @('PC-TEST-01', 'jdoe', 'DOE, JANE', 'Client Systems Technician', '1234567890', 'example.mil', 'SN123456', $env:COMPUTERNAME)) {
            $share.Contains($secret) | Should Be $false
        }
        $share | Should Match '\[TEST-PC\]'
        $share | Should Match '\[AD-NAME-1\]'
        $share | Should Match '^KNAT field test, shareable copy'
    }

    It 'does not restart when the confirmation text is not typed' {
        $global:KNATFieldTestActionCalls = New-Object 'System.Collections.Generic.List[object]'
        Mock Get-KNATIdentityContext { $global:KNATFieldTestAdminIdentity }
        Mock Get-KNATEndpointOverview { throw 'not needed' }
        Mock Get-KNATSignedInUser { throw 'not needed' }
        Mock Invoke-KNATEndpointAction { $global:KNATFieldTestActionCalls.Add($Action) }
        Mock Read-Host { 'yes' }
        $result = & $fieldScript -OutputRoot (Join-Path $TestDrive 'no-restart') -Stage Disruptive -TestComputer 'PC-TEST-01' -IncludeRestart
        $global:KNATFieldTestActionCalls.Count | Should Be 0
        [IO.File]::ReadAllText($result.ReportPath) | Should Match '\[SKIP\] Disruptive: Restart: the confirmation text was not typed\.'
    }

    It 'logs off the user picked from the signed-in list, or nobody when Enter is pressed' {
        Mock Get-KNATIdentityContext { $global:KNATFieldTestAdminIdentity }
        Mock Get-KNATEndpointOverview { throw 'not needed' }
        Mock Get-KNATSignedInUser {
            $loggedOff = @($global:KNATFieldTestActionCalls | Where-Object { $_.Action -eq 'LogOffSession' }).Count -gt 0
            $sessions = if ($loggedOff) { @() } else { @($global:KNATFieldTestSession) }
            [pscustomobject]@{ Reachable = $true; Sessions = $sessions; SignedInCount = @($sessions).Count; Warnings = @() }
        }
        Mock Invoke-KNATEndpointAction {
            $global:KNATFieldTestActionCalls.Add([pscustomobject]@{ Action = $Action; SessionId = $SessionId; ConfirmGiven = $PSBoundParameters.ContainsKey('Confirm') })
            [pscustomobject]@{ Status = 'Succeeded'; Succeeded = $true; Changed = $true
                Data = [pscustomobject]@{ ReturnCode = 0; SignedInCheck = 'UsersSignedIn'; Message = 'done' }; Error = $null }
        }

        $global:KNATFieldTestActionCalls = New-Object 'System.Collections.Generic.List[object]'
        Mock Read-Host { '1' }
        $result = & $fieldScript -OutputRoot (Join-Path $TestDrive 'pick') -Stage Disruptive -TestComputer 'PC-TEST-01' -PickLogOffUser
        $calls = @($global:KNATFieldTestActionCalls.ToArray())
        $calls.Count | Should Be 1
        $calls[0].Action | Should Be 'LogOffSession'
        $calls[0].SessionId | Should Be 2
        $calls[0].ConfirmGiven | Should Be $false
        [IO.File]::ReadAllText($result.ReportPath) | Should Match '\[PASS\] Disruptive: After the log off, sessions left for jdoe: 0'
        $share = [IO.File]::ReadAllText($result.SharePath)
        foreach ($secret in @('jdoe', 'DOE, JANE', 'PC-TEST-01')) { $share.Contains($secret) | Should Be $false }

        $global:KNATFieldTestActionCalls = New-Object 'System.Collections.Generic.List[object]'
        Mock Read-Host { '' }
        $result = & $fieldScript -OutputRoot (Join-Path $TestDrive 'pick-none') -Stage Disruptive -TestComputer 'PC-TEST-01' -PickLogOffUser
        $global:KNATFieldTestActionCalls.Count | Should Be 0
        [IO.File]::ReadAllText($result.ReportPath) | Should Match '\[SKIP\] Disruptive: Log off: no user was picked\.'

        $global:KNATFieldTestActionCalls = New-Object 'System.Collections.Generic.List[object]'
        $result = & $fieldScript -OutputRoot (Join-Path $TestDrive 'by-domain-name') -Stage Disruptive -TestComputer 'PC-TEST-01' -LogOffUserName 'EXAMPLE\jdoe'
        @($global:KNATFieldTestActionCalls.ToArray())[0].SessionId | Should Be 2
    }

    It 'reads the Tanium token typed or pasted, or takes one token from the clipboard and clears it' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($fieldScript, [ref]$null, [ref]$null)
        $assignment = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left.Extent.Text -eq '$readTaniumToken' }, $true)
        $readToken = [scriptblock]::Create($assignment.Right.Extent.Text.Trim().TrimStart('{').TrimEnd('}'))

        $typed = New-Object System.Security.SecureString
        foreach ($c in 'token-typed'.ToCharArray()) { $typed.AppendChar($c) }
        $global:KNATFieldTestTyped = $typed
        Mock Read-Host { $global:KNATFieldTestTyped }
        Mock Get-Clipboard { throw 'the clipboard must not be read when a token was typed' }
        Mock Set-Clipboard { }
        (& $readToken).Length | Should Be 11

        Mock Read-Host { New-Object System.Security.SecureString }
        Mock Get-Clipboard { "  token-abc123`r`n" }
        $fromClipboard = & $readToken
        $fromClipboard.Length | Should Be 12
        $fromClipboard.IsReadOnly() | Should Be $true
        Assert-MockCalled Set-Clipboard -Times 1 -Exactly -Scope It

        Mock Get-Clipboard { 'not a token' }
        { & $readToken } | Should Throw 'the clipboard does not hold one'
        Remove-Variable -Name KNATFieldTestTyped -Scope Global -ErrorAction SilentlyContinue
    }

    It 'skips the fixes on a session that is not an elevated admin account, and checks that KNAT refuses' {
        $global:KNATFieldTestActionCalls = New-Object 'System.Collections.Generic.List[object]'
        Mock Get-KNATIdentityContext {
            [pscustomobject]@{ ProcessIdentity = 'EXAMPLE\jdoe'; InteractiveIdentity = 'EXAMPLE\jdoe'; AssociationState = 'StandardUserOnly'
                AdministrativeAccountSuffixes = @('.adw', '.adf'); MatchedAdministrativeSuffix = $null; IsAdministrativeAccount = $false
                IsElevated = $false; AdministrativeFeaturesAvailable = $false; ElevationRecommended = $false }
        }
        Mock Invoke-KNATEndpointAction {
            $global:KNATFieldTestActionCalls.Add([pscustomobject]@{ Action = $Action; WhatIf = [bool]$WhatIfPreference })
            throw (New-KNATFieldTestError 'KNAT_ADMIN_ACCOUNT_REQUIRED')
        }
        $result = & $fieldScript -OutputRoot (Join-Path $TestDrive 'normal') -Stage Identity, Fixes, Disruptive, Console -TestComputer 'PC-TEST-01' -IncludeRestart
        $text = [IO.File]::ReadAllText($result.ReportPath)
        $result.Fail | Should Be 0
        $global:KNATFieldTestActionCalls.Count | Should Be 1
        $global:KNATFieldTestActionCalls[0].WhatIf | Should Be $true
        $text | Should Match '\[PASS\] Fixes: Refusal on a non-admin session \(WhatIf\): refused as it should be \(KNAT_ADMIN_ACCOUNT_REQUIRED\)'
        $text | Should Match '\[SKIP\] Disruptive: This session is not an elevated admin account\.'
        $text | Should Match '\[SKIP\] Console: This session is not an elevated admin account\.'
        Assert-MockCalled Start-KNATRemoteConsole -Times 0 -Exactly -Scope It
    }
}
