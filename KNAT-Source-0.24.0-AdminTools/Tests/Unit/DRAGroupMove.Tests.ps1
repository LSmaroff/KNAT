#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

# Every helper below replaces the vendor DRA commands with in-memory functions and keeps every
# path under the test drive. Nothing contacts DRA, Active Directory, or the network.
function New-SyntheticDraPlanCsv {
    param ([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][int]$RowCount)
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('distinguishedName,MoveToOU,Ticket,Reason')
    for ($index = 1; $index -le $RowCount; $index++) {
        $lines.Add(('"CN=Group {0},OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CHG-1,"Synthetic test"' -f $index))
    }
    Set-Content -LiteralPath $Path -Value $lines.ToArray() -Encoding UTF8
}

function Invoke-SyntheticDraGroupMoveBatch {
    # Online-validates and executes a plan. Fault StopAfterFirstMove requests a stop with
    # Stop-KNATOperation inside the first vendor call; FailSecondMove makes the second call throw.
    param (
        [Parameter(Mandatory)][System.Management.Automation.PSModuleInfo]$Module,
        [Parameter(Mandatory)][string]$CsvPath,
        [Parameter(Mandatory)][string]$WorkPath,
        [ValidateSet('None', 'StopAfterFirstMove', 'FailSecondMove')][string]$Fault = 'None'
    )
    & $Module {
        param($CsvPath, $WorkPath, $Fault)
        $script:KnatTestGroupDn = @{}
        $script:KnatTestMoveCalls = New-Object System.Collections.ArrayList
        $script:KnatTestOperationRoot = Join-Path $WorkPath 'operations'
        $script:KnatTestFault = $Fault
        function Get-DRAGroup {
            [CmdletBinding()]
            param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                [switch]$VisiblePropertiesOnly,[int]$Timeout)
            $rdn = $Identifier.Substring(0, $Identifier.IndexOf(','))
            $current = if ($script:KnatTestGroupDn.ContainsKey($rdn)) { $script:KnatTestGroupDn[$rdn] } else { $Identifier }
            [pscustomobject]@{ DistinguishedName=$current; Domain=$Domain }
        }
        function Get-DRAOU {
            [CmdletBinding()]
            param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                [switch]$VisiblePropertiesOnly,[int]$Timeout)
            [pscustomobject]@{ DistinguishedName=$Identifier; Domain=$Domain }
        }
        function Move-DRAGroup {
            [CmdletBinding()]
            param([string]$Domain,[string]$Identifier,[string]$TargetContainer,[int]$Timeout,[switch]$Force)
            $null = $script:KnatTestMoveCalls.Add($Identifier)
            if ($script:KnatTestFault -eq 'FailSecondMove' -and $script:KnatTestMoveCalls.Count -eq 2) {
                throw 'The operation has timed out.'
            }
            $rdn = $Identifier.Substring(0, $Identifier.IndexOf(','))
            $script:KnatTestGroupDn[$rdn] = $rdn + ',' + $TargetContainer
            if ($script:KnatTestFault -eq 'StopAfterFirstMove' -and $script:KnatTestMoveCalls.Count -eq 1) {
                $operationDirectory = @(Get-ChildItem -LiteralPath $script:KnatTestOperationRoot -Directory)[0]
                $null = Stop-KNATOperation -OperationId ([guid]$operationDirectory.Name) -OperationRoot $script:KnatTestOperationRoot -Confirm:$false
            }
            [pscustomobject]@{ Moved=$true }
        }
        $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $WorkPath 'none.json') -LastValidConfigurationPath (Join-Path $WorkPath 'last.json')
        $configuration.EffectiveConfiguration.DRA.enabled = $true
        $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
        $online = Test-KNATDRAGroupMovePlan -Plan (Import-KNATDRAGroupMovePlan -Path $CsvPath) -Online -Configuration $configuration
        $execution = @(Invoke-KNATDRAGroupMove -Plan $online -Configuration $configuration -OperationRoot $script:KnatTestOperationRoot `
            -Confirm:$false -VerificationTimeoutSeconds 2 -VerificationPollSeconds 1)
        [pscustomobject]@{
            Execution = $execution
            MoveCalls = @($script:KnatTestMoveCalls.ToArray())
            Operation = Get-KNATOperation -OperationId $execution[0].OperationId -OperationRoot $script:KnatTestOperationRoot
            Progress  = Get-KNATOperationProgress -OperationId $execution[0].OperationId -OperationRoot $script:KnatTestOperationRoot
        }
    } $CsvPath $WorkPath $Fault
}

function Invoke-SyntheticDraStoppedBatch {
    # Runs a two-row batch in its own runspace and stops that pipeline, as Ctrl+C does, while the
    # second row is inside the vendor call or inside verification.
    param (
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$CsvPath,
        [Parameter(Mandatory)][string]$WorkPath,
        [Parameter(Mandatory)][string]$OperationRoot,
        [Parameter(Mandatory)][ValidateSet('VendorCall', 'Verification')][string]$StopDuring
    )
    $sync = [hashtable]::Synchronized(@{ Phase = 'Starting' })
    $runner = [powershell]::Create()
    try {
        $null = $runner.AddScript({
            param($ManifestPath, $CsvPath, $WorkPath, $OperationRoot, $StopDuring, $Sync)
            $module = Import-Module -Name $ManifestPath -Force -PassThru -ErrorAction Stop
            & $module {
                param($CsvPath, $WorkPath, $OperationRoot, $StopDuring, $Sync)
                $script:KnatTestSync = $Sync
                $script:KnatTestStopDuring = $StopDuring
                $script:KnatTestGroupDn = @{}
                $script:KnatTestHideMove = $false
                function Get-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    $rdn = $Identifier.Substring(0, $Identifier.IndexOf(','))
                    if ($script:KnatTestHideMove) {
                        # Verification never sees the new name, so the batch stays in verification.
                        $script:KnatTestSync.Phase = 'Stoppable'
                        return [pscustomobject]@{ DistinguishedName=($rdn + ',OU=Old,DC=example,DC=mil') }
                    }
                    $current = if ($script:KnatTestGroupDn.ContainsKey($rdn)) { $script:KnatTestGroupDn[$rdn] } else { $Identifier }
                    [pscustomobject]@{ DistinguishedName=$current }
                }
                function Get-DRAOU {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Move-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string]$TargetContainer,[int]$Timeout,[switch]$Force)
                    $rdn = $Identifier.Substring(0, $Identifier.IndexOf(','))
                    $script:KnatTestGroupDn[$rdn] = $rdn + ',' + $TargetContainer
                    if ($rdn -eq 'CN=Group 2') {
                        if ($script:KnatTestStopDuring -eq 'VendorCall') {
                            # DRA has applied the move, but the call has not returned yet.
                            $script:KnatTestSync.Phase = 'Stoppable'
                            Start-Sleep -Seconds 60
                        }
                        else { $script:KnatTestHideMove = $true }
                    }
                    [pscustomobject]@{ Moved=$true }
                }
                $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $WorkPath 'none.json') -LastValidConfigurationPath (Join-Path $WorkPath 'last.json')
                $configuration.EffectiveConfiguration.DRA.enabled = $true
                $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
                $online = Test-KNATDRAGroupMovePlan -Plan (Import-KNATDRAGroupMovePlan -Path $CsvPath) -Online -Configuration $configuration
                $Sync.Phase = 'Executing'
                $null = Invoke-KNATDRAGroupMove -Plan $online -Configuration $configuration -OperationRoot $OperationRoot `
                    -Confirm:$false -VerificationTimeoutSeconds 120 -VerificationPollSeconds 1
                $Sync.Phase = 'Returned'
            } $CsvPath $WorkPath $OperationRoot $StopDuring $Sync
        }).AddArgument($ManifestPath).AddArgument($CsvPath).AddArgument($WorkPath).AddArgument($OperationRoot).AddArgument($StopDuring).AddArgument($sync)
        $invocation = $runner.BeginInvoke()
        # Generous: a busy host can need minutes to import the module into the new runspace.
        $deadline = [datetime]::Now.AddSeconds(300)
        while ($sync.Phase -ne 'Stoppable' -and -not $invocation.IsCompleted -and [datetime]::Now -lt $deadline) {
            Start-Sleep -Milliseconds 100
        }
        $phaseAtStop = [string]$sync.Phase
        if ($phaseAtStop -ne 'Stoppable') {
            $phaseAtStop = '{0}; errors: {1}' -f $phaseAtStop, (@($runner.Streams.Error | ForEach-Object { [string]$_ }) -join ' | ')
        }
        Start-Sleep -Milliseconds 300
        $runner.Stop()
        [pscustomobject]@{ PhaseAtStop = $phaseAtStop; State = [string]$runner.InvocationStateInfo.State }
    }
    finally { $runner.Dispose() }
}

