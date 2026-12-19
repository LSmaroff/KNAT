#Requires -Version 5.1
# Invoke-KNATEndpointAction and Start-KNATRemoteConsole (0.23.0).
#
# SAFETY: no test in this file may restart, shut down, or sign out anything, stop a process or a
# service, clear a print queue, refresh policy, or open a window. Every state-changing path runs
# against a mock of the single private seam Invoke-KNATEndpointCimMethod (or, for the console,
# Start-KNATConsoleProcess), and tripwire mocks fail the test if Invoke-CimMethod, a CIM
# session, or Start-Process is reached. The last Describe block makes real calls through the
# seam, but only read-only methods (GetOwner, GetStringValue) on the local computer.

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function New-KNATEndpointActionTestConfiguration {
    & (Get-Module -Name KNAT) {
        Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
    }
}

function New-KNATEndpointActionTestUser {
    param ([string]$UserName, [int]$SessionId, [string]$State = 'Active', [string]$DisplayName, [string]$Title, [string]$SessionName = 'console')
    $user = [pscustomobject]@{
        ComputerName = 'KNAT-TEST-01'; UserName = $UserName; Domain = 'CORP'; AccountName = ('CORP\{0}' -f $UserName)
        SessionId = $SessionId; SessionName = $SessionName; State = $State; LogonTime = [datetime]'2026-12-14T08:00:00'; IdleTime = $null
        DisplayName = if ([string]::IsNullOrWhiteSpace($DisplayName)) { $null } else { $DisplayName }
        Title = if ([string]::IsNullOrWhiteSpace($Title)) { $null } else { $Title }
        IsLocalAccount = $false; RawText = $null
    }
    $user.PSObject.TypeNames.Insert(0, 'KNAT.SignedInUser')
    $user
}

function New-KNATEndpointActionTestReport {
    param ([object[]]$Users = @(), [bool]$Reachable = $true, [string[]]$Warnings = @())
    $report = [pscustomobject]@{
        SchemaVersion = '1.0'; ComputerName = 'KNAT-TEST-01'; Reachable = $Reachable; Sessions = [object[]]@($Users)
        SignedInCount = if ($Reachable) { @($Users).Count } else { $null }
        ActiveCount = if ($Reachable) { @($Users | Where-Object { $_.State -eq 'Active' }).Count } else { $null }
        DirectoryLookup = 'Resolved'; CollectionProvider = 'TerminalServicesApi'; Warnings = [string[]]@($Warnings); RetrievedAt = [datetimeoffset]::Now
    }
    $report.PSObject.TypeNames.Insert(0, 'KNAT.SignedInUserReport')
    $report
}

# Creates the state that the mocks read and write. The mocks run inside the module, so the
# state is stored there; the test keeps a reference to the same hashtable.
function New-KNATEndpointActionTestState {
    $state = @{
        Identity       = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890.adw'; IsElevated = $true; IsAdministrativeAccount = $true }
        Calls          = (New-Object System.Collections.ArrayList)
        Queries        = (New-Object System.Collections.ArrayList)
        Prompts        = (New-Object System.Collections.ArrayList)
        SignedInCalls  = (New-Object System.Collections.ArrayList)
        ConsoleCalls   = (New-Object System.Collections.ArrayList)
        ContextCount   = 0
        ContextError   = $null
        WithCimSession = $false
        RemoteCalls    = (New-Object System.Collections.ArrayList)
        ReturnCodes    = @{}
        SeamErrors     = @{}
        StopHangs      = $false
        OsName         = 'KNAT-TEST-01'
        Services       = @(
            @{ Name = 'Spooler'; DisplayName = 'Print Spooler'; State = 'Running' }
            @{ Name = 'Tanium Client'; DisplayName = 'Tanium Client'; State = 'Running' }
            @{ Name = 'wuauserv'; DisplayName = 'Windows Update'; State = 'Stopped' }
            @{ Name = "O'Brien Agent"; DisplayName = "O'Brien Agent"; State = 'Running' }
        )
        Processes      = @(
            @{ Name = 'notepad.exe'; ProcessId = 1234; SessionId = 1 }
            @{ Name = 'notepad.exe'; ProcessId = 1300; SessionId = 2 }
            @{ Name = 'excel.exe'; ProcessId = 2200; SessionId = 1 }
            @{ Name = 'lsass.exe'; ProcessId = 700; SessionId = 0 }
        )
        Printers       = @('HP LaserJet 4')
        SignedInReport = (New-KNATEndpointActionTestReport)
        SignedInError  = $null
        ConfirmAnswer  = $true
    }
    & (Get-Module -Name KNAT) { param ($State) $script:KNATEndpointActionTest = $State } $state
    $state
}

function Get-KNATEndpointActionTestError {
    param ([Parameter(Mandatory)][scriptblock]$ScriptBlock)
    try { $null = & $ScriptBlock } catch { return $_ }
    return $null
}

function Get-KNATEndpointActionTestRecordCount {
    param ([string]$Root)
    if (-not (Test-Path -LiteralPath $Root)) { return 0 }
    return @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force).Count
}

# The parameters that each action needs, for tests that walk the whole catalog.
function Get-KNATEndpointActionTestParameters {
    param ([string]$Action)
    switch ($Action) {
        'LogOffSession' { return @{ SessionId = 3 } }
        'StartService' { return @{ Name = 'wuauserv' } }
        'StopService' { return @{ Name = 'Spooler' } }
        'RestartService' { return @{ Name = 'Spooler' } }
        'StopProcess' { return @{ ProcessId = 1234 } }
        default { return @{} }
    }
}