Describe 'KNAT DRA group-move foundation' {
    BeforeAll { $script:Module = Import-Module $moduleManifest -Force -PassThru }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    It 'imports the legacy MoveToOU CSV shape without network activity' {
        $path = Join-Path $TestDrive 'moves.csv'
        @'
distinguishedName,MoveToOU,Ticket,Reason
"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CHG-1,"Approved move"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
        $plan = Import-KNATDRAGroupMovePlan -Path $path
        $plan.PSObject.TypeNames[0] | Should Be 'KNAT.DRA.GroupMovePlan'
        $plan.RowCount | Should Be 1
        $plan.EligibleCount | Should Be 1
        $plan.Items[0].ExpectedDistinguishedName | Should Be 'CN=Group One,OU=New,DC=example,DC=mil'
        $plan.Items[0].Domain | Should Be 'example.mil'
        $plan.ReadyForExecution | Should Be $false
    }

    It 'reports duplicates, no-op rows, and cross-domain rows' {
        $path = Join-Path $TestDrive 'invalid.csv'
        @'
distinguishedName,TargetContainer
"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil"
"CN=Group One,OU=Old,DC=example,DC=mil","OU=Other,DC=example,DC=mil"
"CN=No Op,OU=Same,DC=example,DC=mil","OU=Same,DC=example,DC=mil"
"CN=Cross,OU=Old,DC=example,DC=mil","OU=New,DC=other,DC=mil"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
        $plan = Import-KNATDRAGroupMovePlan -Path $path
        $plan.RowCount | Should Be 4
        $plan.InvalidCount | Should Be 2
        $plan.NoOpCount | Should Be 1
        $plan.Items[1].IsDuplicate | Should Be $true
        ($plan.Items[3].ValidationErrors -join ' ') | Should Match 'Cross-domain'
    }

    Context 'CSV line numbers' {
        It 'reports the file line of each row when the CSV has a #TYPE line, a blank line, or a multi-line field' {
            $typePath = Join-Path $TestDrive 'type-header.csv'
            @(
                '#TYPE System.Management.Automation.PSCustomObject'
                'distinguishedName,MoveToOU'
                '"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil"'
                '"CN=Group One,OU=Old,DC=example,DC=mil","OU=Other,DC=example,DC=mil"'
            ) | Set-Content -LiteralPath $typePath -Encoding UTF8
            $typePlan = Import-KNATDRAGroupMovePlan -Path $typePath
            (@($typePlan.Items | ForEach-Object RowNumber) -join ',') | Should Be '3,4'
            $typePlan.Items[1].DuplicateOfRow | Should Be 3
            ($typePlan.Items[1].ValidationErrors -join ' ') | Should Match 'duplicates CSV row 3\.'

            $layoutPath = Join-Path $TestDrive 'layout.csv'
            @(
                'distinguishedName,MoveToOU,Reason'
                '"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil","First line'
                'second line"'
                ''
                '"CN=Group Two,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil","One line"'
            ) | Set-Content -LiteralPath $layoutPath -Encoding UTF8
            $layoutPlan = Import-KNATDRAGroupMovePlan -Path $layoutPath
            $layoutPlan.RowCount | Should Be 2
            (@($layoutPlan.Items | ForEach-Object RowNumber) -join ',') | Should Be '2,5'
        }

        It 'numbers a plain CSV from line 2' {
            $path = Join-Path $TestDrive 'plain-lines.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 3
            $plan = Import-KNATDRAGroupMovePlan -Path $path
            (@($plan.Items | ForEach-Object RowNumber) -join ',') | Should Be '2,3,4'
        }
    }

    It 'keeps shipped group moves separately disabled' {
        $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
        $configuration.EffectiveConfiguration.DRA.enabled | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowGroupMove | Should Be $false
    }

    It 'applies ticket and reason requirements during offline validation' {
        $path = Join-Path $TestDrive 'requirements.csv'
        'distinguishedName,MoveToOU' | Set-Content -LiteralPath $path -Encoding UTF8
        '"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil"' | Add-Content -LiteralPath $path -Encoding UTF8
        $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
        $configuration.EffectiveConfiguration.Safety.requireTicket = $true
        $configuration.EffectiveConfiguration.Safety.requireReason = $true
        $plan = Import-KNATDRAGroupMovePlan -Path $path
        $tested = Test-KNATDRAGroupMovePlan -Plan $plan -Configuration $configuration
        $tested.InvalidCount | Should Be 1
        ($tested.Items[0].ValidationErrors -join ' ') | Should Match 'ticket'
        ($tested.Items[0].ValidationErrors -join ' ') | Should Match 'reason'
    }

    It 'splits escaped distinguished-name components and derives the DNS domain' {
        $result = & $script:Module {
            [pscustomobject]@{
                Parts = @(Split-KNATDistinguishedName -DistinguishedName 'CN=Group\, One,OU=Old,DC=example,DC=mil')
                Domain = Get-KNATDnsDomainFromDistinguishedName -DistinguishedName 'CN=Group\, One,OU=Old,DC=example,DC=mil'
            }
        }
        $result.Parts.Count | Should Be 4
        $result.Parts[0] | Should Be 'CN=Group\, One'
        $result.Domain | Should Be 'example.mil'
    }

    Context 'online-validation guard' {
        It 'requires online validation before execution' {
            $path = Join-Path $TestDrive 'offline.csv'
            @'
distinguishedName,MoveToOU
"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
            # Every later gate is open, so only the online-validation guard can refuse these plans.
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
            $configuration.EffectiveConfiguration.DRA.enabled = $true
            $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
            Mock -ModuleName KNAT Test-KNATDRAGroupMovePlan { throw 'Online preflight was reached.' }
            $operationRoot = Join-Path $TestDrive 'guard-operations'
            $offline = Import-KNATDRAGroupMovePlan -Path $path
            $onlineNotReady = Import-KNATDRAGroupMovePlan -Path $path
            $onlineNotReady.ValidationMode = 'Online'
            $offlineForgedReady = Import-KNATDRAGroupMovePlan -Path $path
            $offlineForgedReady.ReadyForExecution = $true
            $onlineTextReady = Import-KNATDRAGroupMovePlan -Path $path
            $onlineTextReady.ValidationMode = 'Online'
            $onlineTextReady.ReadyForExecution = 'false'
            foreach ($plan in @($offline, $onlineNotReady, $offlineForgedReady, $onlineTextReady)) {
                $message = $null
                try { $null = Invoke-KNATDRAGroupMove -Plan $plan -Configuration $configuration -OperationRoot $operationRoot -Confirm:$false }
                catch { $message = $_.Exception.Message }
                $message | Should Be 'Plan must pass online validation before execution.'
            }
            Assert-MockCalled -ModuleName KNAT Test-KNATDRAGroupMovePlan -Times 0 -Exactly -Scope It
            (Test-Path -LiteralPath $operationRoot) | Should Be $false
        }

        It 'refuses an online-ready plan while DRA is parked in the shipped configuration' {
            $path = Join-Path $TestDrive 'parked.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 1
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
            Mock -ModuleName KNAT Test-KNATDRAGroupMovePlan { throw 'Online preflight was reached.' }
            $plan = Import-KNATDRAGroupMovePlan -Path $path
            $plan.ValidationMode = 'Online'
            $plan.ReadyForExecution = $true
            $message = $null
            try { $null = Invoke-KNATDRAGroupMove -Plan $plan -Configuration $configuration -OperationRoot (Join-Path $TestDrive 'parked-operations') -Confirm:$false }
            catch { $message = $_.Exception.Message }
            $message | Should Be 'DRA integration is disabled in effective configuration.'
            Assert-MockCalled -ModuleName KNAT Test-KNATDRAGroupMovePlan -Times 0 -Exactly -Scope It
        }
    }

    Context 'Boolean gates' {
        It 'keeps every gate closed when the gate values are text instead of Boolean true' {
            $path = Join-Path $TestDrive 'gates.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 1
            $state = & $script:Module {
                param($CsvPath, $WorkPath)
                $script:KnatTestMoveCount = 0
                function Get-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Get-DRAOU {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Move-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string]$TargetContainer,[int]$Timeout,[switch]$Force)
                    $script:KnatTestMoveCount++
                    [pscustomobject]@{ Moved=$true }
                }
                $operationRoot = Join-Path $WorkPath 'gate-operations'
                $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $WorkPath 'none.json') -LastValidConfigurationPath (Join-Path $WorkPath 'last.json')
                $configuration.EffectiveConfiguration.DRA.enabled = $true
                $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
                $plan = Import-KNATDRAGroupMovePlan -Path $CsvPath
                $ready = Test-KNATDRAGroupMovePlan -Plan $plan -Online -Configuration $configuration
                $outcomes = foreach ($gateValue in @('false', 'False', 'true', '0')) {
                    $configuration.EffectiveConfiguration.DRA.enabled = $gateValue
                    $configuration.EffectiveConfiguration.DRA.allowGroupMove = $gateValue
                    $validated = Test-KNATDRAGroupMovePlan -Plan $plan -Online -Configuration $configuration
                    $invokeMessage = $null
                    try { $null = Invoke-KNATDRAGroupMove -Plan $ready -Configuration $configuration -OperationRoot $operationRoot -Confirm:$false }
                    catch { $invokeMessage = $_.Exception.Message }
                    $readMessage = $null
                    try { $null = Get-KNATDRAObject -ObjectType Group -Identity 'CN=Group 1,OU=Old,DC=example,DC=mil' -Domain 'example.mil' -Configuration $configuration }
                    catch { $readMessage = $_.Exception.Message }
                    [pscustomobject]@{
                        Ready=$validated.ReadyForExecution; DRAEnabled=$validated.DRAEnabled; GroupMoveEnabled=$validated.GroupMoveEnabled
                        InvokeMessage=$invokeMessage; ReadMessage=$readMessage
                    }
                }
                $configuration.EffectiveConfiguration.DRA.enabled = $true
                $configuration.EffectiveConfiguration.DRA.allowGroupMove = 'false'
                $moveGateMessage = $null
                try { $null = Invoke-KNATDRAGroupMove -Plan $ready -Configuration $configuration -OperationRoot $operationRoot -Confirm:$false }
                catch { $moveGateMessage = $_.Exception.Message }
                [pscustomobject]@{
                    Ready=$ready; Outcomes=@($outcomes); MoveGateMessage=$moveGateMessage
                    MoveCount=$script:KnatTestMoveCount; OperationRootCreated=(Test-Path -LiteralPath $operationRoot)
                }
            } $path $TestDrive
            $state.Ready.ReadyForExecution | Should Be $true
            $state.Ready.DRAEnabled | Should Be $true
            $state.Ready.GroupMoveEnabled | Should Be $true
            $state.Outcomes.Count | Should Be 4
            foreach ($outcome in $state.Outcomes) {
                $outcome.Ready | Should Be $false
                $outcome.DRAEnabled | Should Be $false
                $outcome.GroupMoveEnabled | Should Be $false
                $outcome.InvokeMessage | Should Be 'DRA integration is disabled in effective configuration.'
                $outcome.ReadMessage | Should Be 'DRA PowerShell integration is disabled in effective configuration.'
            }
            $state.MoveGateMessage | Should Be 'DRA group moves are disabled by DRA.allowGroupMove.'
            $state.MoveCount | Should Be 0
            $state.OperationRootCreated | Should Be $false
        }
    }

    It 'online-validates and executes one synthetic move with verification' {
        $path = Join-Path $TestDrive 'synthetic-online.csv'
        @'
distinguishedName,MoveToOU,Ticket,Reason
"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CHG-1,"Synthetic test"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
        $operationRoot = Join-Path $TestDrive 'operations'
        $result = & $script:Module {
            param($CsvPath, $OperationsPath)
            $script:CurrentGroupDn = 'CN=Group One,OU=Old,DC=example,DC=mil'
            function Get-DRAGroup {
                [CmdletBinding()]
                param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                    [switch]$VisiblePropertiesOnly,[int]$Timeout)
                [pscustomobject]@{ DistinguishedName=$script:CurrentGroupDn; Domain=$Domain; Identifier=$Identifier }
            }
            function Get-DRAOU {
                [CmdletBinding()]
                param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                    [switch]$VisiblePropertiesOnly,[int]$Timeout)
                [pscustomobject]@{ DistinguishedName=$Identifier; Domain=$Domain }
            }
            function Move-DRAGroup {
                [CmdletBinding()]
                param([string]$Domain,[string]$Identifier,[string]$TargetContainer,[int]$Timeout,[switch]$Force)
                $firstComma = $Identifier.IndexOf(',')
                $script:CurrentGroupDn = $Identifier.Substring(0,$firstComma) + ',' + $TargetContainer
                [pscustomobject]@{ Moved=$true; DistinguishedName=$script:CurrentGroupDn; Force=[bool]$Force }
            }
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $OperationsPath 'none.json') -LastValidConfigurationPath (Join-Path $OperationsPath 'last.json')
            $configuration.EffectiveConfiguration.DRA.enabled = $true
            $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
            $plan = Import-KNATDRAGroupMovePlan -Path $CsvPath
            $online = Test-KNATDRAGroupMovePlan -Plan $plan -Online -Configuration $configuration
            $execution = @(Invoke-KNATDRAGroupMove -Plan $online -Configuration $configuration -OperationRoot $OperationsPath -Confirm:$false -VerificationTimeoutSeconds 2 -VerificationPollSeconds 1)
            [pscustomobject]@{ Plan=$online; Execution=$execution; CurrentDn=$script:CurrentGroupDn }
        } $path $operationRoot
        $result.Plan.ReadyForExecution | Should Be $true
        $result.Plan.Items[0].SourceResolved | Should Be $true
        $result.Plan.Items[0].TargetResolved | Should Be $true
        $result.Execution.Count | Should Be 1
        $result.Execution[0].Status | Should Be 'MovedAndVerified'
        $result.Execution[0].Changed | Should Be $true
        $result.CurrentDn | Should Be 'CN=Group One,OU=New,DC=example,DC=mil'
        (Test-Path -LiteralPath $operationRoot -PathType Container) | Should Be $true
    }

    Context 'stop requests' {
        It 'submits no further rows after Stop-KNATOperation and records them as Cancelled' {
            $path = Join-Path $TestDrive 'stop.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 3
            $work = Join-Path $TestDrive 'stop-work'
            $null = New-Item -ItemType Directory -Path $work -Force
            $run = Invoke-SyntheticDraGroupMoveBatch -Module $script:Module -CsvPath $path -WorkPath $work -Fault StopAfterFirstMove
            $run.MoveCalls.Count | Should Be 1
            (@($run.Execution | ForEach-Object Status) -join ',') | Should Be 'MovedAndVerified,Cancelled,Cancelled'
            $run.Execution[1].Changed | Should Be $false
            $run.Execution[1].Data.Submitted | Should Be $false
            $run.Execution[2].Data.NotSubmittedReason | Should Match 'Stop-KNATOperation'
            $run.Operation.Status | Should Be 'Cancelled'
            $run.Operation.CompletedCount | Should Be 3
            $run.Operation.SucceededCount | Should Be 1
            $run.Operation.CancelledCount | Should Be 2
            $run.Progress.Status | Should Be 'Cancelled'
            $run.Progress.CancelledCount | Should Be 2
        }

        It 'submits every row when no stop is requested' {
            $path = Join-Path $TestDrive 'no-stop.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 3
            $work = Join-Path $TestDrive 'no-stop-work'
            $null = New-Item -ItemType Directory -Path $work -Force
            $run = Invoke-SyntheticDraGroupMoveBatch -Module $script:Module -CsvPath $path -WorkPath $work
            $run.MoveCalls.Count | Should Be 3
            (@($run.Execution | ForEach-Object Status) -join ',') | Should Be 'MovedAndVerified,MovedAndVerified,MovedAndVerified'
            $run.Operation.Status | Should Be 'Completed'
            $run.Operation.SucceededCount | Should Be 3
            $run.Operation.CancelledCount | Should Be 0
            $run.Progress.Status | Should Be 'Completed'
        }
    }

    Context 'submission failures' {
        It 'submits no further rows after a SubmissionFailedOrUnknown row' {
            $path = Join-Path $TestDrive 'outage.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 4
            $work = Join-Path $TestDrive 'outage-work'
            $null = New-Item -ItemType Directory -Path $work -Force
            $run = Invoke-SyntheticDraGroupMoveBatch -Module $script:Module -CsvPath $path -WorkPath $work -Fault FailSecondMove
            $run.MoveCalls.Count | Should Be 2
            (@($run.Execution | ForEach-Object Status) -join ',') | Should Be 'MovedAndVerified,SubmissionFailedOrUnknown,NotSubmitted,NotSubmitted'
            $run.Execution[1].Data.Submitted | Should Be 'Unknown'
            foreach ($notSubmitted in @($run.Execution[2], $run.Execution[3])) {
                $notSubmitted.Data.Submitted | Should Be $false
                $notSubmitted.Changed | Should Be $false
                $notSubmitted.Error | Should Be $null
                $notSubmitted.Data.NotSubmittedReason | Should Match 'SubmissionFailedOrUnknown'
            }
            $run.Operation.Status | Should Be 'CompletedWithErrors'
            $run.Operation.CompletedCount | Should Be 4
            $run.Operation.SucceededCount | Should Be 1
            $run.Operation.FailedCount | Should Be 1
            $run.Operation.SkippedCount | Should Be 2
            $run.Progress.Status | Should Be 'CompletedWithErrors'
        }
    }

    Context 'online validation during a DRA outage' {
        It 'skips later lookups once both lookups for one row fail, and names the row errors when execution is refused' {
            $path = Join-Path $TestDrive 'read-outage.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 3
            $state = & $script:Module {
                param($CsvPath, $WorkPath)
                $script:KnatTestReadsFail = $false
                $script:KnatTestReadCount = 0
                $script:KnatTestMoveCount = 0
                function Get-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    $script:KnatTestReadCount++
                    if ($script:KnatTestReadsFail) { throw 'The operation has timed out.' }
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Get-DRAOU {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    $script:KnatTestReadCount++
                    if ($script:KnatTestReadsFail) { throw 'The operation has timed out.' }
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Move-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string]$TargetContainer,[int]$Timeout,[switch]$Force)
                    $script:KnatTestMoveCount++
                    [pscustomobject]@{ Moved=$true }
                }
                $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $WorkPath 'none.json') -LastValidConfigurationPath (Join-Path $WorkPath 'last.json')
                $configuration.EffectiveConfiguration.DRA.enabled = $true
                $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
                $plan = Import-KNATDRAGroupMovePlan -Path $CsvPath
                $ready = Test-KNATDRAGroupMovePlan -Plan $plan -Online -Configuration $configuration
                $script:KnatTestReadsFail = $true
                $script:KnatTestReadCount = 0
                $outage = Test-KNATDRAGroupMovePlan -Plan $plan -Online -Configuration $configuration
                $validationReads = $script:KnatTestReadCount
                $script:KnatTestReadCount = 0
                $invokeMessage = $null
                try { $null = Invoke-KNATDRAGroupMove -Plan $ready -Configuration $configuration -OperationRoot (Join-Path $WorkPath 'outage-operations') -Confirm:$false }
                catch { $invokeMessage = $_.Exception.Message }
                [pscustomobject]@{
                    Ready=$ready; Outage=$outage; ValidationReads=$validationReads; InvokeReads=$script:KnatTestReadCount
                    InvokeMessage=$invokeMessage; MoveCount=$script:KnatTestMoveCount
                }
            } $path $TestDrive
            $state.Ready.ReadyForExecution | Should Be $true
            $state.ValidationReads | Should Be 2
            $state.Outage.ReadyForExecution | Should Be $false
            ($state.Outage.Items[0].ValidationErrors -join ' ') | Should Match 'Source group lookup failed'
            ($state.Outage.Items[0].ValidationErrors -join ' ') | Should Match 'Target OU lookup failed'
            ($state.Outage.Items[1].ValidationErrors -join ' ') | Should Be 'Online lookup skipped because both DRA lookups failed for row 2.'
            ($state.Outage.Items[2].ValidationErrors -join ' ') | Should Be 'Online lookup skipped because both DRA lookups failed for row 2.'
            $state.InvokeReads | Should Be 2
            $state.InvokeMessage | Should Match '^DRA group-move preflight failed\. Row 2: Source group lookup failed'
            $state.InvokeMessage | Should Match 'Row 3: Online lookup skipped'
            $state.MoveCount | Should Be 0
        }

        It 'still looks up later rows when only the source group of one row is not found' {
            $path = Join-Path $TestDrive 'not-found.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 3
            $state = & $script:Module {
                param($CsvPath, $WorkPath)
                $script:KnatTestReadCount = 0
                function Get-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    $script:KnatTestReadCount++
                    if ($Identifier -like 'CN=Group 1,*') { throw 'The object was not found.' }
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Get-DRAOU {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    $script:KnatTestReadCount++
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Move-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string]$TargetContainer,[int]$Timeout,[switch]$Force)
                    [pscustomobject]@{ Moved=$true }
                }
                $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $WorkPath 'none.json') -LastValidConfigurationPath (Join-Path $WorkPath 'last.json')
                $configuration.EffectiveConfiguration.DRA.enabled = $true
                $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
                $validated = Test-KNATDRAGroupMovePlan -Plan (Import-KNATDRAGroupMovePlan -Path $CsvPath) -Online -Configuration $configuration
                [pscustomobject]@{ Plan=$validated; Reads=$script:KnatTestReadCount }
            } $path $TestDrive
            $state.Reads | Should Be 6
            $state.Plan.ReadyForExecution | Should Be $false
            ($state.Plan.Items[0].ValidationErrors -join ' ') | Should Match 'Source group lookup failed'
            $state.Plan.Items[1].IsValid | Should Be $true
            $state.Plan.Items[1].SourceResolved | Should Be $true
            $state.Plan.Items[2].IsValid | Should Be $true
        }
    }

    Context 'revalidating a validated plan' {
        It 'lets a row that failed an earlier online lookup pass once DRA resolves it, and keeps import errors' {
            $path = Join-Path $TestDrive 'revalidate.csv'
            @'
distinguishedName,MoveToOU,Ticket,Reason
"CN=Group 1,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CHG-1,"Synthetic test"
"CN=Group 2,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CHG-1,"Synthetic test"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
            $duplicatePath = Join-Path $TestDrive 'revalidate-duplicate.csv'
            @'
distinguishedName,MoveToOU,Ticket,Reason
"CN=Group 1,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CHG-1,"Synthetic test"
"CN=Group 1,OU=Old,DC=example,DC=mil","OU=Other,DC=example,DC=mil",CHG-1,"Synthetic test"
'@ | Set-Content -LiteralPath $duplicatePath -Encoding UTF8
            $state = & $script:Module {
                param($CsvPath, $DuplicatePath, $WorkPath)
                $script:KnatTestMissingGroup = 'CN=Group 1,'
                function Get-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    if ($null -ne $script:KnatTestMissingGroup -and $Identifier.StartsWith($script:KnatTestMissingGroup)) { throw 'The object was not found.' }
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Get-DRAOU {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                        [switch]$VisiblePropertiesOnly,[int]$Timeout)
                    [pscustomobject]@{ DistinguishedName=$Identifier }
                }
                function Move-DRAGroup {
                    [CmdletBinding()]
                    param([string]$Domain,[string]$Identifier,[string]$TargetContainer,[int]$Timeout,[switch]$Force)
                    [pscustomobject]@{ Moved=$true }
                }
                $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $WorkPath 'none.json') -LastValidConfigurationPath (Join-Path $WorkPath 'last.json') -DoNotUpdateLastValid
                $configuration.EffectiveConfiguration.DRA.enabled = $true
                $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
                $first = Test-KNATDRAGroupMovePlan -Plan (Import-KNATDRAGroupMovePlan -Path $CsvPath) -Online -Configuration $configuration
                $script:KnatTestMissingGroup = $null
                $second = Test-KNATDRAGroupMovePlan -Plan $first -Online -Configuration $configuration
                $duplicateFirst = Test-KNATDRAGroupMovePlan -Plan (Import-KNATDRAGroupMovePlan -Path $DuplicatePath) -Online -Configuration $configuration
                $duplicateSecond = Test-KNATDRAGroupMovePlan -Plan $duplicateFirst -Online -Configuration $configuration
                [pscustomobject]@{ First=$first; Second=$second; DuplicateSecond=$duplicateSecond }
            } $path $duplicatePath $TestDrive
            $state.First.ReadyForExecution | Should Be $false
            ($state.First.Items[0].ValidationErrors -join ' ') | Should Match 'Source group lookup failed'
            @($state.First.Items[0].ImportValidationErrors).Count | Should Be 0
            $state.Second.ReadyForExecution | Should Be $true
            $state.Second.Items[0].IsValid | Should Be $true
            @($state.Second.Items[0].ValidationErrors).Count | Should Be 0
            $state.Second.Items[0].SourceResolved | Should Be $true
            $state.Second.Items[0].Ticket | Should Be 'CHG-1'
            $state.DuplicateSecond.ReadyForExecution | Should Be $false
            ($state.DuplicateSecond.Items[1].ValidationErrors -join ' ') | Should Match 'duplicates CSV row 2\.'
            ($state.DuplicateSecond.Items[1].ImportValidationErrors -join ' ') | Should Match 'duplicates CSV row 2\.'
        }
    }

    Context 'interrupted batches' {
        It 'records the row in the vendor call and closes the operation as Interrupted when the batch is stopped' {
            $path = Join-Path $TestDrive 'interrupt-call.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 2
            $operationRoot = Join-Path $TestDrive 'interrupt-call-operations'
            $run = Invoke-SyntheticDraStoppedBatch -ManifestPath $moduleManifest -CsvPath $path -WorkPath $TestDrive -OperationRoot $operationRoot -StopDuring VendorCall
            $run.PhaseAtStop | Should Be 'Stoppable'
            $run.State | Should Be 'Stopped'
            $operation = @(Get-KNATOperation -OperationRoot $operationRoot)
            $operation.Count | Should Be 1
            $operation[0].Status | Should Be 'Interrupted'
            ($null -ne $operation[0].EndTime) | Should Be $true
            $operation[0].CompletedCount | Should Be 2
            $operation[0].SucceededCount | Should Be 1
            $operation[0].FailedCount | Should Be 1
            $rows = @(Get-KNATOperationResult -OperationId $operation[0].OperationId -OperationRoot $operationRoot)
            $rows.Count | Should Be 2
            $rows[1].Target | Should Be 'CN=Group 2,OU=Old,DC=example,DC=mil'
            $rows[1].Status | Should Be 'SubmissionFailedOrUnknown'
            $rows[1].Data.Submitted | Should Be 'Unknown'
            $rows[1].Data.Interrupted | Should Be $true
            $rows[1].Error.Code | Should Be 'KNAT_DRA_MOVE_INTERRUPTED'
            $progress = Get-KNATOperationProgress -OperationId $operation[0].OperationId -OperationRoot $operationRoot
            $progress.Status | Should Be 'Failed'
            $progress.Message | Should Be 'DRA group-move operation was interrupted before completion.'
        }

        It 'records a row stopped during verification as submitted' {
            $path = Join-Path $TestDrive 'interrupt-verify.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 2
            $operationRoot = Join-Path $TestDrive 'interrupt-verify-operations'
            $run = Invoke-SyntheticDraStoppedBatch -ManifestPath $moduleManifest -CsvPath $path -WorkPath $TestDrive -OperationRoot $operationRoot -StopDuring Verification
            $run.PhaseAtStop | Should Be 'Stoppable'
            $run.State | Should Be 'Stopped'
            $operation = @(Get-KNATOperation -OperationRoot $operationRoot)
            $operation[0].Status | Should Be 'Interrupted'
            $rows = @(Get-KNATOperationResult -OperationId $operation[0].OperationId -OperationRoot $operationRoot)
            $rows.Count | Should Be 2
            $rows[1].Status | Should Be 'MovedVerificationFailed'
            $rows[1].Data.Submitted | Should Be $true
            $rows[1].Changed | Should Be $true
        }
    }

    Context 'final operation record' {
        It 'closes the operation as Interrupted when the final record is rejected, as on the daylight-saving fall-back night' {
            # The old wall-clock check rejected an end time inside the repeated fall-back hour.
            Mock -ModuleName KNAT New-KNATOperation -ParameterFilter { $Status -eq 'Completed' } -MockWith { throw 'EndTime cannot be earlier than StartTime.' }
            $path = Join-Path $TestDrive 'final-record.csv'
            New-SyntheticDraPlanCsv -Path $path -RowCount 1
            $work = Join-Path $TestDrive 'final-record-work'
            $null = New-Item -ItemType Directory -Path $work -Force
            $message = $null
            try { $null = Invoke-SyntheticDraGroupMoveBatch -Module $script:Module -CsvPath $path -WorkPath $work }
            catch { $message = $_.Exception.Message }
            $message | Should Be 'EndTime cannot be earlier than StartTime.'
            Assert-MockCalled -ModuleName KNAT New-KNATOperation -Times 1 -Exactly -Scope It -ParameterFilter { $Status -eq 'Completed' }
            $operationRoot = Join-Path $work 'operations'
            $operation = @(Get-KNATOperation -OperationRoot $operationRoot)
            $operation.Count | Should Be 1
            $operation[0].Status | Should Be 'Interrupted'
            ($null -ne $operation[0].EndTime) | Should Be $true
            $operation[0].CompletedCount | Should Be 1
            $operation[0].SucceededCount | Should Be 1
            $rows = @(Get-KNATOperationResult -OperationId $operation[0].OperationId -OperationRoot $operationRoot)
            $rows.Count | Should Be 1
            $rows[0].Status | Should Be 'MovedAndVerified'
        }
    }

    It 'contains no certificate-bypass or automatic move retry path' {
        $invokeSource = Get-Content -LiteralPath (Join-Path $sourceRoot 'Source\KNAT\Public\DRA\Invoke-KNATDRAGroupMove.ps1') -Raw
        $privateSource = Get-Content -LiteralPath (Join-Path $sourceRoot 'Source\KNAT\Private\DRA\Invoke-KNATDRAGroupMoveCommand.ps1') -Raw
        $privateSource | Should Not Match 'IgnoreCertificateErrors'
        $invokeSource | Should Not Match 'RetryCount|ShouldRetry|Move-DRAGroup.+Move-DRAGroup'
        $invokeSource | Should Match 'SupportsShouldProcess'
        $invokeSource | Should Match "ConfirmImpact = 'High'"
    }
}