Describe 'KNAT endpoint action catalog and static source checks' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:Catalog = @(& (Get-Module KNAT) { Get-KNATEndpointActionDefinition })
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Context 'Catalog' {
        It 'lists exactly the actions that Invoke-KNATEndpointAction accepts, in the same order' {
            $validateSet = (Get-Command -Module KNAT -Name Invoke-KNATEndpointAction).Parameters['Action'].Attributes |
                Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
            (@($script:Catalog.Name) -join ',') | Should Be (@($validateSet.ValidValues) -join ',')
            $script:Catalog.Count | Should Be 17
            @($script:Catalog.Name | Select-Object -Unique).Count | Should Be 17
        }

        It 'describes every action with the fields the GUI needs' {
            $groups = @('Power', 'Session', 'Service', 'Process', 'Print', 'Network', 'Policy', 'ConfigMgr', 'Tanium')
            foreach ($definition in $script:Catalog) {
                $definition.PSObject.TypeNames[0] | Should Be 'KNAT.EndpointActionDefinition'
                foreach ($name in @('Name', 'DisplayName', 'Group', 'Disruptive', 'RequiresName', 'RequiresSessionId', 'RequiresProcessId', 'Description')) {
                    ($null -ne $definition.PSObject.Properties[$name]) | Should Be $true
                }
                $definition.DisplayName | Should Not BeNullOrEmpty
                ($groups -contains $definition.Group) | Should Be $true
                ($definition.Disruptive -is [bool]) | Should Be $true
                ($definition.RequiresName -is [bool]) | Should Be $true
                ($definition.RequiresSessionId -is [bool]) | Should Be $true
                ($definition.RequiresProcessId -is [bool]) | Should Be $true
                $definition.Description | Should Match '^[A-Z].+\.$'
            }
            (@($script:Catalog.Group | Select-Object -Unique) -join ',') | Should Be ($groups -join ',')
        }

        It 'marks restart, shutdown, sign-out and end-process as the disruptive actions' {
            (@($script:Catalog | Where-Object Disruptive | ForEach-Object Name) -join ',') | Should Be 'RestartComputer,ShutDownComputer,LogOffSession,StopProcess'
            (@($script:Catalog | Where-Object RequiresName | ForEach-Object Name) -join ',') | Should Be 'StartService,StopService,RestartService'
            (@($script:Catalog | Where-Object RequiresSessionId | ForEach-Object Name) -join ',') | Should Be 'LogOffSession'
            @($script:Catalog | Where-Object RequiresProcessId).Count | Should Be 0
            (@($script:Catalog | Where-Object AcceptsProcessId | ForEach-Object Name) -join ',') | Should Be 'StopProcess'
            (@($script:Catalog | Where-Object AcceptsName | ForEach-Object Name) -join ',') | Should Be 'StartService,StopService,RestartService,StopProcess,ClearPrintQueue'
            (@($script:Catalog | Where-Object Group -eq 'ConfigMgr').Count) | Should Be 6
            (@($script:Catalog | Where-Object Group -eq 'Power' | ForEach-Object Name) -join ',') | Should Be 'RestartComputer,ShutDownComputer'
        }

        It 'returns one definition by name and nothing for an unknown name' {
            $one = @(& (Get-Module KNAT) { Get-KNATEndpointActionDefinition -Name 'restarttaniumclient' })
            $one.Count | Should Be 1
            $one[0].Name | Should Be 'RestartTaniumClient'
            $one[0].Group | Should Be 'Tanium'
            @(& (Get-Module KNAT) { Get-KNATEndpointActionDefinition -Name 'FormatDisk' }).Count | Should Be 0
        }
    }

    Context 'Command shape' {
        It 'declares Invoke-KNATEndpointAction as a state-changing command with the agreed parameters' {
            $command = Get-Command -Module KNAT -Name Invoke-KNATEndpointAction
            $binding = $command.ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }
            $binding.SupportsShouldProcess | Should Be $true
            $binding.ConfirmImpact | Should Be ([System.Management.Automation.ConfirmImpact]::Medium)
            $expected = [ordered]@{
                ComputerName = [string]; Action = [string]; Name = [string]; SessionId = [int]; ProcessId = [int]
                Force = [switch]; Configuration = [object]; TimeoutSeconds = [int]; OperationRoot = [string]
            }
            foreach ($name in $expected.Keys) {
                $command.Parameters.ContainsKey($name) | Should Be $true
                $command.Parameters[$name].ParameterType | Should Be $expected[$name]
            }
            $command.Parameters.ContainsKey('WhatIf') | Should Be $true
            foreach ($name in @('ComputerName', 'Action')) {
                @($command.Parameters[$name].Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] -and $_.Mandatory }).Count | Should Be 1
            }
        }

        It 'declares the other endpoint commands with the agreed parameters' {
            $console = Get-Command -Module KNAT -Name Start-KNATRemoteConsole
            ($console.ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }).SupportsShouldProcess | Should Be $true
            $console.Parameters['ComputerName'].ParameterType | Should Be ([string])
            $console.Parameters['PassThru'].ParameterType | Should Be ([switch])
            $console.Parameters.ContainsKey('Configuration') | Should Be $true

            $signedIn = Get-Command -Module KNAT -Name Get-KNATSignedInUser
            $signedIn.Parameters['ComputerName'].ParameterType | Should Be ([string])
            $signedIn.Parameters['TimeoutSeconds'].ParameterType | Should Be ([int])
            $signedIn.Parameters['SkipDirectoryLookup'].ParameterType | Should Be ([switch])
            $signedIn.Parameters.ContainsKey('Configuration') | Should Be $true
            $signedIn.Parameters.ContainsKey('WhatIf') | Should Be $false

            $overview = Get-Command -Module KNAT -Name Get-KNATEndpointOverview
            foreach ($name in @('InputObject', 'TimeoutSeconds', 'OperationRoot')) { $overview.Parameters.ContainsKey($name) | Should Be $true }
            $overview.Parameters.ContainsKey('WhatIf') | Should Be $false
        }
    }

    Context 'Static source checks' {
        $moduleRoot = Join-Path $sourceRoot 'Source\KNAT'
        $allSource = @(Get-ChildItem -LiteralPath $moduleRoot -Filter '*.ps1' -File -Recurse)
        $endpointFolders = @(
            (Join-Path $moduleRoot 'Private\Endpoint'), (Join-Path $moduleRoot 'Public\Endpoint'), (Join-Path $moduleRoot 'Private\Identity')
        )
        $endpointFiles = @(foreach ($folder in $endpointFolders) { Get-ChildItem -LiteralPath $folder -Filter '*.ps1' -File })

        function Get-KNATEndpointTestCommandNames {
            param ([string]$Path)
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$parseErrors)
            if (@($parseErrors).Count -gt 0) { throw "Parse errors in $Path" }
            @($ast.FindAll({ param ($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) |
                    ForEach-Object { $_.GetCommandName() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        }

        It 'has endpoint source files to check' {
            ($endpointFiles.Count -ge 20) | Should Be $true
            ($allSource.Count -gt $endpointFiles.Count) | Should Be $true
        }

        It 'calls Invoke-CimMethod for endpoint actions only in the seam' {
            # Every other caller below existed before 0.23.0 and only reads: registry values,
            # process owners, BitLocker status, and the ConfigMgr restart-pending flag. 0.24.0 adds
            # Invoke-KNATCimReadMethod, which reads the BitLocker recovery password.
            $readOnlyCallers = @(
                'Get-KNATBitLockerStatusTarget.ps1', 'Get-KNATCimRegistryValue.ps1', 'Get-KNATInteractiveIdentity.ps1',
                'Get-KNATNetworkConnectionInventoryTarget.ps1', 'Get-KNATPendingRestartTarget.ps1',
                'Get-KNATProcessInventoryTarget.ps1', 'Invoke-KNATCimReadMethod.ps1', 'Invoke-KNATCimRegistryMethod.ps1'
            )
            $callers = New-Object System.Collections.Generic.List[string]
            foreach ($file in $allSource) {
                $names = @(Get-KNATEndpointTestCommandNames -Path $file.FullName)
                if ($names -contains 'Invoke-CimMethod' -or $names -contains 'icim') { $callers.Add($file.Name) }
                # The older WMI entry points are not used anywhere.
                foreach ($forbidden in @('Invoke-WmiMethod', 'Get-WmiObject', 'gwmi', 'iwmi', 'Remove-WmiObject', 'Set-WmiInstance')) {
                    ($names -contains $forbidden) | Should Be $false
                }
                $text = [IO.File]::ReadAllText($file.FullName)
                ($text -match '\[wmi(class|searcher)?\]') | Should Be $false
                ($text -match '\.InvokeMethod\(') | Should Be $false
            }
            # Invoke-KNATEndpointRemoteCommand.ps1 holds a script block that runs on the remote
            # computer itself (SMS_Client methods fail through a remote CIM session).
            $expected = @($readOnlyCallers + 'Invoke-KNATEndpointCimMethod.ps1' + 'Invoke-KNATEndpointRemoteCommand.ps1' | Sort-Object)
            (@($callers | Sort-Object -Unique) -join ',') | Should Be ($expected -join ',')

            # The method names that change an endpoint appear in no file that calls
            # Invoke-CimMethod directly, so those files cannot run an endpoint action.
            foreach ($name in $readOnlyCallers) {
                $file = @($allSource | Where-Object Name -eq $name)[0]
                $text = [IO.File]::ReadAllText($file.FullName)
                $text | Should Not Match '(?i)Win32Shutdown|TriggerSchedule|CancelAllJobs|StopService|StartService|Terminate|MethodName\s*=?\s*[''"]?Create'
            }
        }

        It 'changes an endpoint only through the seam function' {
            $seamCallers = New-Object System.Collections.Generic.List[string]
            foreach ($file in $allSource) {
                if (@(Get-KNATEndpointTestCommandNames -Path $file.FullName) -contains 'Invoke-KNATEndpointCimMethod') { $seamCallers.Add($file.Name) }
            }
            (@($seamCallers | Sort-Object) -join ',') | Should Be 'Invoke-KNATEndpointActionCore.ps1,Invoke-KNATEndpointProcessCommand.ps1,Invoke-KNATEndpointServiceAction.ps1'
            $seam = [IO.File]::ReadAllText((Join-Path $moduleRoot 'Private\Endpoint\Invoke-KNATEndpointCimMethod.ps1'))
            $seam | Should Match 'Invoke-CimMethod @parameters'
            $seam | Should Match 'Get-KNATCimOperationTimeout'
        }

        It 'uses no remoting, computer, process, or service cmdlet in the endpoint code' {
            $forbiddenNames = @(
                'Invoke-Command', 'icm', 'Restart-Computer', 'Stop-Computer', 'Stop-Process', 'kill', 'spps',
                'Restart-Service', 'Stop-Service', 'spsv', 'Start-Service', 'sasv', 'Enter-PSSession', 'New-PSSession',
                'New-CimSession', 'Invoke-Expression', 'iex', 'shutdown.exe', 'shutdown', 'taskkill.exe', 'taskkill', 'sc.exe', 'net.exe'
            )
            $offenders = New-Object System.Collections.Generic.List[string]
            foreach ($file in $endpointFiles) {
                foreach ($name in @(Get-KNATEndpointTestCommandNames -Path $file.FullName)) {
                    # The remoting seam is the one place Invoke-Command is allowed.
                    if ($file.Name -eq 'Invoke-KNATEndpointRemoteCommand.ps1' -and $name -eq 'Invoke-Command') { continue }
                    # 0.24.0: the remote session seam opens one session for uninstall, update,
                    # script, and file-copy operations.
                    if ($file.Name -eq 'Invoke-KNATRemoteSessionOperation.ps1' -and $name -in @('Invoke-Command', 'New-PSSession')) { continue }
                    if ($forbiddenNames -contains $name) { $offenders.Add(('{0}:{1}' -f $file.Name, $name)) }
                }
            }
            ($offenders.ToArray() -join ',') | Should BeExactly ''
        }

        It 'runs PowerShell remoting for an endpoint action only in its seam, with a fixed script block' {
            $callers = New-Object System.Collections.Generic.List[string]
            foreach ($file in $allSource) {
                $names = @(Get-KNATEndpointTestCommandNames -Path $file.FullName)
                if ($names -contains 'Invoke-Command' -or $names -contains 'icm') { $callers.Add($file.Name) }
            }
            (@($callers | Sort-Object -Unique) -join ',') | Should BeExactly 'Invoke-KNATEndpointRemoteCommand.ps1,Invoke-KNATRemoteSessionOperation.ps1'
            $sessionCallers = @($allSource | Where-Object { @(Get-KNATEndpointTestCommandNames -Path $_.FullName) -contains 'Invoke-KNATRemoteSessionOperation' } | ForEach-Object Name | Sort-Object)
            ($sessionCallers -join ',') | Should BeExactly 'Copy-KNATFileToComputer.ps1,Get-KNATStorageMap.ps1,Install-KNATUpdatePackage.ps1,Invoke-KNATPackageDeployment.ps1,Invoke-KNATScript.ps1,Remove-KNATUserProfile.ps1,Uninstall-KNATSoftware.ps1'
            $sessionSeam = [IO.File]::ReadAllText((Join-Path $moduleRoot 'Private\Endpoint\Invoke-KNATRemoteSessionOperation.ps1'))
            $sessionSeam | Should Match "ValidateSet\('UninstallSoftware', 'InstallUpdatePackage', 'RunScript', 'CopyFile', 'RemoveUserProfiles', 'DeployPackage', 'ScanStorage'\)"
            $sessionSeam | Should Not Match '(?i)Invoke-Expression|\[scriptblock\]::Create|Win32Shutdown|Restart-Computer'
            $remoteCallers = @($allSource | Where-Object { @(Get-KNATEndpointTestCommandNames -Path $_.FullName) -contains 'Invoke-KNATEndpointRemoteCommand' } | ForEach-Object Name)
            ($remoteCallers -join ',') | Should BeExactly 'Invoke-KNATEndpointActionCore.ps1'
            $seam = [IO.File]::ReadAllText((Join-Path $moduleRoot 'Private\Endpoint\Invoke-KNATEndpointRemoteCommand.ps1'))
            $seam | Should Match "ValidateSet\('ConfigMgrTriggerSchedule'\)"
            $seam | Should Match 'ValidatePattern'
            $seam | Should Match "MethodName 'TriggerSchedule'"
            $seam | Should Match 'Get-KNATCimOperationTimeout'
            $seam | Should Not Match '(?i)Invoke-Expression|\[scriptblock\]::Create|Win32Shutdown|Terminate'
        }

        It 'starts a process only in the console seam' {
            $starters = New-Object System.Collections.Generic.List[string]
            foreach ($file in $endpointFiles) {
                $names = @(Get-KNATEndpointTestCommandNames -Path $file.FullName)
                if ($names -contains 'Start-Process' -or $names -contains 'saps' -or $names -contains 'start') { $starters.Add($file.Name) }
                $text = [IO.File]::ReadAllText($file.FullName)
                ($text -match 'Diagnostics\.Process\]::Start|ProcessStartInfo') | Should Be $false
            }
            (@($starters.ToArray() | Sort-Object) -join ',') | Should BeExactly 'Invoke-KNATGpResult.ps1,Invoke-KNATLocalScript.ps1,Invoke-KNATRemoteSessionOperation.ps1,Start-KNATConsoleProcess.ps1'
            $consoleCallers = @($allSource | Where-Object { @(Get-KNATEndpointTestCommandNames -Path $_.FullName) -contains 'Start-KNATConsoleProcess' } | ForEach-Object Name | Sort-Object)
            ($consoleCallers -join ',') | Should BeExactly 'Start-KNATRemoteConsole.ps1,Start-KNATRemoteTool.ps1'
            $gpResultCallers = @($allSource | Where-Object { @(Get-KNATEndpointTestCommandNames -Path $_.FullName) -contains 'Invoke-KNATGpResult' } | ForEach-Object Name)
            ($gpResultCallers -join ',') | Should BeExactly 'Export-KNATGroupPolicyReport.ps1'
            $gpSeam = [IO.File]::ReadAllText((Join-Path $moduleRoot 'Private\Endpoint\Invoke-KNATGpResult.ps1'))
            $gpSeam | Should Match 'System32\\gpresult\.exe'
        }

        It 'keeps one function with help in each endpoint file, in CRLF ASCII without a byte-order mark' {
            $testFiles = @('EndpointIdentity.Tests.ps1', 'EndpointOverview.Tests.ps1', 'EndpointAction.Tests.ps1') | ForEach-Object { Get-Item -LiteralPath (Join-Path $PSScriptRoot $_) }
            $otherFiles = @(
                (Get-Item -LiteralPath (Join-Path $sourceRoot 'Documentation\ENDPOINT-ACTIONS.md') -ErrorAction Stop)
                (Get-Item -LiteralPath (Join-Path $moduleRoot 'Config\default.settings.json'))
                (Get-Item -LiteralPath (Join-Path $moduleRoot 'Public\Identity\Get-KNATIdentityContext.ps1'))
                (Get-Item -LiteralPath (Join-Path $moduleRoot 'Private\Inventory\Initialize-KNATWtsApi.ps1'))
                (Get-Item -LiteralPath (Join-Path $moduleRoot 'Private\Inventory\Get-KNATSessionInventoryTarget.ps1'))
            )
            foreach ($file in @($endpointFiles + $testFiles + $otherFiles)) {
                $bytes = [IO.File]::ReadAllBytes($file.FullName)
                ($bytes.Length -gt 3) | Should Be $true
                ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should Be $false
                $nonAscii = 0
                $bareLineFeeds = 0
                for ($index = 0; $index -lt $bytes.Length; $index++) {
                    if ($bytes[$index] -gt 0x7F) { $nonAscii++ }
                    if ($bytes[$index] -eq 0x0A -and ($index -eq 0 -or $bytes[$index - 1] -ne 0x0D)) { $bareLineFeeds++ }
                }
                ('{0}: {1}' -f $file.Name, $nonAscii) | Should Be ('{0}: 0' -f $file.Name)
                ('{0}: {1}' -f $file.Name, $bareLineFeeds) | Should Be ('{0}: 0' -f $file.Name)
            }
            foreach ($file in @($endpointFiles | Where-Object { $_.Name -ne 'Get-KNATInteractiveIdentity.ps1' })) {
                $tokens = $null
                $parseErrors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
                $functions = @($ast.FindAll({ param ($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
                $functions.Count | Should Be 1
                $functions[0].Name | Should Be ([IO.Path]::GetFileNameWithoutExtension($file.Name))
                $help = $functions[0].GetHelpContent()
                ('{0}: {1}' -f $file.Name, [string]::IsNullOrWhiteSpace([string]$help.Synopsis)) | Should Be ('{0}: False' -f $file.Name)
                ('{0}: {1}' -f $file.Name, [string]::IsNullOrWhiteSpace([string]$help.Description)) | Should Be ('{0}: False' -f $file.Name)
            }
        }
    }
}

Describe 'KNAT endpoint actions (mocked endpoint)' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:Configuration = New-KNATEndpointActionTestConfiguration
        $script:Catalog = @(& (Get-Module KNAT) { Get-KNATEndpointActionDefinition })
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # Tripwires. Reaching any of these fails the test: nothing here may touch a real computer,
    # open a window, or use the operator's Documents\KNAT folder.
    Mock -ModuleName KNAT Invoke-CimMethod { throw 'Invoke-CimMethod tripwire: a real CIM method call was attempted.' }
    Mock -ModuleName KNAT Get-CimInstance { throw 'Get-CimInstance tripwire: a real CIM query was attempted.' }
    Mock -ModuleName KNAT New-CimSession { throw 'New-CimSession tripwire: a remote CIM session was attempted.' }
    Mock -ModuleName KNAT Start-Process { throw 'Start-Process tripwire: a process start was attempted.' }
    Mock -ModuleName KNAT Invoke-Command { throw 'Invoke-Command tripwire: PowerShell remoting was attempted.' }
    Mock -ModuleName KNAT Get-KNATDataRoot { throw 'The endpoint action tests must not use the operator data root.' }
    Mock -ModuleName KNAT Start-Sleep { }

    # The identity gate is passed by replacing the identity context, never by weakening the gate.
    Mock -ModuleName KNAT Get-KNATIdentityContext { $script:KNATEndpointActionTest.Identity }

    Mock -ModuleName KNAT New-KNATCimQueryContext {
        $state = $script:KNATEndpointActionTest
        $state.ContextCount = [int]$state.ContextCount + 1
        if ($null -ne $state.ContextError) { throw [string]$state.ContextError }
        $context = [pscustomobject]@{
            ComputerName = [string]$Target.ComputerName; Target = $Target; Transport = if ($Target.IsLocal) { 'LocalCim' } else { 'CimWSMan' }
            CimSession = $(if ($state.WithCimSession -and -not $Target.IsLocal) { [pscustomobject]@{ StandInCimSession = $true } } else { $null }); IsDisposed = $false
        }
        $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
        $context
    }
    Mock -ModuleName KNAT Remove-KNATCimQueryContext { }

    # The remoting seam: records the call, never contacts a computer.
    Mock -ModuleName KNAT Invoke-KNATEndpointRemoteCommand {
        $state = $script:KNATEndpointActionTest
        $null = $state.RemoteCalls.Add([pscustomobject]@{ ComputerName = [string]$Context.ComputerName; Operation = [string]$Operation; ScheduleId = [string]$ScheduleId })
        if ($state.SeamErrors.ContainsKey('Remote' + [string]$Operation)) { throw [string]$state.SeamErrors['Remote' + [string]$Operation] }
        [pscustomobject]@{ ReturnValue = $null }
    }

    # Read-only queries of the pretend endpoint.
    Mock -ModuleName KNAT Invoke-KNATCimQuery {
        $state = $script:KNATEndpointActionTest
        $null = $state.Queries.Add([pscustomobject]@{ ClassName = [string]$ClassName; Filter = [string]$Filter })
        switch ([string]$ClassName) {
            'Win32_OperatingSystem' { [pscustomobject]@{ CSName = [string]$state.OsName; Caption = 'Test OS' } }
            'Win32_Service' {
                if ($Filter -match "^Name LIKE '%(.*)%' OR DisplayName LIKE '%(.*)%'$") {
                    $null = $state.Queries.Add([pscustomobject]@{ ClassName = 'LikePattern'; Filter = [string]$Matches[1] })
                    $needle = ($Matches[1] -replace '\[(.)\]', '$1')
                    foreach ($service in $state.Services) {
                        if ($service.Name.IndexOf($needle, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                            $service.DisplayName.IndexOf($needle, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                            [pscustomobject]@{ Name = $service.Name; DisplayName = $service.DisplayName }
                        }
                    }
                    return
                }
                foreach ($service in $state.Services) {
                    $nameLiteral = "'" + $service.Name.Replace('\', '\\').Replace("'", "\'") + "'"
                    $displayLiteral = "'" + $service.DisplayName.Replace('\', '\\').Replace("'", "\'") + "'"
                    if ($Filter -eq "Name = $nameLiteral" -or $Filter -eq "Name = $nameLiteral OR DisplayName = $nameLiteral" -or
                        $Filter -eq "Name = $displayLiteral OR DisplayName = $displayLiteral") {
                        [pscustomobject]@{ Name = $service.Name; DisplayName = $service.DisplayName; State = $service.State; StartMode = 'Auto' }
                    }
                }
            }
            'Win32_Process' {
                foreach ($process in $state.Processes) {
                    $matched = if ($Filter -match '^ProcessId = (\d+)$') { [long]$Matches[1] -eq [long]$process.ProcessId }
                    else { $Filter -match [regex]::Escape("Name = '" + $process.Name + "'") }
                    if ($matched) { [pscustomobject]@{ Name = $process.Name; ProcessId = [uint32]$process.ProcessId; SessionId = [uint32]$process.SessionId } }
                }
            }
            'Win32_Printer' {
                foreach ($printer in $state.Printers) {
                    if ($Filter -eq "Name = '$printer'") { [pscustomobject]@{ Name = $printer } }
                }
            }
            default { throw "Unexpected CIM query for $ClassName." }
        }
    }

    # THE SEAM. Every state change of every test below ends here and nowhere else.
    Mock -ModuleName KNAT Invoke-KNATEndpointCimMethod {
        $state = $script:KNATEndpointActionTest
        $null = $state.Calls.Add([pscustomobject]@{
                ComputerName = [string]$Context.ComputerName; Namespace = $Namespace; ClassName = [string]$ClassName
                Filter = $Filter; MethodName = [string]$MethodName; Arguments = $Arguments; HasInputObject = ($null -ne $InputObject)
            })
        if ($state.SeamErrors.ContainsKey([string]$MethodName)) { throw [string]$state.SeamErrors[[string]$MethodName] }
        $code = 0
        if ($state.ReturnCodes.ContainsKey([string]$MethodName)) { $code = [int]$state.ReturnCodes[[string]$MethodName] }
        if ($ClassName -eq 'Win32_Service' -and $code -eq 0) {
            foreach ($service in $state.Services) {
                if ($Filter -eq ("Name = '" + $service.Name.Replace('\', '\\').Replace("'", "\'") + "'")) {
                    if ($MethodName -eq 'StopService') { $service.State = if ($state.StopHangs) { 'Stop Pending' } else { 'Stopped' } }
                    if ($MethodName -eq 'StartService') { $service.State = 'Running' }
                }
            }
        }
        if ($MethodName -eq 'TriggerSchedule') { return [pscustomobject]@{ PSComputerName = [string]$Context.ComputerName } }
        if ($MethodName -eq 'Create') { return [pscustomobject]@{ ReturnValue = [uint32]$code; ProcessId = [uint32]4242 } }
        [pscustomobject]@{ ReturnValue = [uint32]$code }
    }

    Mock -ModuleName KNAT Get-KNATSignedInUser {
        $state = $script:KNATEndpointActionTest
        $null = $state.SignedInCalls.Add([string]$ComputerName)
        if ($null -ne $state.SignedInError) { throw [string]$state.SignedInError }
        $state.SignedInReport
    }
    Mock -ModuleName KNAT Request-KNATEndpointActionConfirmation {
        $state = $script:KNATEndpointActionTest
        $null = $state.Prompts.Add([pscustomobject]@{ Message = [string]$Message; Caption = [string]$Caption })
        [bool]$state.ConfirmAnswer
    }

    Context 'Administrative gate' {
        It 'refuses an account that is not administrative before anything else happens' {
            $state = New-KNATEndpointActionTestState
            $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890'; IsElevated = $true; IsAdministrativeAccount = $false }
            $root = Join-Path $TestDrive 'gate-account'
            foreach ($action in @('RestartComputer', 'ClearDnsCache')) {
                $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $action -Configuration $script:Configuration -OperationRoot $root }
                ($null -ne $failure) | Should Be $true
                $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
                $failure.Exception.Message | Should Match '\.adw or \.adf'
            }
            $state.Calls.Count | Should Be 0
            $state.Queries.Count | Should Be 0
            $state.ContextCount | Should Be 0
            $state.SignedInCalls.Count | Should Be 0
            $state.Prompts.Count | Should Be 0
            (Get-KNATEndpointActionTestRecordCount -Root $root) | Should Be 0
        }

        It 'refuses an administrative account that is not elevated' {
            $state = New-KNATEndpointActionTestState
            $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890.adf'; IsElevated = $false; IsAdministrativeAccount = $true }
            $root = Join-Path $TestDrive 'gate-elevation'
            $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopService -Name Spooler -Configuration $script:Configuration -OperationRoot $root }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ELEVATION_REQUIRED'
            $failure.Exception.Message | Should Match 'not elevated'
            $state.Calls.Count | Should Be 0
            $state.ContextCount | Should Be 0
            (Get-KNATEndpointActionTestRecordCount -Root $root) | Should Be 0
        }

        It 'applies the gate to -WhatIf and to -Force as well' {
            $state = New-KNATEndpointActionTestState
            $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890'; IsElevated = $true; IsAdministrativeAccount = $false }
            $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartComputer -WhatIf -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'gate-whatif') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
            $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartComputer -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'gate-force') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
            $state.Calls.Count | Should Be 0
        }
    }

    Context 'Parameter checks' {
        It 'refuses a missing, unused, or invalid parameter without contacting the endpoint' {
            $state = New-KNATEndpointActionTestState
            $root = Join-Path $TestDrive 'parameters'
            $cases = @(
                @(@{ Action = 'StartService' }, 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED', 'service name'),
                @(@{ Action = 'StopService'; Name = '   ' }, 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED', 'needs -Name'),
                @(@{ Action = 'RestartService' }, 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED', 'needs -Name'),
                @(@{ Action = 'LogOffSession' }, 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED', 'needs -SessionId'),
                @(@{ Action = 'StopProcess' }, 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED', 'either -ProcessId or -Name'),
                @(@{ Action = 'StopProcess'; ProcessId = 1234; Name = 'notepad.exe' }, 'KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED', 'not both'),
                @(@{ Action = 'RestartComputer'; Name = 'Spooler' }, 'KNAT_ENDPOINT_ACTION_PARAMETER_NOT_USED', 'does not use -Name'),
                @(@{ Action = 'StartService'; Name = 'Spooler'; ProcessId = 12 }, 'KNAT_ENDPOINT_ACTION_PARAMETER_NOT_USED', 'does not use -ProcessId'),
                @(@{ Action = 'ClearDnsCache'; SessionId = 2 }, 'KNAT_ENDPOINT_ACTION_PARAMETER_NOT_USED', 'does not use -SessionId'),
                @(@{ Action = 'StopService'; Name = ('x' * 257) }, 'KNAT_ENDPOINT_ACTION_PARAMETER_INVALID', '256 characters')
            )
            foreach ($case in $cases) {
                $parameters = $case[0]
                $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Force -Configuration $script:Configuration -OperationRoot $root @parameters }
                ($null -ne $failure) | Should Be $true
                $failure.FullyQualifiedErrorId | Should Be $case[1]
                $failure.Exception.Message | Should Match $case[2]
            }
            foreach ($name in @('bad;name', "pc'; calc", 'a b', '10.1.2.3', 'pc$(calc)')) {
                $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName $name -Action ClearDnsCache -Configuration $script:Configuration -OperationRoot $root }
                $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_INVALID_TARGET'
            }
            $state.Calls.Count | Should Be 0
            $state.Queries.Count | Should Be 0
            $state.ContextCount | Should Be 0
            (Get-KNATEndpointActionTestRecordCount -Root $root) | Should Be 0
        }

        It 'rejects an action that is not in the catalog and a session or process number out of range' {
            $state = New-KNATEndpointActionTestState
            # A bare 'Should Throw' is not used: Pester 3.4 under PowerShell 7 reports it as not thrown.
            $failures = @(
                (Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action 'FormatDisk' -Configuration $script:Configuration })
                (Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action LogOffSession -SessionId 0 -Configuration $script:Configuration })
                (Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action LogOffSession -SessionId 65536 -Configuration $script:Configuration })
                (Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -ProcessId -1 -Configuration $script:Configuration })
            )
            $failures.Count | Should Be 4
            foreach ($failure in $failures) {
                ($null -ne $failure) | Should Be $true
                $failure.FullyQualifiedErrorId | Should Match '^ParameterArgumentValidationError'
            }
            $state.Calls.Count | Should Be 0
            $state.ContextCount | Should Be 0
        }
    }

    Context 'Local computer refusals' {
        It 'never restarts or shuts down the computer that KNAT runs on' {
            $state = New-KNATEndpointActionTestState
            $root = Join-Path $TestDrive 'local-power'
            foreach ($name in @('.', 'localhost', $env:COMPUTERNAME, $env:COMPUTERNAME.ToLowerInvariant(), '127.0.0.1')) {
                foreach ($action in @('RestartComputer', 'ShutDownComputer')) {
                    foreach ($force in @($true, $false)) {
                        $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName $name -Action $action -Force:$force -Configuration $script:Configuration -OperationRoot $root }
                        ($null -ne $failure) | Should Be $true
                        $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED'
                        $failure.Exception.Message | Should Match 'does not restart or shut down its own computer'
                    }
                }
            }
            $state.Calls.Count | Should Be 0
            $state.ContextCount | Should Be 0
            $state.SignedInCalls.Count | Should Be 0
            (Get-KNATEndpointActionTestRecordCount -Root $root) | Should Be 0
        }

        It 'never signs out the session that KNAT runs in and never ends its own process' {
            $state = New-KNATEndpointActionTestState
            $ownSession = [Diagnostics.Process]::GetCurrentProcess().SessionId
            if ($ownSession -ge 1) {
                $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName '.' -Action LogOffSession -SessionId $ownSession -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'local-session') }
                $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED'
                $failure.Exception.Message | Should Match 'does not sign out its own session'
            }
            $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName '.' -Action StopProcess -ProcessId $PID -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'local-process') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED'
            $failure.Exception.Message | Should Match 'does not end its own process'
            $state.Calls.Count | Should Be 0
            $state.ContextCount | Should Be 0
        }

        It 'refuses a restart when another name turns out to be the local computer' {
            $state = New-KNATEndpointActionTestState
            $state.OsName = $env:COMPUTERNAME
            foreach ($action in @('RestartComputer', 'ShutDownComputer')) {
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-ALIAS-01' -Action $action -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'local-alias')
                $result.Succeeded | Should Be $false
                $result.Status | Should Be 'Failed'
                $result.Changed | Should Be $false
                $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED'
                $result.Data.Message | Should Match 'does not restart or shut down its own computer'
            }
            $state.Calls.Count | Should Be 0
        }

        It 'skips its own process when ending processes by name on the local computer' {
            $state = New-KNATEndpointActionTestState
            $state.Processes = @(
                @{ Name = 'knathost.exe'; ProcessId = $PID; SessionId = 1 }
                @{ Name = 'knathost.exe'; ProcessId = 999991; SessionId = 1 }
            )
            $result = Invoke-KNATEndpointAction -ComputerName '.' -Action StopProcess -Name 'knathost.exe' -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'local-name')
            $result.Succeeded | Should Be $true
            $state.Calls.Count | Should Be 1
            $state.Calls[0].Filter | Should Be 'ProcessId = 999991'
            $result.Data.Message | Should Match 'KNAT itself'

            $state = New-KNATEndpointActionTestState
            $state.Processes = @(@{ Name = 'knathost.exe'; ProcessId = $PID; SessionId = 1 })
            $result = Invoke-KNATEndpointAction -ComputerName '.' -Action StopProcess -Name 'knathost.exe' -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'local-name')
            $result.Succeeded | Should Be $false
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_LOCAL_REFUSED'
            $state.Calls.Count | Should Be 0
        }
    }

    Context 'Protected processes' {
        It 'refuses process IDs 0 and 4 and the Windows system process names' {
            $state = New-KNATEndpointActionTestState
            $root = Join-Path $TestDrive 'protected'
            foreach ($processId in @(0, 4)) {
                $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -ProcessId $processId -Force -Configuration $script:Configuration -OperationRoot $root }
                ($null -ne $failure) | Should Be $true
                $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS'
            }
            foreach ($name in @('System', 'system', 'csrss.exe', 'wininit.exe', 'winlogon.exe', 'lsass.exe', 'services.exe', 'smss.exe', 'CSRSS.EXE', 'lsass', 'Winlogon', ' services.exe ')) {
                $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -Name $name -Force -Configuration $script:Configuration -OperationRoot $root }
                ($null -ne $failure) | Should Be $true
                $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS'
                $failure.Exception.Message | Should Match 'Windows system process'
            }
            $state.Calls.Count | Should Be 0
            $state.ContextCount | Should Be 0
            (Get-KNATEndpointActionTestRecordCount -Root $root) | Should Be 0
        }

        It 'refuses a process ID whose image name is a Windows system process' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -ProcessId 700 -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'protected-lookup')
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $false
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS'
            $result.Error.Category | Should Be 'PreconditionFailed'
            $result.Data.Message | Should Match 'lsass\.exe \(process ID 700\)'
            $state.Calls.Count | Should Be 0
        }

        It 'knows the protected list' {
            foreach ($name in @('System', 'csrss.exe', 'wininit.exe', 'winlogon.exe', 'lsass.exe', 'services.exe', 'smss.exe')) {
                (& (Get-Module KNAT) { param ($n) Test-KNATEndpointProtectedProcess -Name $n } $name) | Should Be $true
            }
            foreach ($name in @('notepad.exe', 'svchost.exe', 'systemsettings.exe', 'lsass2.exe')) {
                (& (Get-Module KNAT) { param ($n) Test-KNATEndpointProtectedProcess -Name $n } $name) | Should Be $false
            }
            (& (Get-Module KNAT) { Test-KNATEndpointProtectedProcess -ProcessId 0 }) | Should Be $true
            (& (Get-Module KNAT) { Test-KNATEndpointProtectedProcess -ProcessId 4 }) | Should Be $true
            (& (Get-Module KNAT) { Test-KNATEndpointProtectedProcess -ProcessId 40 }) | Should Be $false
        }
    }

    Context 'Power and session actions through the seam' {
        It 'restarts a remote computer with Win32Shutdown flag 6' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'knat-test-01' -Action RestartComputer -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'power')
            $state.Calls.Count | Should Be 1
            $call = $state.Calls[0]
            $call.ComputerName | Should Be 'KNAT-TEST-01'
            $call.ClassName | Should Be 'Win32_OperatingSystem'
            $call.MethodName | Should Be 'Win32Shutdown'
            $call.Filter | Should Be 'Primary = TRUE'
            $call.Arguments.Count | Should Be 1
            $call.Arguments['Flags'] | Should Be 6
            ($call.Arguments['Flags'] -is [int]) | Should Be $true

            $result.PSObject.TypeNames[0] | Should Be 'KNAT.TargetResult'
            $result.Function | Should Be 'Invoke-KNATEndpointAction'
            $result.Target | Should Be 'KNAT-TEST-01'
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Status | Should Be 'Succeeded'
            $result.StateChanging | Should Be $true
            $result.ReadOnly | Should Be $false
            $result.Transport | Should Be 'CimWSMan'
            ($null -eq $result.Error) | Should Be $true
            $data = $result.Data
            $data.PSObject.TypeNames[0] | Should Be 'KNAT.EndpointActionResult'
            foreach ($name in @('Action', 'ComputerName', 'Target', 'Succeeded', 'Changed', 'ReturnCode', 'Message', 'SignedInUsers', 'Disruptive', 'CompletedAt')) {
                ($null -ne $data.PSObject.Properties[$name]) | Should Be $true
            }
            $data.SchemaVersion | Should Be '1.0'
            $data.Action | Should Be 'RestartComputer'
            $data.ComputerName | Should Be 'KNAT-TEST-01'
            $data.Target | Should Be 'KNAT-TEST-01'
            $data.Succeeded | Should Be $true
            $data.Changed | Should Be $true
            $data.ReturnCode | Should Be 0
            $data.Message | Should Match 'KNAT-TEST-01 accepted the forced restart'
            $data.Disruptive | Should Be $true
            $data.Forced | Should Be $true
            ($data.CompletedAt -is [datetimeoffset]) | Should Be $true
        }

        It 'shuts down a remote computer with Win32Shutdown flag 12' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ShutDownComputer -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'power')
            $state.Calls.Count | Should Be 1
            $state.Calls[0].MethodName | Should Be 'Win32Shutdown'
            $state.Calls[0].Arguments['Flags'] | Should Be 12
            $result.Succeeded | Should Be $true
            $result.Data.Message | Should Match 'accepted the forced shutdown'
        }

        It 'reports a refused restart with its return code and no change' {
            foreach ($case in @(@(5, 'Access was denied', 'Authorization'), @(1314, 'required privilege', 'Authorization'), @(1115, 'already in progress', 'OperationFailed'))) {
                $state = New-KNATEndpointActionTestState
                $state.ReturnCodes['Win32Shutdown'] = $case[0]
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartComputer -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'power')
                $result.Succeeded | Should Be $false
                $result.Status | Should Be 'Failed'
                $result.Changed | Should Be $false
                $result.Data.Changed | Should Be $false
                $result.Data.ReturnCode | Should Be $case[0]
                $result.Data.Message | Should Match $case[1]
                $result.Data.Message | Should Match ('code {0}' -f $case[0])
                $result.Error.PSObject.TypeNames[0] | Should Be 'KNAT.ErrorRecord'
                $result.Error.Category | Should Be $case[2]
                $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_POWER_FAILED'
            }
        }

        It 'signs out a session by running logoff.exe with the session number' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action LogOffSession -SessionId 3 -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'session')
            $state.Calls.Count | Should Be 1
            $state.Calls[0].ClassName | Should Be 'Win32_Process'
            $state.Calls[0].MethodName | Should Be 'Create'
            [string]::IsNullOrEmpty([string]$state.Calls[0].Filter) | Should Be $true
            $state.Calls[0].Arguments.Count | Should Be 1
            $state.Calls[0].Arguments['CommandLine'] | Should BeExactly 'logoff.exe 3'
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Target | Should Be 'Session 3'
            $result.Data.Disruptive | Should Be $true

            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['Create'] = 2
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action LogOffSession -SessionId 3 -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'session')
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $false
            $result.Data.ReturnCode | Should Be 2
            $result.Data.Message | Should Match 'was not started\. Access was denied'
            $result.Error.Category | Should Be 'Authorization'
        }
    }

    Context 'Service actions through the seam' {
        It 'starts a stopped service and leaves a running service alone' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StartService -Name 'wuauserv' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $state.Calls.Count | Should Be 1
            $state.Calls[0].ClassName | Should Be 'Win32_Service'
            $state.Calls[0].MethodName | Should Be 'StartService'
            $state.Calls[0].Filter | Should Be "Name = 'wuauserv'"
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Target | Should Be 'wuauserv'
            $result.Data.ReturnCode | Should Be 0
            $result.Data.Disruptive | Should Be $false
            $result.Data.Message | Should Match "Service 'wuauserv' on KNAT-TEST-01 was started and is running"

            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StartService -Name 'Spooler' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $state.Calls.Count | Should Be 0
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $false
            $result.Data.Message | Should Match 'already running\. Nothing was changed'
        }

        It 'stops a running service and leaves a stopped service alone' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopService -Name 'Spooler' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $state.Calls.Count | Should Be 1
            $state.Calls[0].MethodName | Should Be 'StopService'
            $state.Calls[0].Filter | Should Be "Name = 'Spooler'"
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Message | Should Match "Service 'Spooler' on KNAT-TEST-01 was stopped"

            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopService -Name 'wuauserv' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $state.Calls.Count | Should Be 0
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $false
            $result.Data.Message | Should Match 'already stopped\. Nothing was changed'
        }

        It 'maps the documented service return codes to plain text' {
            $cases = @(
                @('StopService', 'Spooler', 2, 'Access was denied', 'Authorization'),
                @('StopService', 'Spooler', 3, 'other running services depend on it', 'OperationFailed'),
                @('StopService', 'Spooler', 5, 'cannot accept the request in its current state', 'OperationFailed'),
                @('StartService', 'wuauserv', 2, 'Access was denied', 'Authorization'),
                @('StartService', 'wuauserv', 14, 'The service is disabled', 'OperationFailed'),
                @('StartService', 'wuauserv', 15, 'could not sign in', 'OperationFailed'),
                @('StartService', 'wuauserv', 7, 'did not respond to the request in time', 'OperationFailed')
            )
            foreach ($case in $cases) {
                $state = New-KNATEndpointActionTestState
                $state.ReturnCodes[$case[0]] = $case[2]
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $case[0] -Name $case[1] -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service-codes')
                $state.Calls.Count | Should Be 1
                $result.Succeeded | Should Be $false
                $result.Changed | Should Be $false
                $result.Data.ReturnCode | Should Be $case[2]
                $result.Data.Message | Should Match $case[3]
                $result.Data.Message | Should Match ('\(code {0}\)' -f $case[2])
                $result.Error.Category | Should Be $case[4]
            }
            (& (Get-Module KNAT) { ConvertTo-KNATEndpointReturnCodeText -Kind Service -ReturnCode 10 }) | Should Be 'The service is already running. (code 10)'
            (& (Get-Module KNAT) { ConvertTo-KNATEndpointReturnCodeText -Kind Service -ReturnCode 0 }) | Should Be 'The request was accepted.'
            (& (Get-Module KNAT) { ConvertTo-KNATEndpointReturnCodeText -Kind Service -ReturnCode 999 }) | Should Be 'The request failed. (code 999)'
            (& (Get-Module KNAT) { ConvertTo-KNATEndpointReturnCodeText -Kind Process -ReturnCode 3 }) | Should Match 'required privilege'
            (& (Get-Module KNAT) { ConvertTo-KNATEndpointReturnCodeText -Kind Windows -ReturnCode $null }) | Should Match 'no result code'
        }

        It 'treats return code 10 from a start request as already running' {
            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['StartService'] = 10
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StartService -Name 'wuauserv' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $state.Calls.Count | Should Be 1
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $false
            $result.Data.ReturnCode | Should Be 10
            $result.Data.Message | Should Match 'already running'
        }

        It 'restarts a service: stop, wait until stopped, start' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartService -Name 'Spooler' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            (@($state.Calls | ForEach-Object MethodName) -join ',') | Should Be 'StopService,StartService'
            foreach ($call in $state.Calls) {
                $call.ClassName | Should Be 'Win32_Service'
                $call.Filter | Should Be "Name = 'Spooler'"
            }
            (@($state.Queries | Where-Object { $_.ClassName -eq 'Win32_Service' -and $_.Filter -eq "Name = 'Spooler'" }).Count -ge 2) | Should Be $true
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Message | Should Match 'was restarted and is running'
            @($result.Data.Steps).Count | Should Be 2
        }

        It 'does not start a service that never reports Stopped, and says so' {
            $state = New-KNATEndpointActionTestState
            $state.StopHangs = $true
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartService -Name 'Spooler' -TimeoutSeconds 1 -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            (@($state.Calls | ForEach-Object MethodName) -join ',') | Should Be 'StopService'
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $true
            $result.Error.Category | Should Be 'Timeout'
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_SERVICE_STOP_TIMEOUT'
            $result.Data.Message | Should Match 'did not report Stopped within 1 seconds \(last state: Stop Pending\)\. It was not started again'
        }

        It 'reports a restart whose start fails as failed but changed' {
            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['StartService'] = 14
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartService -Name 'Spooler' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            (@($state.Calls | ForEach-Object MethodName) -join ',') | Should Be 'StopService,StartService'
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $true
            $result.Data.ReturnCode | Should Be 14
            $result.Data.Message | Should Match 'The service is disabled'
            $result.Data.Message | Should Match 'was stopped and is not running'
        }

        It 'finds a service by display name, escapes quotes, and fails for an unknown service' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopService -Name 'Print Spooler' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $result.Succeeded | Should Be $true
            $state.Calls[0].Filter | Should Be "Name = 'Spooler'"
            $result.Data.Target | Should Be 'Spooler'

            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopService -Name "O'Brien Agent" -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $result.Succeeded | Should Be $true
            $state.Queries[0].Filter | Should Be "Name = 'O\'Brien Agent' OR DisplayName = 'O\'Brien Agent'"
            $state.Calls[0].Filter | Should Be "Name = 'O\'Brien Agent'"
            (& (Get-Module KNAT) { ConvertTo-KNATWqlStringLiteral -Value 'a\b''c' }) | Should Be "'a\\b\'c'"

            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartService -Name "x' OR Name LIKE '%" -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $false
            $result.Error.Category | Should Be 'NotFound'
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_SERVICE_NOT_FOUND'
            $state.Queries[0].Filter | Should Be "Name = 'x\' OR Name LIKE \'%' OR DisplayName = 'x\' OR Name LIKE \'%'"
            $state.Calls.Count | Should Be 0
        }

        It 'names services with a similar name when the service is not found' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartService -Name 'Tanium' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_SERVICE_NOT_FOUND'
            $result.Data.Message | Should Match ([regex]::Escape('Services with a similar name: Tanium Client (Tanium Client).'))
            $state.Calls.Count | Should Be 0

            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartService -Name '50%_off[x]' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'service')
            @($state.Queries | Where-Object ClassName -eq 'LikePattern')[0].Filter | Should BeExactly '50[%][_]off[[]x]'
            $result.Data.Message | Should Match 'No service has a similar name either'
        }

        It 'restarts the Tanium client as the service named Tanium Client' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartTaniumClient -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'tanium')
            (@($state.Calls | ForEach-Object MethodName) -join ',') | Should Be 'StopService,StartService'
            foreach ($call in $state.Calls) { $call.Filter | Should Be "Name = 'Tanium Client'" }
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Target | Should Be 'Tanium Client'
            $result.Data.Disruptive | Should Be $false

            $state = New-KNATEndpointActionTestState
            $state.Services = @($state.Services | Where-Object { $_.Name -ne 'Tanium Client' })
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartTaniumClient -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'tanium')
            $result.Succeeded | Should Be $false
            $result.Data.Message | Should Match "No service named 'Tanium Client' was found"
            $state.Calls.Count | Should Be 0
        }
    }

    Context 'Process actions through the seam' {
        It 'ends one process by its process ID' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -ProcessId 1234 -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'process')
            $state.Calls.Count | Should Be 1
            $state.Calls[0].ClassName | Should Be 'Win32_Process'
            $state.Calls[0].MethodName | Should Be 'Terminate'
            $state.Calls[0].Filter | Should Be 'ProcessId = 1234'
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Target | Should Be 'notepad.exe (PID 1234)'
            $result.Data.Message | Should Match 'notepad\.exe \(process ID 1234\) on KNAT-TEST-01 was ended'
            $result.Data.Disruptive | Should Be $true
        }

        It 'ends every process with an image name, with or without the .exe ending' {
            foreach ($name in @('notepad.exe', 'notepad', 'NOTEPAD.EXE')) {
                $state = New-KNATEndpointActionTestState
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -Name $name -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'process')
                (@($state.Calls | ForEach-Object MethodName) -join ',') | Should Be 'Terminate,Terminate'
                (@($state.Calls | ForEach-Object Filter) -join ',') | Should Be 'ProcessId = 1234,ProcessId = 1300'
                $result.Succeeded | Should Be $true
                $result.Changed | Should Be $true
                $result.Data.Message | Should Match '2 processes named notepad\.exe on KNAT-TEST-01 were ended'
                @($result.Data.Steps).Count | Should Be 2
            }
        }

        It 'reports a process that could not be ended and a process that is not running' {
            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['Terminate'] = 2
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -ProcessId 2200 -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'process')
            $state.Calls.Count | Should Be 1
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $false
            $result.Data.ReturnCode | Should Be 2
            $result.Data.Message | Should Match 'Access was denied'
            $result.Error.Category | Should Be 'Authorization'

            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -ProcessId 55555 -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'process')
            $result.Succeeded | Should Be $false
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_PROCESS_NOT_FOUND'
            $result.Data.Message | Should Match 'No process with process ID 55555 is running on KNAT-TEST-01'
            $state.Calls.Count | Should Be 0

            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -Name 'winword.exe' -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'process')
            $result.Succeeded | Should Be $false
            $result.Error.Category | Should Be 'NotFound'
            $state.Calls.Count | Should Be 0
        }
    }

    Context 'Print, network, and policy actions through the seam' {
        It 'clears the print queue: stop the spooler, delete the spool files, start the spooler' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearPrintQueue -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'print')
            (@($state.Calls | ForEach-Object { '{0}.{1}' -f $_.ClassName, $_.MethodName }) -join ',') | Should Be 'Win32_Service.StopService,Win32_Process.Create,Win32_Service.StartService'
            $state.Calls[0].Filter | Should Be "Name = 'Spooler'"
            $state.Calls[1].Arguments['CommandLine'] | Should BeExactly 'cmd.exe /c del /q /f "%SystemRoot%\System32\spool\PRINTERS\*.*"'
            $state.Calls[2].Filter | Should Be "Name = 'Spooler'"
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Target | Should Be 'Print spooler'
            $result.Data.Disruptive | Should Be $false
            $result.Data.Message | Should Match 'The print queue on KNAT-TEST-01 was cleared'
            @($result.Data.Steps).Count | Should Be 3
            # The delete command is awaited with a read-only query before the spooler starts.
            (@($state.Queries | Where-Object { $_.ClassName -eq 'Win32_Process' -and $_.Filter -eq 'ProcessId = 4242' }).Count -ge 1) | Should Be $true
        }

        It 'starts the spooler again when the delete command is refused, and reports the failure' {
            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['Create'] = 2
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearPrintQueue -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'print')
            (@($state.Calls | ForEach-Object MethodName) -join ',') | Should Be 'StopService,Create,StartService'
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $true
            $result.Data.ReturnCode | Should Be 2
            $result.Data.Message | Should Match 'were not deleted\. Access was denied'
            $result.Data.Message | Should Match 'spooler is running again'
        }

        It 'does not delete spool files when the spooler cannot be stopped' {
            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['StopService'] = 3
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearPrintQueue -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'print')
            (@($state.Calls | ForEach-Object MethodName) -join ',') | Should Be 'StopService'
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $false
            $result.Data.Message | Should Match 'the queue was not cleared'
        }

        It 'cancels the jobs of one named printer with CancelAllJobs' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearPrintQueue -Name 'HP LaserJet 4' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'print')
            $state.Calls.Count | Should Be 1
            $state.Calls[0].ClassName | Should Be 'Win32_Printer'
            $state.Calls[0].MethodName | Should Be 'CancelAllJobs'
            $state.Calls[0].Filter | Should Be "Name = 'HP LaserJet 4'"
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Target | Should Be 'HP LaserJet 4'

            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearPrintQueue -Name 'No Such Printer' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'print')
            $result.Succeeded | Should Be $false
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_PRINTER_NOT_FOUND'
            $state.Calls.Count | Should Be 0

            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['CancelAllJobs'] = 5
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearPrintQueue -Name 'HP LaserJet 4' -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'print')
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $false
            $result.Data.ReturnCode | Should Be 5
            $result.Error.Category | Should Be 'Authorization'
        }

        It 'flushes the DNS cache with ipconfig.exe /flushdns' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearDnsCache -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'network')
            $state.Calls.Count | Should Be 1
            $state.Calls[0].ClassName | Should Be 'Win32_Process'
            $state.Calls[0].MethodName | Should Be 'Create'
            $state.Calls[0].Arguments['CommandLine'] | Should BeExactly 'ipconfig.exe /flushdns'
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Disruptive | Should Be $false
        }

        It 'refreshes computer Group Policy with gpupdate.exe and explains user policy' {
            $state = New-KNATEndpointActionTestState
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action UpdateGroupPolicy -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'policy')
            $state.Calls.Count | Should Be 1
            $state.Calls[0].Arguments['CommandLine'] | Should BeExactly 'gpupdate.exe /target:computer /force'
            $result.Succeeded | Should Be $true
            $result.Changed | Should Be $true
            $result.Data.Message | Should Match "User policy refreshes at the user's next sign-in or background refresh"

            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['Create'] = 9
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action UpdateGroupPolicy -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'policy')
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $false
            $result.Data.ReturnCode | Should Be 9
            $result.Data.Message | Should Match 'path was not found'
        }
    }

    Context 'ConfigMgr actions through the seam' {
        It 'triggers each ConfigMgr schedule in root\ccm with its schedule ID' {
            $schedules = [ordered]@{
                ConfigMgrMachinePolicy            = '{00000000-0000-0000-0000-000000000021}'
                ConfigMgrHardwareInventory        = '{00000000-0000-0000-0000-000000000001}'
                ConfigMgrSoftwareInventory        = '{00000000-0000-0000-0000-000000000002}'
                ConfigMgrSoftwareUpdateScan       = '{00000000-0000-0000-0000-000000000113}'
                ConfigMgrSoftwareUpdateEvaluation = '{00000000-0000-0000-0000-000000000108}'
                ConfigMgrApplicationEvaluation    = '{00000000-0000-0000-0000-000000000121}'
            }
            (@($script:Catalog | Where-Object Group -eq 'ConfigMgr' | ForEach-Object Name) -join ',') | Should Be (@($schedules.Keys) -join ',')
            foreach ($action in $schedules.Keys) {
                $state = New-KNATEndpointActionTestState
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $action -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'configmgr')
                $state.Calls.Count | Should Be 1
                $state.Calls[0].Namespace | Should Be 'root\ccm'
                $state.Calls[0].ClassName | Should Be 'SMS_Client'
                $state.Calls[0].MethodName | Should Be 'TriggerSchedule'
                [string]::IsNullOrEmpty([string]$state.Calls[0].Filter) | Should Be $true
                $state.Calls[0].Arguments.Count | Should Be 1
                $state.Calls[0].Arguments['sScheduleID'] | Should BeExactly $schedules[$action]
                $result.Succeeded | Should Be $true
                $result.Changed | Should Be $true
                $result.Data.Disruptive | Should Be $false
                $result.Data.Message | Should Match ([regex]::Escape($schedules[$action]))
                $state.SignedInCalls.Count | Should Be 0
            }
        }

        It 'reports a missing root\ccm namespace as "ConfigMgr client is not installed"' {
            foreach ($message in @('Invalid namespace ', 'Invalid class ', 'The WS-Management service reported HRESULT 0x8004100e')) {
                $state = New-KNATEndpointActionTestState
                $state.SeamErrors['TriggerSchedule'] = $message
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ConfigMgrMachinePolicy -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'configmgr')
                $state.Calls.Count | Should Be 1
                $result.Succeeded | Should Be $false
                $result.Status | Should Be 'Failed'
                $result.Changed | Should Be $false
                $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_CONFIGMGR_NOT_INSTALLED'
                $result.Error.Category | Should Be 'ProviderUnavailable'
                $result.Data.Message | Should Match 'The ConfigMgr client is not installed on KNAT-TEST-01'
            }
        }

        It 'runs the ConfigMgr trigger on a remote computer itself, through PowerShell remoting' {
            foreach ($action in @('ConfigMgrMachinePolicy', 'ConfigMgrHardwareInventory', 'ConfigMgrApplicationEvaluation')) {
                $state = New-KNATEndpointActionTestState
                $state.WithCimSession = $true
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $action -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'configmgr-remote')
                $state.Calls.Count | Should Be 0
                $state.RemoteCalls.Count | Should Be 1
                $state.RemoteCalls[0].ComputerName | Should Be 'KNAT-TEST-01'
                $state.RemoteCalls[0].Operation | Should Be 'ConfigMgrTriggerSchedule'
                $state.RemoteCalls[0].ScheduleId | Should Match '^\{00000000-0000-0000-0000-000000000\d{3}\}$'
                $result.Succeeded | Should Be $true
                $result.Changed | Should Be $true
            }
        }

        It 'reports a missing ConfigMgr client found through remoting as "not installed"' {
            $state = New-KNATEndpointActionTestState
            $state.WithCimSession = $true
            $state.SeamErrors['RemoteConfigMgrTriggerSchedule'] = 'Invalid namespace "root\ccm"'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ConfigMgrSoftwareUpdateScan -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'configmgr-remote')
            $result.Succeeded | Should Be $false
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_CONFIGMGR_NOT_INSTALLED'
        }

        It 'reports any other ConfigMgr error as it is' {
            $state = New-KNATEndpointActionTestState
            $state.SeamErrors['TriggerSchedule'] = 'Access is denied.'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ConfigMgrHardwareInventory -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'configmgr')
            $result.Succeeded | Should Be $false
            $result.Changed | Should Be $false
            $result.Error.Category | Should Be 'Authorization'
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_ACCESS_DENIED'
            $result.Data.Message | Should Match 'Access is denied'
            $result.Data.Message | Should Not Match 'not installed'
        }
    }

    Context 'Endpoint errors' {
        It 'returns a failed result, not an exception, when the computer cannot be reached' {
            $state = New-KNATEndpointActionTestState
            $state.ContextError = 'WinRM cannot complete the operation. Verify that the specified computer name is valid.'
            $root = Join-Path $TestDrive 'unreachable'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearDnsCache -Configuration $script:Configuration -OperationRoot $root
            $result.Succeeded | Should Be $false
            $result.Status | Should Be 'Failed'
            $result.Changed | Should Be $false
            $result.Error.Category | Should Be 'TargetUnavailable'
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_UNREACHABLE'
            $result.Data.Message | Should Match 'KNAT-TEST-01 could not be reached'
            $state.Calls.Count | Should Be 0
            $operation = Get-KNATOperation -OperationId $result.OperationId -OperationRoot $root
            $operation.Status | Should Be 'CompletedWithErrors'
            $operation.FailedCount | Should Be 1
        }

        It 'classifies access-denied and timeout errors of the endpoint' {
            $state = New-KNATEndpointActionTestState
            $state.SeamErrors['Create'] = 'Access is denied.'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ClearDnsCache -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'errors')
            $result.Succeeded | Should Be $false
            $result.Error.Category | Should Be 'Authorization'
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_ACCESS_DENIED'
            $result.Error.TechnicalMessage | Should Match 'Access is denied'

            $state = New-KNATEndpointActionTestState
            $state.SeamErrors['StopService'] = 'The CIM operation on KNAT-TEST-01 timed out (WBEM_S_TIMEDOUT).'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopService -Name Spooler -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'errors')
            $result.Succeeded | Should Be $false
            $result.Error.Category | Should Be 'Timeout'
            $result.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_TIMEOUT'
            $result.Data.Message | Should Match 'stopped with an error\. Check the computer'
        }
    }

    Context 'Signed-in rule' {
        It 'runs a disruptive action without a question when nobody is signed in' {
            foreach ($case in @(@('RestartComputer', @{}), @('ShutDownComputer', @{}), @('StopProcess', @{ ProcessId = 1234 }))) {
                $state = New-KNATEndpointActionTestState
                $state.SignedInReport = New-KNATEndpointActionTestReport -Users @()
                $parameters = $case[1]
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $case[0] -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'rule-nobody') @parameters
                $state.SignedInCalls.Count | Should Be 1
                $state.SignedInCalls[0] | Should Be 'KNAT-TEST-01'
                $state.Prompts.Count | Should Be 0
                $state.Calls.Count | Should Be 1
                $result.Succeeded | Should Be $true
                $result.Changed | Should Be $true
                $result.Data.SignedInCheck | Should Be 'NobodySignedIn'
                @($result.Data.SignedInUsers).Count | Should Be 0
                $result.Data.Forced | Should Be $false
            }
        }

        It 'asks for confirmation and lists each user when somebody is signed in' {
            $state = New-KNATEndpointActionTestState
            $state.SignedInReport = New-KNATEndpointActionTestReport -Users @(
                (New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1 -State 'Active' -DisplayName 'Doe, Jane' -Title 'Systems Administrator')
                (New-KNATEndpointActionTestUser -UserName 'asmith' -SessionId 2 -State 'Disconnected')
                (New-KNATEndpointActionTestUser -UserName 'blee' -SessionId 4 -State 'Active' -DisplayName 'Lee, Bo')
            )
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartComputer -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'rule-users')
            $state.SignedInCalls.Count | Should Be 1
            $state.Prompts.Count | Should Be 1
            $message = $state.Prompts[0].Message
            $message | Should Match '3 users are signed in to KNAT-TEST-01'
            $message | Should Match ([regex]::Escape('jdoe (Doe, Jane, Systems Administrator) - Active'))
            $message | Should Match ([regex]::Escape('asmith - Disconnected'))
            $message | Should Match ([regex]::Escape('blee (Lee, Bo) - Active'))
            $message | Should Match 'Unsaved work is lost'
            $message | Should Match 'Restart computer on KNAT-TEST-01\?'
            $state.Prompts[0].Caption | Should Be 'KNAT - Restart computer'
            $state.Calls.Count | Should Be 1
            $state.Calls[0].MethodName | Should Be 'Win32Shutdown'
            $result.Succeeded | Should Be $true
            $result.Data.SignedInCheck | Should Be 'UsersSignedIn'
            @($result.Data.SignedInUsers).Count | Should Be 3
            $result.Data.SignedInUsers[0].UserName | Should Be 'jdoe'
        }

        It 'returns Cancelled and changes nothing when the question is declined' {
            $state = New-KNATEndpointActionTestState
            $state.ConfirmAnswer = $false
            $state.SignedInReport = New-KNATEndpointActionTestReport -Users @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1 -DisplayName 'Doe, Jane' -Title 'Analyst'))
            $root = Join-Path $TestDrive 'rule-declined'
            foreach ($case in @(@('RestartComputer', @{}), @('ShutDownComputer', @{}), @('StopProcess', @{ Name = 'notepad.exe' }), @('LogOffSession', @{ SessionId = 1 }))) {
                $parameters = $case[1]
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $case[0] -Configuration $script:Configuration -OperationRoot $root @parameters
                $result.PSObject.TypeNames[0] | Should Be 'KNAT.TargetResult'
                $result.Status | Should Be 'Cancelled'
                $result.Succeeded | Should Be $false
                $result.Changed | Should Be $false
                $result.StateChanging | Should Be $true
                ($null -eq $result.Error) | Should Be $true
                $result.Data.Action | Should Be $case[0]
                $result.Data.Changed | Should Be $false
                $result.Data.Message | Should Match 'was cancelled at the confirmation question\. Nothing was changed'
                @($result.Data.SignedInUsers).Count | Should Be 1
            }
            $state.Prompts.Count | Should Be 4
            $state.Prompts[0].Message | Should Match '1 user is signed in to KNAT-TEST-01'
            $state.Calls.Count | Should Be 0
            $state.ContextCount | Should Be 0
            (Get-KNATEndpointActionTestRecordCount -Root $root) | Should Be 0
        }

        It 'skips the signed-in check and the question with -Force' {
            $state = New-KNATEndpointActionTestState
            $state.ConfirmAnswer = $false
            $state.SignedInReport = New-KNATEndpointActionTestReport -Users @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1))
            foreach ($case in @(@('RestartComputer', @{}), @('ShutDownComputer', @{}), @('StopProcess', @{ ProcessId = 1234 }), @('LogOffSession', @{ SessionId = 1 }))) {
                $parameters = $case[1]
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $case[0] -Force -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'rule-force') @parameters
                $result.Succeeded | Should Be $true
                $result.Changed | Should Be $true
                $result.Data.Forced | Should Be $true
                $result.Data.SignedInCheck | Should Be 'SkippedByForce'
                @($result.Data.SignedInUsers).Count | Should Be 0
            }
            $state.SignedInCalls.Count | Should Be 0
            $state.Prompts.Count | Should Be 0
            $state.Calls.Count | Should Be 4
        }

        It 'asks, and says that it could not tell, when the signed-in check fails' {
            $state = New-KNATEndpointActionTestState
            $state.SignedInReport = New-KNATEndpointActionTestReport -Reachable $false -Warnings @('The signed-in users of KNAT-TEST-01 could not be read. The RPC server is unavailable.')
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartComputer -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'rule-unknown')
            $state.Prompts.Count | Should Be 1
            $state.Prompts[0].Message | Should Match 'KNAT could not find out who is signed in to KNAT-TEST-01'
            $state.Prompts[0].Message | Should Match 'The RPC server is unavailable'
            $state.Prompts[0].Message | Should Match 'Somebody may be signed in'
            $state.Prompts[0].Message | Should Match 'anyway\?'
            $state.Calls.Count | Should Be 1
            $result.Succeeded | Should Be $true
            $result.Data.SignedInCheck | Should Be 'Unknown'

            # The check throws.
            $state = New-KNATEndpointActionTestState
            $state.SignedInError = 'Session lookup crashed.'
            $state.ConfirmAnswer = $false
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopProcess -ProcessId 1234 -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'rule-unknown')
            $state.Prompts.Count | Should Be 1
            $state.Prompts[0].Message | Should Match 'could not find out who is signed in'
            $state.Prompts[0].Message | Should Match 'Session lookup crashed'
            $result.Status | Should Be 'Cancelled'
            $state.Calls.Count | Should Be 0

            # The check answers without a count (unknown).
            $state = New-KNATEndpointActionTestState
            $unknown = New-KNATEndpointActionTestReport -Users @()
            $unknown.SignedInCount = $null
            $state.SignedInReport = $unknown
            $null = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ShutDownComputer -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'rule-unknown')
            $state.Prompts.Count | Should Be 1
            $state.Prompts[0].Message | Should Match 'Somebody may be signed in'
        }

        It 'always asks before a sign-out and names the user of that session' {
            $state = New-KNATEndpointActionTestState
            $state.SignedInReport = New-KNATEndpointActionTestReport -Users @(
                (New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1 -State 'Active' -DisplayName 'Doe, Jane' -Title 'Analyst')
                (New-KNATEndpointActionTestUser -UserName 'asmith' -SessionId 3 -State 'Disconnected' -DisplayName 'Smith, Alex' -Title 'Engineer')
            )
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action LogOffSession -SessionId 3 -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'rule-logoff')
            $state.Prompts.Count | Should Be 1
            $state.Prompts[0].Message | Should Match 'This signs out session 3 on KNAT-TEST-01'
            $state.Prompts[0].Message | Should Match ([regex]::Escape('asmith (Smith, Alex, Engineer) - Disconnected'))
            $state.Prompts[0].Message | Should Not Match 'jdoe'
            $state.Calls.Count | Should Be 1
            $state.Calls[0].Arguments['CommandLine'] | Should BeExactly 'logoff.exe 3'
            $result.Succeeded | Should Be $true
            @($result.Data.SignedInUsers).Count | Should Be 2
        }

        It 'refuses to sign out a session that has no user' {
            $state = New-KNATEndpointActionTestState
            $state.SignedInReport = New-KNATEndpointActionTestReport -Users @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1))
            $root = Join-Path $TestDrive 'rule-logoff-missing'
            $failure = Get-KNATEndpointActionTestError { Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action LogOffSession -SessionId 7 -Configuration $script:Configuration -OperationRoot $root }
            ($null -ne $failure) | Should Be $true
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_ACTION_SESSION_NOT_FOUND'
            $state.Prompts.Count | Should Be 0
            $state.Calls.Count | Should Be 0
            (Get-KNATEndpointActionTestRecordCount -Root $root) | Should Be 0
        }

        It 'never checks or asks for an action that is not disruptive' {
            $state = New-KNATEndpointActionTestState
            $state.ConfirmAnswer = $false
            $state.SignedInReport = New-KNATEndpointActionTestReport -Users @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1))
            $quiet = @($script:Catalog | Where-Object { -not $_.Disruptive })
            $quiet.Count | Should Be 13
            foreach ($definition in $quiet) {
                $parameters = Get-KNATEndpointActionTestParameters -Action $definition.Name
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $definition.Name -Configuration $script:Configuration -OperationRoot (Join-Path $TestDrive 'rule-quiet') @parameters
                $result.Status | Should Be 'Succeeded'
                $result.Data.Disruptive | Should Be $false
                $result.Data.SignedInCheck | Should Be 'NotRequired'
            }
            $state.SignedInCalls.Count | Should Be 0
            $state.Prompts.Count | Should Be 0
        }

        It 'formats a user line with and without directory details' {
            $cases = @(
                @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1 -State 'Active' -DisplayName 'Doe, Jane' -Title 'Analyst'), 'jdoe (Doe, Jane, Analyst) - Active'),
                @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1 -State 'Disconnected' -DisplayName 'Doe, Jane'), 'jdoe (Doe, Jane) - Disconnected'),
                @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1 -State 'Active' -Title 'Analyst'), 'jdoe (Analyst) - Active'),
                @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1 -State 'Active'), 'jdoe - Active'),
                @([pscustomobject]@{ UserName = $null; RawText = ' asmith  2  Disc  42 ' }, 'asmith  2  Disc  42')
            )
            foreach ($case in $cases) {
                (& (Get-Module KNAT) { param ($u) Format-KNATSignedInUserText -User $u } $case[0]) | Should BeExactly $case[1]
            }
        }
    }

    Context 'WhatIf' {
        It 'does nothing at all for every action' {
            $state = New-KNATEndpointActionTestState
            $state.SignedInReport = New-KNATEndpointActionTestReport -Users @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 3))
            $root = Join-Path $TestDrive 'whatif'
            foreach ($definition in $script:Catalog) {
                $parameters = Get-KNATEndpointActionTestParameters -Action $definition.Name
                $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action $definition.Name -WhatIf -Configuration $script:Configuration -OperationRoot $root @parameters
                $result.PSObject.TypeNames[0] | Should Be 'KNAT.TargetResult'
                $result.Status | Should Be 'WhatIf'
                $result.Succeeded | Should Be $false
                $result.Changed | Should Be $false
                $result.Data.PSObject.TypeNames[0] | Should Be 'KNAT.EndpointActionResult'
                $result.Data.Action | Should Be $definition.Name
                $result.Data.Changed | Should Be $false
                $result.Data.Disruptive | Should Be $definition.Disruptive
                $result.Data.Message | Should Match '^What if: '
                $result.Data.Message | Should Match 'Nothing was changed and the computer was not contacted'
            }
            $state.Calls.Count | Should Be 0
            $state.Queries.Count | Should Be 0
            $state.ContextCount | Should Be 0
            $state.SignedInCalls.Count | Should Be 0
            $state.Prompts.Count | Should Be 0
            (Test-Path -LiteralPath $root) | Should Be $false
        }

        It 'does nothing with -WhatIf and -Force together' {
            $state = New-KNATEndpointActionTestState
            $root = Join-Path $TestDrive 'whatif-force'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action ShutDownComputer -Force -WhatIf -Configuration $script:Configuration -OperationRoot $root
            $result.Status | Should Be 'WhatIf'
            $state.Calls.Count | Should Be 0
            $state.ContextCount | Should Be 0
            (Test-Path -LiteralPath $root) | Should Be $false
        }
    }

    Context 'Operation record' {
        It 'records a successful action as a state-changing EndpointAction operation' {
            $state = New-KNATEndpointActionTestState
            $root = Join-Path $TestDrive 'record-success'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartService -Name 'Spooler' -Configuration $script:Configuration -OperationRoot $root
            $result.Succeeded | Should Be $true
            ($result.OperationId -is [guid]) | Should Be $true

            $operation = Get-KNATOperation -OperationId $result.OperationId -OperationRoot $root
            ($null -ne $operation) | Should Be $true
            $operation.Function | Should Be 'Invoke-KNATEndpointAction'
            $operation.Category | Should Be 'EndpointAction'
            $operation.StateChanging | Should Be $true
            $operation.ReadOnly | Should Be $false
            $operation.Status | Should Be 'Completed'
            $operation.TargetCount | Should Be 1
            $operation.CompletedCount | Should Be 1
            $operation.SucceededCount | Should Be 1
            $operation.FailedCount | Should Be 0

            $operationFolder = Join-Path $root $result.OperationId.ToString('D')
            $resultsPath = Join-Path $operationFolder 'results.jsonl'
            (Test-Path -LiteralPath $resultsPath) | Should Be $true
            $lines = @([IO.File]::ReadAllLines($resultsPath) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $lines.Count | Should Be 1
            $stored = $lines[0] | ConvertFrom-Json
            $stored.Function | Should Be 'Invoke-KNATEndpointAction'
            $stored.Target | Should Be 'KNAT-TEST-01'
            $stored.StateChanging | Should Be $true
            $stored.ReadOnly | Should Be $false
            $stored.Succeeded | Should Be $true
            $stored.Changed | Should Be $true
            $stored.Status | Should Be 'Succeeded'
            $stored.Data.Action | Should Be 'RestartService'
            $stored.Data.Target | Should Be 'Spooler'
            $stored.Data.Changed | Should Be $true
            @(Get-KNATOperation -OperationRoot $root).Count | Should Be 1
            Assert-MockCalled Get-KNATDataRoot -ModuleName KNAT -Times 0 -Exactly -Scope It
        }

        It 'records a failed action with Changed false' {
            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['StopService'] = 2
            $root = Join-Path $TestDrive 'record-failure'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action StopService -Name 'Spooler' -Configuration $script:Configuration -OperationRoot $root
            $result.Succeeded | Should Be $false
            $operation = Get-KNATOperation -OperationId $result.OperationId -OperationRoot $root
            $operation.Category | Should Be 'EndpointAction'
            $operation.StateChanging | Should Be $true
            $operation.Status | Should Be 'CompletedWithErrors'
            $operation.SucceededCount | Should Be 0
            $operation.FailedCount | Should Be 1
            $stored = @([IO.File]::ReadAllLines((Join-Path (Join-Path $root $result.OperationId.ToString('D')) 'results.jsonl')))[0] | ConvertFrom-Json
            $stored.Succeeded | Should Be $false
            $stored.Changed | Should Be $false
            $stored.Error.Code | Should Be 'KNAT_ENDPOINT_ACTION_SERVICE_STOP_FAILED'
        }

        It 'records the signed-in users that the check found' {
            $state = New-KNATEndpointActionTestState
            $state.SignedInReport = New-KNATEndpointActionTestReport -Users @((New-KNATEndpointActionTestUser -UserName 'jdoe' -SessionId 1 -DisplayName 'Doe, Jane' -Title 'Analyst'))
            $root = Join-Path $TestDrive 'record-users'
            $result = Invoke-KNATEndpointAction -ComputerName 'KNAT-TEST-01' -Action RestartComputer -Configuration $script:Configuration -OperationRoot $root
            $stored = @([IO.File]::ReadAllLines((Join-Path (Join-Path $root $result.OperationId.ToString('D')) 'results.jsonl')))[0] | ConvertFrom-Json
            $stored.Data.Disruptive | Should Be $true
            $stored.Data.SignedInCheck | Should Be 'UsersSignedIn'
            @($stored.Data.SignedInUsers).Count | Should Be 1
            @($stored.Data.SignedInUsers)[0].UserName | Should Be 'jdoe'
            @($stored.Data.SignedInUsers)[0].DisplayName | Should Be 'Doe, Jane'
        }
    }
}

Describe 'KNAT remote console (mocked process start)' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:Configuration = New-KNATEndpointActionTestConfiguration
        $script:HostLeaf = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # Tripwires: no test may open a window or use the operator's Documents\KNAT folder.
    Mock -ModuleName KNAT Start-Process { throw 'Start-Process tripwire: a real window was about to open.' }
    Mock -ModuleName KNAT Get-KNATDataRoot { throw 'The remote console tests must not use the operator data root.' }
    Mock -ModuleName KNAT Get-KNATIdentityContext { $script:KNATEndpointActionTest.Identity }
    Mock -ModuleName KNAT Start-KNATConsoleProcess {
        $state = $script:KNATEndpointActionTest
        $null = $state.ConsoleCalls.Add([pscustomobject]@{ FilePath = [string]$FilePath; ArgumentList = [string]$ArgumentList })
        [pscustomobject]@{ Id = 4242 }
    }

    Context 'Remote console' {
        It 'refuses an account that is not an elevated administrative account' {
            $state = New-KNATEndpointActionTestState
            $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890'; IsElevated = $true; IsAdministrativeAccount = $false }
            $failure = Get-KNATEndpointActionTestError { Start-KNATRemoteConsole -ComputerName 'KNAT-TEST-01' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'gate.jsonl') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
            $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890.adw'; IsElevated = $false; IsAdministrativeAccount = $true }
            $failure = Get-KNATEndpointActionTestError { Start-KNATRemoteConsole -ComputerName 'KNAT-TEST-01' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'gate.jsonl') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ELEVATION_REQUIRED'
            $state.ConsoleCalls.Count | Should Be 0
            (Test-Path -LiteralPath (Join-Path $TestDrive 'gate.jsonl')) | Should Be $false
        }

        It 'opens a window of the running PowerShell host that enters a session on the computer' {
            $state = New-KNATEndpointActionTestState
            $logPath = Join-Path $TestDrive 'console.jsonl'
            $result = Start-KNATRemoteConsole -ComputerName 'knat-test-01.corp.example.mil' -Configuration $script:Configuration -LogPath $logPath -PassThru
            $state.ConsoleCalls.Count | Should Be 1
            [IO.Path]::GetFileName($state.ConsoleCalls[0].FilePath) | Should Be $script:HostLeaf
            (Test-Path -LiteralPath $state.ConsoleCalls[0].FilePath -PathType Leaf) | Should Be $true
            $state.ConsoleCalls[0].ArgumentList | Should BeExactly "-NoExit -NoProfile -Command `"Enter-PSSession -ComputerName 'KNAT-TEST-01.CORP.EXAMPLE.MIL'`""

            $result.PSObject.TypeNames[0] | Should Be 'KNAT.RemoteConsole'
            $result.ComputerName | Should Be 'KNAT-TEST-01.CORP.EXAMPLE.MIL'
            $result.ProcessId | Should Be 4242
            $result.HostExecutable | Should Be $state.ConsoleCalls[0].FilePath
            ($result.StartedAt -is [datetimeoffset]) | Should Be $true

            $lines = @([IO.File]::ReadAllLines($logPath) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $lines.Count | Should Be 1
            $logged = $lines[0] | ConvertFrom-Json
            $logged.EventType | Should Be 'ToolInvoked'
            $logged.Function | Should Be 'Start-KNATRemoteConsole'
            $logged.Data.ComputerName | Should Be 'KNAT-TEST-01.CORP.EXAMPLE.MIL'
            $logged.Data.ConsoleProcessId | Should Be 4242
            Assert-MockCalled Start-Process -ModuleName KNAT -Times 0 -Exactly -Scope It
            Assert-MockCalled Get-KNATDataRoot -ModuleName KNAT -Times 0 -Exactly -Scope It
        }

        It 'returns nothing without -PassThru' {
            $state = New-KNATEndpointActionTestState
            $output = @(Start-KNATRemoteConsole -ComputerName 'KNAT-TEST-01' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'quiet.jsonl'))
            $output.Count | Should Be 0
            $state.ConsoleCalls.Count | Should Be 1
        }

        It 'opens a plain console for the local computer' {
            foreach ($name in @('.', 'localhost', $env:COMPUTERNAME)) {
                $state = New-KNATEndpointActionTestState
                $result = Start-KNATRemoteConsole -ComputerName $name -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'local.jsonl') -PassThru
                $state.ConsoleCalls.Count | Should Be 1
                $state.ConsoleCalls[0].ArgumentList | Should BeExactly '-NoExit -NoProfile'
                $result.ComputerName | Should Be $env:COMPUTERNAME.ToUpperInvariant()
                $result.IsLocal | Should Be $true
            }
        }

        It 'rejects a computer name that could add a command to the new window' {
            $state = New-KNATEndpointActionTestState
            $logPath = Join-Path $TestDrive 'injection.jsonl'
            $attempts = @(
                "pc01'; Remove-Item C:\Temp -Recurse; '", 'pc01"; calc.exe; "', 'pc01; calc.exe', 'pc01 | calc.exe', 'pc01 & calc.exe',
                'pc01$(calc.exe)', 'pc01`ncalc.exe', "pc01`ncalc.exe", 'pc01 -Credential x', "pc01'", '-EncodedCommand', 'pc01\share',
                'pc01/calc', 'pc 01', '(calc)', '{calc}', 'pc01,pc02', 'pc01%COMSPEC%', 'pc01^calc', 'pc01<calc', 'pc01>calc', 'pc01@calc', 'pc_01'
            )
            foreach ($attempt in $attempts) {
                $failure = Get-KNATEndpointActionTestError { Start-KNATRemoteConsole -ComputerName $attempt -Configuration $script:Configuration -LogPath $logPath }
                ($null -ne $failure) | Should Be $true
                $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_INVALID_TARGET'
            }
            $state.ConsoleCalls.Count | Should Be 0
            (Test-Path -LiteralPath $logPath) | Should Be $false
        }

        It 'only ever passes letters, digits, hyphens and dots to the command line' {
            foreach ($name in @('PC01', 'pc-01', 'pc01.corp.example.mil', 'A', '9pc')) {
                $state = New-KNATEndpointActionTestState
                $null = Start-KNATRemoteConsole -ComputerName $name -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'names.jsonl')
                $state.ConsoleCalls.Count | Should Be 1
                $state.ConsoleCalls[0].ArgumentList | Should Match "^-NoExit -NoProfile -Command `"Enter-PSSession -ComputerName '[A-Z0-9.-]+'`"$"
            }
        }

        It 'does nothing with -WhatIf' {
            $state = New-KNATEndpointActionTestState
            $logPath = Join-Path $TestDrive 'whatif.jsonl'
            $output = @(Start-KNATRemoteConsole -ComputerName 'KNAT-TEST-01' -Configuration $script:Configuration -LogPath $logPath -PassThru -WhatIf)
            $output.Count | Should Be 0
            $state.ConsoleCalls.Count | Should Be 0
            (Test-Path -LiteralPath $logPath) | Should Be $false
        }

        It 'resolves the PowerShell executable of the running host' {
            $path = & (Get-Module KNAT) { Get-KNATHostExecutablePath }
            [IO.Path]::GetFileName($path) | Should Be $script:HostLeaf
            (Test-Path -LiteralPath $path -PathType Leaf) | Should Be $true
        }
    }
}

Describe 'KNAT endpoint CIM seam (read-only local calls)' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    # These tests call the real seam, so they use only methods that read: GetOwner of this
    # PowerShell process and GetStringValue of the registry provider, on the local computer.
    It 'runs a method on the instances that match a filter' {
        $owner = & (Get-Module KNAT) {
            param ($ProcessNumber)
            $target = @(Resolve-KNATTarget -InputObject '.')[0]
            $context = New-KNATCimQueryContext -Target $target -TimeoutSeconds 60
            try {
                Invoke-KNATEndpointCimMethod -Context $context -ClassName 'Win32_Process' -Filter ('ProcessId = {0}' -f $ProcessNumber) -MethodName 'GetOwner'
            }
            finally { Remove-KNATCimQueryContext -Context $context }
        } $PID
        @($owner).Count | Should Be 1
        (& (Get-Module KNAT) { param ($r) Get-KNATEndpointMethodReturnCode -MethodResult $r } $owner) | Should Be 0
        $owner.User | Should Not BeNullOrEmpty
    }

    It 'returns nothing when no instance matches the filter' {
        $result = & (Get-Module KNAT) {
            $target = @(Resolve-KNATTarget -InputObject '.')[0]
            $context = New-KNATCimQueryContext -Target $target -TimeoutSeconds 60
            try {
                Invoke-KNATEndpointCimMethod -Context $context -ClassName 'Win32_Process' -Filter 'ProcessId = 4294967294' -MethodName 'GetOwner'
            }
            finally { Remove-KNATCimQueryContext -Context $context }
        }
        @($result | Where-Object { $null -ne $_ }).Count | Should Be 0
        ($null -eq (& (Get-Module KNAT) { param ($r) Get-KNATEndpointMethodReturnCode -MethodResult $r } $result)) | Should Be $true
    }

    It 'runs a static method of a class in another namespace, with arguments' {
        $value = & (Get-Module KNAT) {
            $target = @(Resolve-KNATTarget -InputObject '.')[0]
            $context = New-KNATCimQueryContext -Target $target -TimeoutSeconds 60
            try {
                Invoke-KNATEndpointCimMethod -Context $context -Namespace 'root\default' -ClassName 'StdRegProv' -MethodName 'GetStringValue' -Arguments @{
                    hDefKey = [uint32]2147483650; sSubKeyName = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion'; sValueName = 'ProductName'
                }
            }
            finally { Remove-KNATCimQueryContext -Context $context }
        }
        $value.ReturnValue | Should Be 0
        $value.sValue | Should Not BeNullOrEmpty
    }

    It 'runs a method on a supplied instance' {
        $owner = & (Get-Module KNAT) {
            param ($ProcessNumber)
            $target = @(Resolve-KNATTarget -InputObject '.')[0]
            $context = New-KNATCimQueryContext -Target $target -TimeoutSeconds 60
            try {
                $instance = Invoke-KNATCimQuery -Context $context -ClassName 'Win32_Process' -Filter ('ProcessId = {0}' -f $ProcessNumber) | Select-Object -First 1
                Invoke-KNATEndpointCimMethod -Context $context -ClassName 'Win32_Process' -InputObject $instance -MethodName 'GetOwner'
            }
            finally { Remove-KNATCimQueryContext -Context $context }
        } $PID
        $owner.ReturnValue | Should Be 0
    }

    It 'requires a live query context and a plain class name' {
        { & (Get-Module KNAT) { Invoke-KNATEndpointCimMethod -Context ([pscustomobject]@{ IsDisposed = $false }) -ClassName 'Win32_Process' -MethodName 'GetOwner' } } | Should Throw 'A live KNAT.CimQueryContext is required.'
        {
            & (Get-Module KNAT) {
                $context = [pscustomobject]@{ IsDisposed = $false; CimSession = $null; ComputerName = 'X' }
                $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
                Invoke-KNATEndpointCimMethod -Context $context -ClassName "Win32_Process WHERE Name = 'x'" -MethodName 'GetOwner'
            }
        } | Should Throw 'is not valid'
    }

    It 'recognises the local computer by its names' {
        foreach ($name in @('.', 'localhost', $env:COMPUTERNAME)) {
            (& (Get-Module KNAT) { param ($n) Test-KNATEndpointIsLocalComputer -Target (@(Resolve-KNATTarget -InputObject $n)[0]) } $name) | Should Be $true
        }
        (& (Get-Module KNAT) { Test-KNATEndpointIsLocalComputer -Target (@(Resolve-KNATTarget -InputObject 'KNAT-TEST-01')[0]) }) | Should Be $false
        $domainName = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().DomainName
        if (-not [string]::IsNullOrWhiteSpace($domainName)) {
            $fullName = '{0}.{1}' -f $env:COMPUTERNAME, $domainName
            (& (Get-Module KNAT) { param ($n) Test-KNATEndpointIsLocalComputer -Target (@(Resolve-KNATTarget -InputObject $n)[0]) } $fullName) | Should Be $true
        }
    }
}

Describe 'KNAT endpoint remoting seam (mocked Invoke-Command)' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    It 'sends the fixed TriggerSchedule script block with the schedule ID and the time left as timeouts' {
        $global:KNATRemoteSeamTestCall = $null
        Mock -ModuleName KNAT Invoke-Command {
            $global:KNATRemoteSeamTestCall = [pscustomobject]@{ ComputerName = $ComputerName; ScriptBlock = [string]$ScriptBlock; ArgumentList = @($ArgumentList); SessionOption = $SessionOption }
            [pscustomobject]@{ ReturnValue = $null; PSComputerName = 'KNAT-TEST-01' }
        }
        try {
            $answer = & (Get-Module KNAT) {
                $context = [pscustomobject]@{ ComputerName = 'KNAT-TEST-01'; CimSession = 'stand-in'; IsDisposed = $false; TimeoutSeconds = 30; Clock = [Diagnostics.Stopwatch]::StartNew() }
                $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
                Invoke-KNATEndpointRemoteCommand -Context $context -Operation ConfigMgrTriggerSchedule -ScheduleId '{00000000-0000-0000-0000-000000000021}'
            }
            $call = $global:KNATRemoteSeamTestCall
            @($call.ComputerName) -join ',' | Should Be 'KNAT-TEST-01'
            $call.ArgumentList -join ',' | Should BeExactly '{00000000-0000-0000-0000-000000000021}'
            $call.ScriptBlock | Should Match "Namespace 'root\\ccm' -ClassName 'SMS_Client' -MethodName 'TriggerSchedule'"
            $call.ScriptBlock | Should Match 'sScheduleID = \$Id'
            ($call.SessionOption.OpenTimeout.TotalSeconds -le 30 -and $call.SessionOption.OpenTimeout.TotalSeconds -gt 0) | Should Be $true
            ($call.SessionOption.OperationTimeout.TotalSeconds -le 30 -and $call.SessionOption.OperationTimeout.TotalSeconds -gt 0) | Should Be $true
            ($null -eq $answer.ReturnValue) | Should Be $true
        }
        finally { Remove-Variable -Name KNATRemoteSeamTestCall -Scope Global -ErrorAction SilentlyContinue }
    }

    It 'returns the ReturnValue the remote computer reported' {
        Mock -ModuleName KNAT Invoke-Command { [pscustomobject]@{ ReturnValue = 5 } }
        $answer = & (Get-Module KNAT) {
            $context = [pscustomobject]@{ ComputerName = 'KNAT-TEST-01'; CimSession = 'stand-in'; IsDisposed = $false }
            $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
            Invoke-KNATEndpointRemoteCommand -Context $context -Operation ConfigMgrTriggerSchedule -ScheduleId '{00000000-0000-0000-0000-000000000001}'
        }
        $answer.ReturnValue | Should Be 5
    }

    It 'refuses anything but a schedule ID, and a context that is not live' {
        Mock -ModuleName KNAT Invoke-Command { throw 'Invoke-Command must not run for a refused call.' }
        # Caught here rather than with Should Throw: under PowerShell 7, Pester 3.4 does not see a
        # parameter validation error raised inside the module scope.
        $refused = $null
        try {
            & (Get-Module KNAT) {
                $context = [pscustomobject]@{ ComputerName = 'KNAT-TEST-01'; CimSession = 'stand-in'; IsDisposed = $false }
                $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
                Invoke-KNATEndpointRemoteCommand -Context $context -Operation ConfigMgrTriggerSchedule -ScheduleId "'; Restart-Computer; '"
            }
        }
        catch { $refused = $_ }
        ($null -ne $refused) | Should Be $true
        [string]$refused.FullyQualifiedErrorId | Should Match 'ParameterArgumentValidationError'
        {
            & (Get-Module KNAT) {
                Invoke-KNATEndpointRemoteCommand -Context ([pscustomobject]@{ IsDisposed = $false }) -Operation ConfigMgrTriggerSchedule -ScheduleId '{00000000-0000-0000-0000-000000000001}'
            }
        } | Should Throw 'A live KNAT.CimQueryContext is required.'
        Assert-MockCalled Invoke-Command -ModuleName KNAT -Times 0 -Exactly -Scope It
    }
}

Describe 'KNAT 0.24.0 remote tools, Group Policy report and BitLocker recovery keys' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:Configuration = New-KNATEndpointActionTestConfiguration
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Mock -ModuleName KNAT Start-Process { throw 'Start-Process tripwire: a real window was about to open.' }
    Mock -ModuleName KNAT Get-KNATIdentityContext { $script:KNATEndpointActionTest.Identity }
    Mock -ModuleName KNAT Start-KNATConsoleProcess {
        $null = $script:KNATEndpointActionTest.ConsoleCalls.Add([pscustomobject]@{ FilePath = [string]$FilePath; ArgumentList = [string]$ArgumentList })
        [pscustomobject]@{ Id = 4243 }
    }

    Context 'Remote tools' {
        Mock -ModuleName KNAT Get-KNATDataRoot { throw 'The remote tool tests must not use the operator data root.' }

        It 'opens each tool pointed at the computer' {
            $state = New-KNATEndpointActionTestState
            $expected = [ordered]@{
                RemoteDesktop      = @('mstsc.exe', '/v:KNAT-TEST-01')
                ComputerManagement = @('mmc.exe', 'compmgmt.msc /computer:KNAT-TEST-01')
                EventViewer        = @('eventvwr.exe', 'KNAT-TEST-01')
                Services           = @('mmc.exe', 'services.msc /computer:KNAT-TEST-01')
                AdminShare         = @('explorer.exe', '\\KNAT-TEST-01\C$')
            }
            foreach ($tool in $expected.Keys) {
                $result = Start-KNATRemoteTool -ComputerName 'knat-test-01' -Tool $tool -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'tools.jsonl') -PassThru
                $result.Tool | Should BeExactly $tool
                $result.ProcessId | Should Be 4243
                $result.PSObject.TypeNames[0] | Should Be 'KNAT.RemoteTool'
            }
            $state.ConsoleCalls.Count | Should Be 5
            $index = 0
            foreach ($tool in $expected.Keys) {
                [IO.Path]::GetFileName($state.ConsoleCalls[$index].FilePath) | Should BeExactly $expected[$tool][0]
                $state.ConsoleCalls[$index].ArgumentList | Should BeExactly $expected[$tool][1]
                $index++
            }
            $log = @(Get-Content -LiteralPath (Join-Path $TestDrive 'tools.jsonl') | ForEach-Object { $_ | ConvertFrom-Json })
            $log.Count | Should Be 5
            $log[0].eventType | Should Be 'ToolInvoked'
        }
        It 'refuses Remote Desktop to this computer, non-admin sessions and bad names' {
            $state = New-KNATEndpointActionTestState
            $failure = Get-KNATEndpointActionTestError { Start-KNATRemoteTool -ComputerName '.' -Tool RemoteDesktop -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'local.jsonl') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_TOOL_LOCAL'
            $failure = Get-KNATEndpointActionTestError { Start-KNATRemoteTool -ComputerName 'PC01 /admin' -Tool RemoteDesktop -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'bad.jsonl') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ENDPOINT_INVALID_TARGET'
            $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890'; IsElevated = $true; IsAdministrativeAccount = $false }
            $failure = Get-KNATEndpointActionTestError { Start-KNATRemoteTool -ComputerName 'KNAT-TEST-01' -Tool Services -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'gate.jsonl') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
            $state.ConsoleCalls.Count | Should Be 0
        }
        It 'opens the local tools for this computer by its name' {
            $state = New-KNATEndpointActionTestState
            $null = Start-KNATRemoteTool -ComputerName '.' -Tool EventViewer -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'localtool.jsonl')
            $state.ConsoleCalls[0].ArgumentList | Should BeExactly ([string]$env:COMPUTERNAME)
        }
    }

    Context 'Group Policy report' {
        It 'runs gpresult for the computer scope and saves the HTML under the KNAT data folder' {
            $state = New-KNATEndpointActionTestState
            $state.DataRoot = Join-Path $TestDrive 'data'
            Mock -ModuleName KNAT Get-KNATDataRoot { $script:KNATEndpointActionTest.DataRoot }
            Mock -ModuleName KNAT Invoke-KNATGpResult {
                $null = $script:KNATEndpointActionTest.Calls.Add([string]$ArgumentList)
                $path = [regex]::Match($ArgumentList, '/h "([^"]+)"').Groups[1].Value
                Set-Content -LiteralPath $path -Value '<html></html>'
                [pscustomobject]@{ ExitCode = 0; TimedOut = $false; Output = '' }
            }
            $result = Export-KNATGroupPolicyReport -ComputerName 'knat-test-01' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'gp.jsonl')
            $result.Succeeded | Should Be $true
            $result.Scope | Should BeExactly 'Computer'
            $result.Path | Should Match '\\Reports\\GroupPolicy\\GPResult-KNAT-TEST-01-\d{8}-\d{6}\.html$'
            (Test-Path -LiteralPath $result.Path) | Should Be $true
            $state.Calls[0] | Should Match '^/s KNAT-TEST-01 /scope computer /h "[^"]+\.html" /f$'
        }
        It 'reports a user scope, a failure and a timeout' {
            $state = New-KNATEndpointActionTestState
            Mock -ModuleName KNAT Invoke-KNATGpResult {
                $null = $script:KNATEndpointActionTest.Calls.Add([string]$ArgumentList)
                if ($ArgumentList -match '/user') { [pscustomobject]@{ ExitCode = 1; TimedOut = $false; Output = 'ERROR: The user does not have RSoP data.' } }
                else { [pscustomobject]@{ ExitCode = -1; TimedOut = $true; Output = '' } }
            }
            $path = Join-Path $TestDrive 'out\user.html'
            $result = Export-KNATGroupPolicyReport -ComputerName 'KNAT-TEST-01' -Scope User -UserName 'CORP\1234567890' -Path $path -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'gp2.jsonl')
            $result.Succeeded | Should Be $false
            $result.Message | Should Match 'exit code 1\. ERROR: The user does not have RSoP data\.'
            $state.Calls[0] | Should Match '/scope user /user CORP\\1234567890 /h'
            $result = Export-KNATGroupPolicyReport -ComputerName 'KNAT-TEST-01' -Path $path -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'gp2.jsonl')
            $result.Message | Should Match 'did not finish'
            { Export-KNATGroupPolicyReport -ComputerName 'KNAT-TEST-01' -Scope User -UserName 'a b' -Path $path -Configuration $script:Configuration } | Should Throw 'not a valid user name'
            { Export-KNATGroupPolicyReport -ComputerName 'KNAT-TEST-01' -Path (Join-Path $TestDrive 'x.txt') -Configuration $script:Configuration } | Should Throw '.html'
        }
    }

    Context 'BitLocker recovery keys' {
        Mock -ModuleName KNAT Get-KNATDataRoot { throw 'The recovery key tests must not use the operator data root.' }
        Mock -ModuleName KNAT New-KNATCimQueryContext {
            $context = [pscustomobject]@{ CimSession = $null; Transport = 'WSMan'; IsDisposed = $false }
            $context.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
            $context
        }
        Mock -ModuleName KNAT Remove-KNATCimQueryContext { }
        Mock -ModuleName KNAT Invoke-KNATCimQuery {
            @([pscustomobject]@{ DeviceID = 'V1'; DriveLetter = 'C:' }, [pscustomobject]@{ DeviceID = 'V2'; DriveLetter = 'D:' })
        }
        Mock -ModuleName KNAT Invoke-KNATCimReadMethod {
            if ($MethodName -eq 'GetKeyProtectors') {
                if ($InputObject.DriveLetter -eq 'C:') { [pscustomobject]@{ VolumeKeyProtectorID = @('{11111111-1111-1111-1111-111111111111}') } }
                else { [pscustomobject]@{ VolumeKeyProtectorID = $null } }
            }
            else { [pscustomobject]@{ NumericalPassword = '111111-222222-333333-444444-555555-666666-777777-888888'; ReturnValue = 0 } }
        }

        It 'returns the recovery password and logs only the count' {
            $state = New-KNATEndpointActionTestState
            $logPath = Join-Path $TestDrive 'keys.jsonl'
            $keys = @(Get-KNATBitLockerRecoveryKey -ComputerName 'KNAT-TEST-01' -Configuration $script:Configuration -LogPath $logPath)
            $keys.Count | Should Be 1
            $keys[0].DriveLetter | Should BeExactly 'C:'
            $keys[0].RecoveryPassword | Should BeExactly '111111-222222-333333-444444-555555-666666-777777-888888'
            $keys[0].PSObject.TypeNames[0] | Should Be 'KNAT.BitLockerRecoveryKey'
            Assert-MockCalled -ModuleName KNAT Invoke-KNATCimReadMethod -Times 2 -Exactly -ParameterFilter { $MethodName -eq 'GetKeyProtectors' -and [uint32]$Arguments.KeyProtectorType -eq 3 }
            Assert-MockCalled -ModuleName KNAT Remove-KNATCimQueryContext -Times 1 -Exactly
            $logText = [IO.File]::ReadAllText($logPath)
            $logText | Should Not Match '111111-222222'
            $logText | Should Not Match '11111111-1111'
            $logText | Should Match '1 found'
        }
        It 'needs an elevated admin session' {
            $state = New-KNATEndpointActionTestState
            $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890.adw'; IsElevated = $false; IsAdministrativeAccount = $true }
            $failure = Get-KNATEndpointActionTestError { Get-KNATBitLockerRecoveryKey -ComputerName 'KNAT-TEST-01' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'k2.jsonl') }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ELEVATION_REQUIRED'
        }
    }
}

Describe 'KNAT 0.24.0 software, updates, scripts and file copy (mocked remoting)' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:Configuration = New-KNATEndpointActionTestConfiguration
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Mock -ModuleName KNAT Start-Process { throw 'Start-Process tripwire.' }
    Mock -ModuleName KNAT Invoke-Command { throw 'Invoke-Command tripwire.' }
    Mock -ModuleName KNAT New-PSSession { throw 'New-PSSession tripwire.' }
    Mock -ModuleName KNAT Invoke-WebRequest { throw 'Invoke-WebRequest tripwire.' }
    Mock -ModuleName KNAT Get-KNATIdentityContext { $script:KNATEndpointActionTest.Identity }
    Mock -ModuleName KNAT Invoke-KNATRemoteSessionOperation {
        $state = $script:KNATEndpointActionTest
        $null = $state.RemoteCalls.Add([pscustomobject]@{ ComputerName = $ComputerName; IsLocal = $IsLocal; Operation = $Operation; Arguments = $Arguments; LocalFile = $LocalFile })
        switch ($Operation) {
            'UninstallSoftware' { [pscustomobject]@{ ExitCode = [int]$state.ReturnCodes['Uninstall']; Output = ''; Details = [pscustomobject]@{ DisplayName = 'Example App'; Version = '1.2'; Method = 'WindowsInstaller'; Command = 'msiexec.exe /x {GUID} /qn /norestart' }; StagedPath = $null } }
            'InstallUpdatePackage' { [pscustomobject]@{ ExitCode = [int]$state.ReturnCodes['Install']; Output = ''; Details = [pscustomobject]@{ Tool = 'wusa.exe' }; StagedPath = $null } }
            'RunScript' { [pscustomobject]@{ ExitCode = 0; Output = 'hello from target'; Details = $null; StagedPath = $null } }
            'CopyFile' { [pscustomobject]@{ ExitCode = 0; Output = ''; Details = [pscustomobject]@{ Sha256 = [string]$state.ReturnCodes['Hash'] }; StagedPath = 'C:\Users\Public\Desktop\file.txt' } }
        }
    }

    Context 'Uninstall software' {
        It 'uninstalls by product code or by exact name and explains the exit code' {
            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['Uninstall'] = 3010
            $result = Uninstall-KNATSoftware -ComputerName 'knat-test-01' -ProductCode '{12345678-1234-1234-1234-123456789012}' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'u.jsonl') -Confirm:$false
            $result.Succeeded | Should Be $true
            $result.RestartRequired | Should Be $true
            $result.DisplayName | Should BeExactly 'Example App'
            $state.RemoteCalls[0].Operation | Should BeExactly 'UninstallSoftware'
            $state.RemoteCalls[0].ComputerName | Should BeExactly 'KNAT-TEST-01'
            $state.RemoteCalls[0].Arguments['ProductCode'] | Should BeExactly '{12345678-1234-1234-1234-123456789012}'
            $state.ReturnCodes['Uninstall'] = 1603
            $result = Uninstall-KNATSoftware -ComputerName 'KNAT-TEST-01' -DisplayName ' Example App ' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'u.jsonl') -Confirm:$false
            $result.Succeeded | Should Be $false
            $result.Message | Should Match '1603'
            $state.RemoteCalls[1].Arguments['DisplayName'] | Should BeExactly 'Example App'
        }
        It 'refuses a malformed product code and a normal account, and does nothing with -WhatIf' {
            $state = New-KNATEndpointActionTestState
            # Parameter validation: an explicit catch, because Pester 3.4 under PowerShell 7 does not see it with Should Throw.
            (Get-KNATEndpointActionTestError { Uninstall-KNATSoftware -ComputerName 'KNAT-TEST-01' -ProductCode 'not-a-guid' -Configuration $script:Configuration }) | Should Not BeNullOrEmpty
            $null = Uninstall-KNATSoftware -ComputerName 'KNAT-TEST-01' -DisplayName 'Example App' -Configuration $script:Configuration -WhatIf
            $state.RemoteCalls.Count | Should Be 0
            $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890'; IsElevated = $true; IsAdministrativeAccount = $false }
            $failure = Get-KNATEndpointActionTestError { Uninstall-KNATSoftware -ComputerName 'KNAT-TEST-01' -DisplayName 'Example App' -Configuration $script:Configuration -Confirm:$false }
            $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
        }
    }

    Context 'Update packages and the Update Catalog' {
        It 'installs an .msu file and refuses other files' {
            $state = New-KNATEndpointActionTestState
            $state.ReturnCodes['Install'] = 2359302
            $package = Join-Path $TestDrive 'windows11.0-kb5034441-x64.msu'
            Set-Content -LiteralPath $package -Value 'package'
            $result = Install-KNATUpdatePackage -ComputerName 'KNAT-TEST-01' -Path $package -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'i.jsonl') -Confirm:$false
            $result.Succeeded | Should Be $true
            $result.Message | Should Match 'already installed'
            $result.Tool | Should BeExactly 'wusa.exe'
            $state.RemoteCalls[0].LocalFile | Should BeExactly $package
            $other = Join-Path $TestDrive 'setup.exe'
            Set-Content -LiteralPath $other -Value 'x'
            { Install-KNATUpdatePackage -ComputerName 'KNAT-TEST-01' -Path $other -Configuration $script:Configuration -Confirm:$false } | Should Throw '.msu or .cab'
        }
        It 'reads the catalog search results and filters them' {
            $null = New-KNATEndpointActionTestState
            Mock -ModuleName KNAT Invoke-KNATUpdateCatalogRequest {
                '<table><tr><td id="11111111-1111-1111-1111-111111111111_C1_R1"><a id="11111111-1111-1111-1111-111111111111_link" href="#">  2024-01 Update for Windows 11 Version 23H2 for x64-based Systems (KB5034441)  </a></td>' +
                '<td id="11111111-1111-1111-1111-111111111111_C2_R1"> Windows 11 </td><td id="11111111-1111-1111-1111-111111111111_C3_R1"> Security Updates </td>' +
                '<td id="11111111-1111-1111-1111-111111111111_C4_R1"> 1/9/2024 </td><td><span id="11111111-1111-1111-1111-111111111111_size">250.1 MB</span></td></tr>' +
                '<tr><td><a id="22222222-2222-2222-2222-222222222222_link" href="#">2024-01 Update for Windows 10 for x86-based Systems (KB5034441)</a></td></tr></table>'
            }
            $all = @(Find-KNATUpdateCatalog -KB '5034441')
            $all.Count | Should Be 2
            $all[0].Title | Should BeExactly '2024-01 Update for Windows 11 Version 23H2 for x64-based Systems (KB5034441)'
            $all[0].Products | Should BeExactly 'Windows 11'
            $all[0].Classification | Should BeExactly 'Security Updates'
            $all[0].Size | Should BeExactly '250.1 MB'
            $all[0].KB | Should BeExactly 'KB5034441'
            @(Find-KNATUpdateCatalog -KB 'KB5034441' -Product 'Windows 11' -Architecture x64).Count | Should Be 1
            @(Find-KNATUpdateCatalog -KB 'KB5034441' -Architecture arm64).Count | Should Be 0
            Assert-MockCalled -ModuleName KNAT Invoke-KNATUpdateCatalogRequest -ParameterFilter { $Uri -eq 'https://www.catalog.update.microsoft.com/Search.aspx?q=KB5034441' }
            (Get-KNATEndpointActionTestError { Find-KNATUpdateCatalog -KB 'KB12' }) | Should Not BeNullOrEmpty
        }
        It 'downloads only package files from Microsoft hosts' {
            $null = New-KNATEndpointActionTestState
            Mock -ModuleName KNAT Invoke-KNATUpdateCatalogRequest { "downloadInformation[0].files[0].url = 'https://catalog.s.download.windowsupdate.com/c/msdownload/update/windows11.0-kb5034441-x64.msu';" }
            Mock -ModuleName KNAT Save-KNATDownload { Set-Content -LiteralPath $Path -Value 'msu' }
            $files = @(Save-KNATUpdateCatalogFile -UpdateId '11111111-1111-1111-1111-111111111111' -Destination (Join-Path $TestDrive 'updates'))
            $files.Count | Should Be 1
            $files[0].FileName | Should BeExactly 'windows11.0-kb5034441-x64.msu'
            (Test-Path -LiteralPath $files[0].Path) | Should Be $true
            Assert-MockCalled -ModuleName KNAT Invoke-KNATUpdateCatalogRequest -ParameterFilter { $Body -match '^updateIDs=' -and $Uri -like '*DownloadDialog.aspx' }
            Mock -ModuleName KNAT Invoke-KNATUpdateCatalogRequest { "x.url = 'https://evil.example.test/a.msu';" }
            { Save-KNATUpdateCatalogFile -UpdateId '11111111-1111-1111-1111-111111111111' -Destination (Join-Path $TestDrive 'updates2') } | Should Throw 'unexpected host'
        }
    }

    Context 'Scripts and file copy' {
        It 'lists scripts without running them' {
            $folder = Join-Path $TestDrive 'scripts'
            $null = New-Item -Path $folder -ItemType Directory
            Set-Content -LiteralPath (Join-Path $folder 'Fix-Thing.ps1') -Value "<#`r`n.SYNOPSIS`r`n    Fixes the thing.`r`n#>`r`nparam([string]`$ComputerName)`r`nthrow 'must not run'"
            Set-Content -LiteralPath (Join-Path $folder 'Broken.ps1') -Value 'function {'
            Set-Content -LiteralPath (Join-Path $folder 'notes.txt') -Value 'x'
            $entries = @(Get-KNATScriptCatalog -Path $folder -Configuration $script:Configuration)
            $entries.Count | Should Be 2
            $fix = $entries | Where-Object { $_.Name -eq 'Fix-Thing.ps1' }
            $fix.Synopsis | Should BeExactly 'Fixes the thing.'
            $fix.AcceptsComputerName | Should Be $true
            $fix.Runnable | Should Be $true
            ($entries | Where-Object { $_.Name -eq 'Broken.ps1' }).Runnable | Should Be $false
        }
        It 'runs a script on the target or on this PC with the computer name' {
            $state = New-KNATEndpointActionTestState
            Mock -ModuleName KNAT Invoke-KNATLocalScript { $null = $script:KNATEndpointActionTest.Calls.Add([string]$ComputerName); [pscustomobject]@{ ExitCode = 2; Output = 'local output' } }
            $script = Join-Path $TestDrive 'Run-Me.ps1'
            Set-Content -LiteralPath $script -Value 'param([string]$ComputerName) "hi"'
            $remote = Invoke-KNATScript -ComputerName 'KNAT-TEST-01' -Path $script -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 's.jsonl') -Confirm:$false
            $remote.Output | Should BeExactly 'hello from target'
            $remote.Succeeded | Should Be $true
            $state.RemoteCalls[0].Operation | Should BeExactly 'RunScript'
            $local = Invoke-KNATScript -ComputerName 'KNAT-TEST-01' -Path $script -RunOn Local -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 's.jsonl') -Confirm:$false
            $local.Succeeded | Should Be $false
            $local.ExitCode | Should Be 2
            $state.Calls[0] | Should BeExactly 'KNAT-TEST-01'
            [IO.File]::ReadAllText((Join-Path $TestDrive 's.jsonl')) | Should Not Match 'local output|hello from target'
        }
        It 'copies a file, checks its hash and keeps going after a failed computer' {
            $state = New-KNATEndpointActionTestState
            $file = Join-Path $TestDrive 'file.txt'
            Set-Content -LiteralPath $file -Value 'content'
            $state.ReturnCodes['Hash'] = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
            $results = @(Copy-KNATFileToComputer -ComputerName @('KNAT-TEST-01', 'bad name!') -Path $file -Destination 'C:\Users\Public\Desktop\' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'c.jsonl') -Confirm:$false)
            $results.Count | Should Be 2
            $results[0].Verified | Should Be $true
            $results[0].Destination | Should BeExactly 'C:\Users\Public\Desktop'
            $results[1].Succeeded | Should Be $false
            $state.RemoteCalls[0].Arguments['Destination'] | Should BeExactly 'C:\Users\Public\Desktop'
            $state.ReturnCodes['Hash'] = 'DIFFERENT'
            (Copy-KNATFileToComputer -ComputerName 'KNAT-TEST-01' -Path $file -Destination 'C:\Temp' -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'c.jsonl') -Confirm:$false).Verified | Should Be $false
            { Copy-KNATFileToComputer -ComputerName 'KNAT-TEST-01' -Path $file -Destination '\\server\share' -Configuration $script:Configuration } | Should Throw 'folder path on the computer'
            { Copy-KNATFileToComputer -ComputerName 'KNAT-TEST-01' -Path $file -Destination 'C:\Users\..\Windows' -Configuration $script:Configuration } | Should Throw 'folder path on the computer'
        }
    }
}

Describe 'KNAT 0.24.0 profile cleanup and package deployment (mocked remoting)' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        $script:Configuration = New-KNATEndpointActionTestConfiguration
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Mock -ModuleName KNAT Invoke-Command { throw 'Invoke-Command tripwire.' }
    Mock -ModuleName KNAT New-PSSession { throw 'New-PSSession tripwire.' }
    Mock -ModuleName KNAT Get-KNATIdentityContext { $script:KNATEndpointActionTest.Identity }
    Mock -ModuleName KNAT Invoke-KNATRemoteSessionOperation {
        $state = $script:KNATEndpointActionTest
        $null = $state.RemoteCalls.Add([pscustomobject]@{ Operation = $Operation; Arguments = $Arguments; LocalFile = $LocalFile; LocalFolder = $LocalFolder; ComputerName = $ComputerName })
        if ($Operation -eq 'RemoveUserProfiles') {
            $log = @(
                '[2026-12-16 10:00:00] [INFO] Skipping operator1 (S-1-5-21-1-2-3-1001): profile is loaded.',
                '[2026-12-16 10:00:00] [INFO] Profile meets removal criteria: Profile: jdoe; Path: C:\Users\jdoe; SID: S-1-5-21-1-2-3-1002',
                '[2026-12-16 10:00:01] [INFO] Successfully removed profile: jdoe (S-1-5-21-1-2-3-1002)',
                '[2026-12-16 10:00:01] [INFO] Profile meets removal criteria: Profile: asmith; Path: C:\Users\asmith; SID: S-1-5-21-1-2-3-1003',
                '[2026-12-16 10:00:02] [ERROR] Failed to remove profile asmith (S-1-5-21-1-2-3-1003). Access is denied.'
            ) -join "`r`n"
            if ($Arguments['Parameters'].ContainsKey('WhatIf')) { $log = ($log -split "`r`n")[0..1] + ($log -split "`r`n")[3] -join "`r`n" }
            return [pscustomobject]@{ ExitCode = 0; Output = 'Cleanup completed.'; Details = [pscustomobject]@{ LogPath = 'C:\Windows\Logs\UserProfileCleanup\x.log'; LogText = $log }; StagedPath = $null }
        }
        [pscustomobject]@{ ExitCode = [int]$state.ReturnCodes['Deploy']; Output = 'toolkit log tail'; Details = [pscustomobject]@{ DeploymentScript = 'Deploy-Application.ps1'; TimedOut = $false; ToolkitLogPath = 'C:\Windows\Logs\Software\x.log'; DurationSeconds = 42 }; StagedPath = 'C:\Windows\Temp\KNAT-1' }
    }

    It 'previews and runs the shipped profile cleanup script with the configured exclusions' {
        $state = New-KNATEndpointActionTestState
        $preview = Remove-KNATUserProfile -ComputerName 'KNAT-TEST-01' -InactiveDays 45 -Preview -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'p.jsonl')
        $preview.Mode | Should BeExactly 'Preview'
        $preview.WouldRemove | Should Be 2
        $preview.Skipped | Should Be 1
        $call = $state.RemoteCalls[0]
        $call.Operation | Should BeExactly 'RemoveUserProfiles'
        [IO.Path]::GetFileName($call.LocalFile) | Should BeExactly 'Remove-InactiveUserProfiles.ps1'
        (Test-Path -LiteralPath $call.LocalFile) | Should Be $true
        $call.Arguments['Parameters']['InactiveForDays'] | Should Be 45
        $call.Arguments['Parameters']['WhatIf'] | Should Be $true
        (@($call.Arguments['Parameters']['ExcludedProfiles']) -contains 'SDC_Admin') | Should Be $true
        $live = Remove-KNATUserProfile -ComputerName 'KNAT-TEST-01' -InactiveDays 45 -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'p.jsonl') -Confirm:$false
        $live.Removed | Should Be 1
        $live.Failed | Should Be 1
        $live.Succeeded | Should Be $false
        (@($live.Profiles | Where-Object { $_.Action -eq 'Failed' })[0].Reason) | Should BeExactly 'Access is denied.'
        $state.RemoteCalls[1].Arguments['Parameters'].ContainsKey('WhatIf') | Should Be $false
    }
    It 'refuses a bad exclusion and does nothing on a normal account' {
        $state = New-KNATEndpointActionTestState
        { Remove-KNATUserProfile -ComputerName 'KNAT-TEST-01' -InactiveDays 45 -ExcludedProfiles @('a;b') -Configuration $script:Configuration -Confirm:$false } | Should Throw 'not a folder name'
        $state.Identity = [pscustomobject]@{ ProcessIdentity = 'CORP\1234567890'; IsElevated = $true; IsAdministrativeAccount = $false }
        $failure = Get-KNATEndpointActionTestError { Remove-KNATUserProfile -ComputerName 'KNAT-TEST-01' -InactiveDays 45 -Preview -Configuration $script:Configuration }
        $failure.FullyQualifiedErrorId | Should Be 'KNAT_ADMIN_ACCOUNT_REQUIRED'
        $state.RemoteCalls.Count | Should Be 0
    }
    It 'deploys a PSAppDeployToolkit package folder and reads the exit code' {
        $state = New-KNATEndpointActionTestState
        $package = Join-Path $TestDrive '7-Zip'
        $null = New-Item -Path $package -ItemType Directory
        Set-Content -LiteralPath (Join-Path $package 'Deploy-Application.ps1') -Value '# toolkit'
        $state.ReturnCodes['Deploy'] = 3010
        $result = Invoke-KNATPackageDeployment -ComputerName 'KNAT-TEST-01' -PackagePath $package -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'd.jsonl') -Confirm:$false
        $result.Succeeded | Should Be $true
        $result.RestartRequired | Should Be $true
        $result.Package | Should BeExactly '7-Zip'
        $state.RemoteCalls[0].Operation | Should BeExactly 'DeployPackage'
        $state.RemoteCalls[0].LocalFolder | Should BeExactly $package
        $state.RemoteCalls[0].Arguments['DeploymentType'] | Should BeExactly 'Install'
        $state.RemoteCalls[0].Arguments['DeployMode'] | Should BeExactly 'NonInteractive'
        $state.ReturnCodes['Deploy'] = 1603
        $failed = Invoke-KNATPackageDeployment -ComputerName 'KNAT-TEST-01' -PackagePath $package -DeploymentType Uninstall -Configuration $script:Configuration -LogPath (Join-Path $TestDrive 'd.jsonl') -Confirm:$false
        $failed.Succeeded | Should Be $false
        $failed.StagedPath | Should BeExactly 'C:\Windows\Temp\KNAT-1'
        $empty = Join-Path $TestDrive 'NotAPackage'
        $null = New-Item -Path $empty -ItemType Directory
        { Invoke-KNATPackageDeployment -ComputerName 'KNAT-TEST-01' -PackagePath $empty -Configuration $script:Configuration -Confirm:$false } | Should Throw 'Deploy-Application.ps1'
    }
}
