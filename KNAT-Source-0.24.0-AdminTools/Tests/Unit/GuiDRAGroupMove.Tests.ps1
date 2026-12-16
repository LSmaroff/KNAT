#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
$corePath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'

# Takes the real group-move code out of the window controller through the PowerShell parser: the
# helper script blocks and the exact wiring statements that register each handler on its control.
function Get-KNATGuiDraHarnessText {
    param([Parameter(Mandatory)][string]$Path)
    $tokens = $null
    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$parseErrors)
    if (@($parseErrors).Count -gt 0) { throw "The window controller does not parse: $($parseErrors[0].Message)" }
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($name in @(
        '$state', '$failInput', '$prepareInput', '$draPlanMatchesPath', '$draPlanReadyForExecution',
        '$refreshDraGroupMoveControls', '$getDraGroupMoveJustification', '$invalidateDraGroupMoveValidation',
        '$applyDraValidationGeneration', '$getDraPlanErrorText'
    )) {
        $found = @($ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq $name
        }, $true))
        if ($found.Count -ne 1) { throw "Expected one assignment to $name in the window controller; found $($found.Count)." }
        $parts.Add($found[0].Extent.Text)
    }
    foreach ($wiring in @(
        '$controls.DRAGroupMovePathTextBox.Add_TextChanged', '$controls.DRAGroupMoveTicketTextBox.Add_TextChanged',
        '$controls.DRAGroupMoveReasonTextBox.Add_TextChanged', '$controls.DRAGroupMoveImportButton.Add_Click',
        '$controls.DRAGroupMoveOfflineValidateButton.Add_Click', '$controls.DRAGroupMoveOnlineValidateButton.Add_Click',
        '$controls.DRAGroupMoveWhatIfButton.Add_Click', '$controls.DRAGroupMoveExecuteButton.Add_Click'
    )) {
        $split = $wiring.LastIndexOf('.')
        $target = $wiring.Substring(0, $split)
        $member = $wiring.Substring($split + 1)
        $found = @($ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $node.Expression.Extent.Text -eq $target -and $node.Member.Extent.Text -eq $member
        }, $true))
        if ($found.Count -ne 1) { throw "Expected one $wiring wiring in the window controller; found $($found.Count)." }
        $parts.Add($found[0].Extent.Text)
    }
    return ($parts -join [Environment]::NewLine)
}

Describe 'KNAT GUI DRA group-move safeguards' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $script:GuiDraModule = Import-Module -Name $moduleManifest -Force -PassThru
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        $script:DraHarnessText = Get-KNATGuiDraHarnessText -Path $corePath

        # Runs one scenario in the module scope (strict mode) against real, never-shown WPF
        # controls and the real group-move handlers. $runAction only records a request; a test
        # finishes it with $completeRun. Nothing here contacts DRA, AD or the network: the only
        # work ever run is local plan import and validation, and preview or execution requests
        # are recorded, never run.
        $script:DraScenarioRunner = {
            param(
                [Parameter(Mandatory)][string]$HarnessText,
                [Parameter(Mandatory)][string]$ScenarioText,
                [Parameter(Mandatory)][hashtable]$Data
            )
            Set-StrictMode -Version Latest
            $controls = @{}
            foreach ($name in @('DRAGroupMovePathTextBox', 'DRAGroupMoveTicketTextBox', 'DRAGroupMoveReasonTextBox',
                    'DRAGroupMoveConfirmationTextBox', 'DRAGroupMoveOperationIdTextBox')) {
                $controls[$name] = New-Object Windows.Controls.TextBox
                $controls[$name].Name = $name
            }
            foreach ($name in @('DRAGroupMoveBrowseButton', 'DRAGroupMoveImportButton', 'DRAGroupMoveOfflineValidateButton',
                    'DRAGroupMoveOnlineValidateButton', 'DRAGroupMoveWhatIfButton', 'DRAGroupMoveExecuteButton',
                    'DRAGroupMoveRefreshOperationButton')) {
                $controls[$name] = New-Object Windows.Controls.Button
                $controls[$name].Name = $name
            }
            $controls['DRAGroupMoveStatusText'] = New-Object Windows.Controls.TextBlock
            $draEnabled = $true
            $draGroupMoveEnabled = $true
            $Configuration = [pscustomobject]@{
                DRA       = [pscustomobject]@{ enabled = $false; allowGroupMove = $false; restServer = ''; restPort = 0; hostServer = ''; hostPort = 0; timeoutSeconds = 30 }
                Targeting = [pscustomobject]@{ maximumTargets = 50; warningThreshold = 25 }
                Safety    = [pscustomobject]@{ requireTicket = $false; requireReason = $false }
            }
            $harness = @{
                Runs     = New-Object System.Collections.Generic.List[object]
                Status   = New-Object System.Collections.Generic.List[object]
                Rejected = New-Object System.Collections.Generic.List[object]
                Result   = $null
            }
            $writeStatus = {
                param([Parameter(Mandatory)][string]$Message, [string]$Tone = '', [AllowNull()][string]$Lead)
                $harness.Status.Add([pscustomobject]@{ Message = $Message; Tone = $Tone })
            }
            $rejectInput = {
                param([Parameter(Mandatory)][string]$ActionName, [Parameter(Mandatory)][string]$Message)
                $controlName = if ($null -eq $state.InvalidControl) { '' } else { [string]$state.InvalidControl.Name }
                $harness.Rejected.Add([pscustomobject]@{ ActionName = $ActionName; Message = $Message; Control = $controlName })
                $state.InvalidControl = $null
            }
            $runAction = {
                param(
                    [Parameter(Mandatory)][string]$ActionName,
                    [Parameter(Mandatory)][scriptblock]$Action,
                    [int]$DisplayLimit = 0,
                    [AllowNull()][hashtable]$Variables,
                    [AllowNull()][scriptblock]$OnComplete,
                    [AllowNull()][hashtable]$Context,
                    [switch]$NotCancellable
                )
                if ($state.ActionRunning) {
                    & $writeStatus "$($state.ActionName) is still running. Wait for it to finish or cancel it first."
                    return
                }
                $state.ActionRunning = $true
                $state.ActionName = $ActionName
                $harness.Runs.Add([pscustomobject]@{
                    ActionName = $ActionName; WorkText = $Action.ToString(); Variables = $Variables
                    OnComplete = $OnComplete; Context = $Context; NotCancellable = [bool]$NotCancellable
                })
            }
            # Finishes a recorded run as $completeAction does: the run is marked finished before
            # OnComplete. Without a given outcome the work runs through the worker entry point.
            $completeRun = {
                param([Parameter(Mandatory)][object]$Run, [AllowNull()][object]$Outcome)
                if ($null -eq $Outcome) {
                    $Outcome = Invoke-KNATGuiActionWork -ActionName $Run.ActionName -WorkText $Run.WorkText -Variables $Run.Variables
                }
                $state.ActionRunning = $false
                if ($null -ne $Run.OnComplete) { $null = & $Run.OnComplete $Outcome $Run.Context }
                return $Outcome
            }
            $click = {
                param([Parameter(Mandatory)][string]$Name)
                $controls[$Name].RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            }
            $buttonStates = {
                [pscustomobject]@{
                    Browse  = $controls.DRAGroupMoveBrowseButton.IsEnabled
                    Import  = $controls.DRAGroupMoveImportButton.IsEnabled
                    Offline = $controls.DRAGroupMoveOfflineValidateButton.IsEnabled
                    Online  = $controls.DRAGroupMoveOnlineValidateButton.IsEnabled
                    WhatIf  = $controls.DRAGroupMoveWhatIfButton.IsEnabled
                    Execute = $controls.DRAGroupMoveExecuteButton.IsEnabled
                    Refresh = $controls.DRAGroupMoveRefreshOperationButton.IsEnabled
                }
            }
            $lastStatus = {
                if ($harness.Status.Count -eq 0) { return '' }
                return [string]$harness.Status[$harness.Status.Count - 1].Message
            }
            # A ready online-validated plan, as a successful online validation returns it, built
            # from the real offline validation of the imported rows.
            $newReadyPlan = {
                param([Parameter(Mandatory)][object]$Plan, [Parameter(Mandatory)][string]$Ticket, [Parameter(Mandatory)][string]$Reason)
                $validated = Test-KNATDRAGroupMovePlan -Plan $Plan -Ticket $Ticket -Reason $Reason -Configuration $Configuration
                $validated.ValidationMode = 'Online'
                $validated.ReadyForExecution = $true
                return $validated
            }
            $null = . ([scriptblock]::Create($HarnessText))
            $null = . ([scriptblock]::Create($ScenarioText))
            return $harness.Result
        }

        $script:WriteDraPlan = {
            param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string[]]$Groups)
            $path = Join-Path -Path $TestDrive -ChildPath $Name
            $lines = @('distinguishedName,TargetContainer,Ticket,Reason')
            foreach ($group in $Groups) { $lines += ('"CN={0},OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CSV-1,"CSV reason"' -f $group) }
            Set-Content -LiteralPath $path -Value $lines -Encoding ASCII
            return $path
        }
    }
    AfterAll { Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue }

    It 'ships the DRA workspace parked with all group-move controls present' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $manager = New-Object System.Xml.XmlNamespaceManager $xaml.NameTable
        $manager.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
        foreach ($name in @(
            'DRAWorkspaceTabItem','DRAGroupMoveStatusText','DRAGroupMovePathTextBox',
            'DRAGroupMoveBrowseButton','DRAGroupMoveImportButton','DRAGroupMoveOfflineValidateButton',
            'DRAGroupMoveOnlineValidateButton','DRAGroupMoveTicketTextBox','DRAGroupMoveReasonTextBox',
            'DRAGroupMoveConfirmationTextBox','DRAGroupMoveWhatIfButton','DRAGroupMoveExecuteButton',
            'DRAGroupMoveOperationIdTextBox','DRAGroupMoveRefreshOperationButton'
        )) {
            ($null -ne $xaml.SelectSingleNode("//*[@x:Name='$name']", $manager)) | Should Be $true
        }
        $tab = $xaml.SelectSingleNode("//*[@x:Name='DRAWorkspaceTabItem']", $manager)
        [string]$tab.IsEnabled | Should Be 'False'
    }

    It 'creates plan-specific case-sensitive execution confirmation text' {
        $state = & $script:GuiDraModule {
            $plan = [pscustomobject]@{
                PlanId=[guid]'12345678-1234-1234-1234-1234567890ab'
                Items=@(
                    [pscustomobject]@{EligibleForExecution=$true},
                    [pscustomobject]@{EligibleForExecution=$true}
                )
            }
            [pscustomobject]@{
                Phrase=Get-KNATGuiDRAGroupMoveConfirmationText -Plan $plan
                Exact=Test-KNATGuiDRAGroupMoveConfirmation -Plan $plan -ConfirmationText 'MOVE 2 GROUPS 12345678'
                WrongCase=Test-KNATGuiDRAGroupMoveConfirmation -Plan $plan -ConfirmationText 'move 2 groups 12345678'
            }
        }
        $state.Phrase | Should Be 'MOVE 2 GROUPS 12345678'
        $state.Exact | Should Be $true
        $state.WrongCase | Should Be $false
    }

    It 'normalizes imported and validated plans into explicit preview statuses' {
        $rows = @(& $script:GuiDraModule {
            $plan = [pscustomobject]@{
                PlanId=[guid]'12345678-1234-1234-1234-1234567890ab'
                Items=@(
                    [pscustomobject]@{RowNumber=1;IsValid=$true;IsNoOp=$false;OnlineValidated=$false;EligibleForExecution=$true;DistinguishedName='CN=One,OU=A,DC=example,DC=mil';TargetContainer='OU=B,DC=example,DC=mil';Domain='example.mil';ExpectedDistinguishedName='CN=One,OU=B,DC=example,DC=mil';Ticket='T1';Reason='R1';ValidationErrors=@();ValidationWarnings=@()},
                    [pscustomobject]@{RowNumber=2;IsValid=$false;IsNoOp=$false;OnlineValidated=$false;EligibleForExecution=$false;DistinguishedName='bad';TargetContainer='bad';Domain='';ExpectedDistinguishedName='';Ticket='';Reason='';ValidationErrors=@('Invalid DN');ValidationWarnings=@()},
                    [pscustomobject]@{RowNumber=3;IsValid=$true;IsNoOp=$true;OnlineValidated=$false;EligibleForExecution=$false;DistinguishedName='CN=Three,OU=B,DC=example,DC=mil';TargetContainer='OU=B,DC=example,DC=mil';Domain='example.mil';ExpectedDistinguishedName='CN=Three,OU=B,DC=example,DC=mil';Ticket='T3';Reason='R3';ValidationErrors=@();ValidationWarnings=@('No move required')}
                )
            }
            ConvertTo-KNATGuiDRAGroupMovePlanRow -Plan $plan
        })
        $rows.Count | Should Be 3
        $rows[0].Status | Should Be 'OfflineValid'
        $rows[1].Status | Should Be 'Invalid'
        $rows[1].ValidationErrors | Should Match 'Invalid DN'
        $rows[2].Status | Should Be 'NoOp'
    }

    It 'marks online rows OnlineValidated only when DRA resolved both the group and the target' {
        $rows = @(& $script:GuiDraModule {
            Set-StrictMode -Version Latest
            $base = @{ IsValid = $true; IsNoOp = $false; OnlineValidated = $true; EligibleForExecution = $true; DistinguishedName = 'CN=One,OU=A,DC=example,DC=mil'
                TargetContainer = 'OU=B,DC=example,DC=mil'; Domain = 'example.mil'; ExpectedDistinguishedName = 'CN=One,OU=B,DC=example,DC=mil'
                Ticket = 'T1'; Reason = 'R1'; ValidationErrors = @(); ValidationWarnings = @() }
            $resolved = $base.Clone(); $resolved.RowNumber = 1; $resolved.SourceResolved = $true; $resolved.TargetResolved = $true
            $skipped = $base.Clone(); $skipped.RowNumber = 2; $skipped.SourceResolved = $false; $skipped.TargetResolved = $false
            $half = $base.Clone(); $half.RowNumber = 3; $half.SourceResolved = $true; $half.TargetResolved = $false
            $unknown = $base.Clone(); $unknown.RowNumber = 4
            $plan = [pscustomobject]@{
                PlanId = [guid]'12345678-1234-1234-1234-1234567890ab'
                Items  = @([pscustomobject]$resolved, [pscustomobject]$skipped, [pscustomobject]$half, [pscustomobject]$unknown)
            }
            ConvertTo-KNATGuiDRAGroupMovePlanRow -Plan $plan
        })
        $rows.Count | Should Be 4
        $rows[0].Status | Should Be 'OnlineValidated'
        $rows[1].Status | Should Be 'NotResolved'
        $rows[2].Status | Should Be 'NotResolved'
        $rows[3].Status | Should Be 'NotResolved'
    }

    It 'wires guarded planning validation execution and operation refresh without weakening controls' {
        $source = [IO.File]::ReadAllText($corePath)
        foreach ($name in @(
            'Import-KNATDRAGroupMovePlan','Test-KNATDRAGroupMovePlan','Invoke-KNATDRAGroupMove',
            'Get-KNATOperation','Get-KNATOperationProgress','Get-KNATOperationResult',
            'Test-KNATGuiDRAGroupMoveConfirmation','DRA.allowGroupMove','DRAGroupMoveInputsDirty',
            'Add_TextChanged','-WhatIf','-Confirm:$false'
        )) { $source.Contains($name) | Should Be $true }
        $source.Contains('IgnoreCertificateErrors') | Should Be $false
        $source.Contains('Move-DRAGroup -') | Should Be $false
        $source.Contains('automatically roll back') | Should Be $true
    }

    It 'names the stop-after-unknown rule and NotSubmitted rows after an execution attempt and keeps execution not cancellable' {
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($corePath, [ref]$tokens, [ref]$parseErrors)
        $wiring = @($ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $node.Expression.Extent.Text -eq '$controls.DRAGroupMoveExecuteButton' -and $node.Member.Extent.Text -eq 'Add_Click'
        }, $true))
        $wiring.Count | Should Be 1
        $handler = $wiring[0].Arguments[0].Extent.Text
        $handler.Contains("'Execution attempt completed. Review every per-row status. MovedVerificationFailed and SubmissionFailedOrUnknown require operator investigation. After a SubmissionFailedOrUnknown row KNAT submits no further rows and records them as NotSubmitted. KNAT performs no automatic retry or rollback.'") | Should Be $true
        $handler.Contains('-NotCancellable') | Should Be $true
    }

    It 'shows a skipped incomplete final result line in the notice when the group-move operation is refreshed' {
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($corePath, [ref]$tokens, [ref]$parseErrors)
        $wiring = @($ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $node.Expression.Extent.Text -eq '$controls.DRAGroupMoveRefreshOperationButton' -and $node.Member.Extent.Text -eq 'Add_Click'
        }, $true))
        $wiring.Count | Should Be 1
        $runCalls = @($wiring[0].Arguments[0].FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.CommandAst] -and $node.CommandElements[0].Extent.Text -eq '$runAction'
        }, $true))
        $runCalls.Count | Should Be 1
        $bodyText = $runCalls[0].CommandElements[2].Extent.Text
        $bodyText = $bodyText.Substring(1, $bodyText.Length - 2)

        # The operation root is a TestDrive folder; the results file ends with a partial record.
        $operationId = [guid]'6f1d2c3b-4a5e-4f60-8a7b-9c0d1e2f3a4b'
        $operationDirectory = Join-Path -Path $TestDrive -ChildPath ('dra-refresh-ops\{0}' -f $operationId.ToString('D'))
        $null = New-Item -ItemType Directory -Path $operationDirectory -Force
        [IO.File]::WriteAllText((Join-Path -Path $operationDirectory -ChildPath 'results.jsonl'), '{"Target":"Partial')
        Mock Get-KNATOperationRoot -ModuleName KNAT { Join-Path -Path $TestDrive -ChildPath 'dra-refresh-ops' }
        Mock Get-KNATOperation -ModuleName KNAT { [pscustomobject]@{ OperationId = $OperationId; Status = 'Completed' } }

        $run = & $script:GuiDraModule {
            param($WorkText, $Id)
            Set-StrictMode -Version Latest
            # The warning stream is merged into the output, so a warning that reached the worker's
            # Warning stream would show up here as a WarningRecord.
            $streamed = @(Invoke-KNATGuiActionWork -ActionName 'Refresh DRA Group-Move Operation' -WorkText $WorkText `
                -Variables @{ operationId = $Id } 3>&1)
            [pscustomobject]@{
                Outcome      = @($streamed | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] })[0]
                EscapedCount = @($streamed | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }).Count
            }
        } $bodyText $operationId
        $outcome = $run.Outcome

        $outcome.Status | Should Be 'Completed'
        @($outcome.Results).Count | Should Be 1
        $outcome.Notice | Should Match 'Skipped an incomplete final target-result record at line 1'
        $run.EscapedCount | Should Be 0
        Assert-MockCalled Get-KNATOperationRoot -ModuleName KNAT -Scope It
    }

    Context 'Group-move handlers' {
        It 'binds the plan to the path it was imported from, so a changed path needs a new import' {
            $oldPath = & $script:WriteDraPlan -Name 'bind-old.csv' -Groups @('Old A', 'Old B')
            $newPath = & $script:WriteDraPlan -Name 'bind-new.csv' -Groups @('New Z')
            $scenario = {
                $controls.DRAGroupMovePathTextBox.Text = $Data.OldPath
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-1'
                $controls.DRAGroupMoveReasonTextBox.Text = 'Approved realignment'
                & $click 'DRAGroupMoveImportButton'
                $null = & $completeRun $harness.Runs[0]
                & $click 'DRAGroupMoveOnlineValidateButton'
                $readyPlan = & $newReadyPlan $state.DRAGroupMoveImportedPlan 'CHG-1' 'Approved realignment'
                $null = & $completeRun $harness.Runs[1] ([pscustomobject]@{ Status = 'Completed'; Payload = @{ Plan = $readyPlan } })
                $ready = & $buttonStates
                $readyStatus = $controls.DRAGroupMoveStatusText.Text

                $controls.DRAGroupMovePathTextBox.Text = $Data.NewPath
                $changed = & $buttonStates
                $runsBefore = $harness.Runs.Count
                & $click 'DRAGroupMoveOnlineValidateButton'
                $onlineRefusal = & $lastStatus
                & $click 'DRAGroupMoveOfflineValidateButton'
                $offlineRefusal = & $lastStatus
                # Before 0.21.1 a validation of the old plan cleared the dirty flag here.
                $state.DRAGroupMoveInputsDirty = $false
                & $refreshDraGroupMoveControls
                $forced = & $buttonStates
                & $click 'DRAGroupMoveWhatIfButton'
                $whatIfRefusal = & $lastStatus
                & $click 'DRAGroupMoveExecuteButton'
                $executeRefusal = & $lastStatus
                $refusedRuns = $harness.Runs.Count - $runsBefore

                & $click 'DRAGroupMoveImportButton'
                $null = & $completeRun $harness.Runs[$harness.Runs.Count - 1]
                $harness.Result = [pscustomobject]@{
                    Ready = $ready; ReadyStatus = $readyStatus; Changed = $changed; Forced = $forced
                    OnlineRefusal = $onlineRefusal; OfflineRefusal = $offlineRefusal
                    WhatIfRefusal = $whatIfRefusal; ExecuteRefusal = $executeRefusal; RefusedRuns = $refusedRuns
                    Reimported = & $buttonStates; BoundPath = $state.DRAGroupMovePlanPathText
                    ReimportedSource = [string]$state.DRAGroupMoveImportedPlan.SourcePath
                }
            }
            $result = & $script:GuiDraModule $script:DraScenarioRunner $script:DraHarnessText $scenario.ToString() @{ OldPath = $oldPath; NewPath = $newPath }

            $result.Ready.WhatIf | Should Be $true
            $result.Ready.Execute | Should Be $true
            $result.ReadyStatus | Should Match 'type exactly: MOVE 2 GROUPS '
            $result.Changed.Import | Should Be $true
            $result.Changed.Offline | Should Be $false
            $result.Changed.Online | Should Be $false
            $result.Changed.WhatIf | Should Be $false
            $result.Changed.Execute | Should Be $false
            $result.OnlineRefusal | Should Be 'Import the DRA group-move plan shown in the path box first.'
            $result.OfflineRefusal | Should Be 'Import the DRA group-move plan shown in the path box first.'
            $result.Forced.WhatIf | Should Be $false
            $result.Forced.Execute | Should Be $false
            $result.WhatIfRefusal | Should Be 'A current online-validated plan with unchanged path, ticket, and reason is required.'
            $result.ExecuteRefusal | Should Be 'A current online-validated plan with unchanged path, ticket, and reason is required.'
            $result.RefusedRuns | Should Be 0
            $result.BoundPath | Should BeExactly $newPath
            $result.ReimportedSource | Should Match 'bind-new\.csv$'
            $result.Reimported.Offline | Should Be $true
            $result.Reimported.Online | Should Be $true
            $result.Reimported.WhatIf | Should Be $false
        }

        It 'drops a plan whose path changed while it was importing or validating' {
            $oldPath = & $script:WriteDraPlan -Name 'race-old.csv' -Groups @('Old A')
            $newPath = & $script:WriteDraPlan -Name 'race-new.csv' -Groups @('New Z')
            $scenario = {
                $controls.DRAGroupMovePathTextBox.Text = $Data.OldPath
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-1'
                $controls.DRAGroupMoveReasonTextBox.Text = 'Approved realignment'
                & $click 'DRAGroupMoveImportButton'
                $controls.DRAGroupMovePathTextBox.Text = $Data.NewPath
                $null = & $completeRun $harness.Runs[0]
                $duringImport = [pscustomobject]@{
                    HasPlan = ($null -ne $state.DRAGroupMovePlan); Status = $controls.DRAGroupMoveStatusText.Text; Buttons = & $buttonStates
                }

                & $click 'DRAGroupMoveImportButton'
                $null = & $completeRun $harness.Runs[1]
                & $click 'DRAGroupMoveOnlineValidateButton'
                $controls.DRAGroupMovePathTextBox.Text = $Data.OldPath
                $readyPlan = & $newReadyPlan $state.DRAGroupMoveImportedPlan 'CHG-1' 'Approved realignment'
                $null = & $completeRun $harness.Runs[2] ([pscustomobject]@{ Status = 'Completed'; Payload = @{ Plan = $readyPlan } })
                $duringValidation = [pscustomobject]@{
                    Status = $controls.DRAGroupMoveStatusText.Text; Buttons = & $buttonStates; Dirty = $state.DRAGroupMoveInputsDirty
                }

                $controls.DRAGroupMovePathTextBox.Text = $Data.NewPath
                $pathRestored = & $buttonStates
                & $click 'DRAGroupMoveOnlineValidateButton'
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-2'
                $readyPlan = & $newReadyPlan $state.DRAGroupMoveImportedPlan 'CHG-1' 'Approved realignment'
                $null = & $completeRun $harness.Runs[3] ([pscustomobject]@{ Status = 'Completed'; Payload = @{ Plan = $readyPlan } })
                $ticketDuringValidation = [pscustomobject]@{
                    Status = $controls.DRAGroupMoveStatusText.Text; Buttons = & $buttonStates; Dirty = $state.DRAGroupMoveInputsDirty
                }

                & $click 'DRAGroupMoveOnlineValidateButton'
                $readyPlan = & $newReadyPlan $state.DRAGroupMoveImportedPlan 'CHG-2' 'Approved realignment'
                $null = & $completeRun $harness.Runs[4] ([pscustomobject]@{ Status = 'Completed'; Payload = @{ Plan = $readyPlan } })
                $harness.Result = [pscustomobject]@{
                    DuringImport = $duringImport; DuringValidation = $duringValidation; PathRestored = $pathRestored
                    TicketDuringValidation = $ticketDuringValidation
                    Revalidated = [pscustomobject]@{ Buttons = & $buttonStates; Dirty = $state.DRAGroupMoveInputsDirty }
                    Runs = $harness.Runs.Count
                }
            }
            $result = & $script:GuiDraModule $script:DraScenarioRunner $script:DraHarnessText $scenario.ToString() @{ OldPath = $oldPath; NewPath = $newPath }

            $result.DuringImport.HasPlan | Should Be $false
            $result.DuringImport.Status | Should Be 'The plan path changed while the plan was importing. Select Import again.'
            $result.DuringImport.Buttons.Online | Should Be $false
            $result.DuringValidation.Status | Should Be 'The plan path changed while the action was running. Select Import to re-import the plan.'
            $result.DuringValidation.Dirty | Should Be $true
            $result.DuringValidation.Buttons.Online | Should Be $false
            $result.DuringValidation.Buttons.WhatIf | Should Be $false
            $result.DuringValidation.Buttons.Execute | Should Be $false
            $result.PathRestored.Online | Should Be $true
            $result.PathRestored.WhatIf | Should Be $false
            $result.TicketDuringValidation.Status | Should Be 'The plan path, ticket, or reason changed while validation was running. Re-run validation before preview or execution.'
            $result.TicketDuringValidation.Dirty | Should Be $true
            $result.TicketDuringValidation.Buttons.Online | Should Be $true
            $result.TicketDuringValidation.Buttons.WhatIf | Should Be $false
            $result.Revalidated.Dirty | Should Be $false
            $result.Revalidated.Buttons.WhatIf | Should Be $true
            $result.Revalidated.Buttons.Execute | Should Be $true
            $result.Runs | Should Be 5
        }

        It 'requires a ticket and a reason and always validates the imported plan' {
            $planPath = & $script:WriteDraPlan -Name 'justify.csv' -Groups @('Group A', 'Group B')
            $scenario = {
                $controls.DRAGroupMovePathTextBox.Text = $Data.PlanPath
                & $click 'DRAGroupMoveImportButton'
                $null = & $completeRun $harness.Runs[0]
                & $click 'DRAGroupMoveOnlineValidateButton'
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-1'
                & $click 'DRAGroupMoveOfflineValidateButton'
                $controls.DRAGroupMoveReasonTextBox.Text = '  Approved realignment  '
                & $click 'DRAGroupMoveOfflineValidateButton'
                $firstRun = $harness.Runs[1]
                $firstUsesImported = [object]::ReferenceEquals($firstRun.Variables.plan, $state.DRAGroupMoveImportedPlan)
                $null = & $completeRun $firstRun
                $firstTickets = @($state.DRAGroupMovePlan.Items | ForEach-Object { [string]$_.Ticket }) -join ','
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-2'
                & $click 'DRAGroupMoveOfflineValidateButton'
                $secondRun = $harness.Runs[2]
                $secondUsesImported = [object]::ReferenceEquals($secondRun.Variables.plan, $state.DRAGroupMoveImportedPlan)
                $secondNotValidated = -not [object]::ReferenceEquals($secondRun.Variables.plan, $state.DRAGroupMovePlan)
                $null = & $completeRun $secondRun
                $harness.Result = [pscustomobject]@{
                    Rejected = @($harness.Rejected | ForEach-Object { '{0}|{1}|{2}' -f $_.ActionName, $_.Message, $_.Control })
                    Runs = $harness.Runs.Count
                    FirstTicket = [string]$firstRun.Variables.ticket; FirstReason = [string]$firstRun.Variables.reason
                    FirstUsesImported = $firstUsesImported; FirstTickets = $firstTickets
                    SecondUsesImported = $secondUsesImported; SecondNotValidated = $secondNotValidated
                    SecondTickets = @($state.DRAGroupMovePlan.Items | ForEach-Object { [string]$_.Ticket }) -join ','
                    SecondReasons = @($state.DRAGroupMovePlan.Items | ForEach-Object { [string]$_.Reason }) -join ','
                    ImportedTickets = @($state.DRAGroupMoveImportedPlan.Items | ForEach-Object { [string]$_.Ticket }) -join ','
                }
            }
            $result = & $script:GuiDraModule $script:DraScenarioRunner $script:DraHarnessText $scenario.ToString() @{ PlanPath = $planPath }

            @($result.Rejected).Count | Should Be 2
            $result.Rejected[0] | Should Be 'Validate DRA Group-Move Plan Online|Enter the change ticket for this group-move plan.|DRAGroupMoveTicketTextBox'
            $result.Rejected[1] | Should Be 'Validate DRA Group-Move Plan Offline|Enter the reason for this group-move plan.|DRAGroupMoveReasonTextBox'
            $result.Runs | Should Be 3
            $result.FirstTicket | Should BeExactly 'CHG-1'
            $result.FirstReason | Should BeExactly 'Approved realignment'
            $result.FirstUsesImported | Should Be $true
            $result.FirstTickets | Should Be 'CHG-1,CHG-1'
            $result.SecondUsesImported | Should Be $true
            $result.SecondNotValidated | Should Be $true
            $result.SecondTickets | Should Be 'CHG-2,CHG-2'
            $result.SecondReasons | Should Be 'Approved realignment,Approved realignment'
            $result.ImportedTickets | Should Be 'CSV-1,CSV-1'
        }

        It 'allows preview only when every move carries a ticket and a reason' {
            $planPath = & $script:WriteDraPlan -Name 'preview.csv' -Groups @('Group A', 'Group B')
            $scenario = {
                $controls.DRAGroupMovePathTextBox.Text = $Data.PlanPath
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-1'
                $controls.DRAGroupMoveReasonTextBox.Text = 'Approved realignment'
                & $click 'DRAGroupMoveImportButton'
                $null = & $completeRun $harness.Runs[0]
                & $click 'DRAGroupMoveOnlineValidateButton'
                $unjustified = & $newReadyPlan $state.DRAGroupMoveImportedPlan 'CHG-1' 'Approved realignment'
                $unjustified.Items[1].Ticket = ''
                $null = & $completeRun $harness.Runs[1] ([pscustomobject]@{ Status = 'Completed'; Payload = @{ Plan = $unjustified } })
                $blocked = & $buttonStates
                & $click 'DRAGroupMoveWhatIfButton'
                $blockedStatus = & $lastStatus
                $runsAfterBlocked = $harness.Runs.Count

                & $click 'DRAGroupMoveOnlineValidateButton'
                $justified = & $newReadyPlan $state.DRAGroupMoveImportedPlan 'CHG-1' 'Approved realignment'
                $null = & $completeRun $harness.Runs[2] ([pscustomobject]@{ Status = 'Completed'; Payload = @{ Plan = $justified } })
                $allowed = & $buttonStates
                & $click 'DRAGroupMoveWhatIfButton'
                $preview = $harness.Runs[$harness.Runs.Count - 1]
                $harness.Result = [pscustomobject]@{
                    Blocked = $blocked; BlockedStatus = $blockedStatus; RunsAfterBlocked = $runsAfterBlocked; Allowed = $allowed
                    PreviewName = $preview.ActionName; PreviewNotCancellable = $preview.NotCancellable
                    PreviewUsesValidated = [object]::ReferenceEquals($preview.Variables.plan, $state.DRAGroupMovePlan)
                }
            }
            $result = & $script:GuiDraModule $script:DraScenarioRunner $script:DraHarnessText $scenario.ToString() @{ PlanPath = $planPath }

            $result.Blocked.WhatIf | Should Be $false
            $result.Blocked.Execute | Should Be $false
            $result.BlockedStatus | Should Be 'A current online-validated plan with unchanged path, ticket, and reason is required.'
            $result.RunsAfterBlocked | Should Be 2
            $result.Allowed.WhatIf | Should Be $true
            $result.Allowed.Execute | Should Be $true
            $result.PreviewName | Should Be 'Preview DRA Group Moves (-WhatIf)'
            $result.PreviewNotCancellable | Should Be $true
            $result.PreviewUsesValidated | Should Be $true
        }

        It 'turns Execute off and clears the phrase once a batch is submitted, even if OnComplete never runs' {
            $planPath = & $script:WriteDraPlan -Name 'execute-once.csv' -Groups @('Group A', 'Group B')
            # The final warning prompt is answered Yes by a recording stand-in instead of a modal dialog.
            $dialogCall = '[Windows.MessageBox]::Show('
            ([regex]::Matches($script:DraHarnessText, [regex]::Escape($dialogCall))).Count | Should Be 1
            $harnessText = $script:DraHarnessText.Replace($dialogCall, '$confirmDialog.Show(')
            $scenario = {
                $window = $null
                $harness.Dialogs = New-Object System.Collections.Generic.List[string]
                $confirmDialog = New-Object psobject
                $confirmDialog | Add-Member -MemberType ScriptMethod -Name Show -Value {
                    param($Owner, $Text, $Caption, $Buttons, $Image)
                    $harness.Dialogs.Add([string]$Caption)
                    return [Windows.MessageBoxResult]::Yes
                }
                $prepareReadyPlan = {
                    & $click 'DRAGroupMoveImportButton'
                    $null = & $completeRun $harness.Runs[$harness.Runs.Count - 1]
                    & $click 'DRAGroupMoveOnlineValidateButton'
                    $readyPlan = & $newReadyPlan $state.DRAGroupMoveImportedPlan 'CHG-1' 'Approved realignment'
                    $null = & $completeRun $harness.Runs[$harness.Runs.Count - 1] ([pscustomobject]@{ Status = 'Completed'; Payload = @{ Plan = $readyPlan } })
                    $controls.DRAGroupMoveConfirmationTextBox.Text = Get-KNATGuiDRAGroupMoveConfirmationText -Plan $state.DRAGroupMovePlan
                }
                $controls.DRAGroupMovePathTextBox.Text = $Data.PlanPath
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-1'
                $controls.DRAGroupMoveReasonTextBox.Text = 'Approved realignment'
                & $prepareReadyPlan
                $ready = & $buttonStates
                & $click 'DRAGroupMoveExecuteButton'
                $executeRun = $harness.Runs[$harness.Runs.Count - 1]
                $submitted = [pscustomobject]@{
                    Runs = $harness.Runs.Count; Name = $executeRun.ActionName; Executed = [bool]$state.DRAGroupMoveExecuted
                    Phrase = $controls.DRAGroupMoveConfirmationTextBox.Text; Dialogs = $harness.Dialogs.Count
                }

                # The batch run ends without its OnComplete; leaving the busy state refreshes the buttons.
                $state.ActionRunning = $false
                & $refreshDraGroupMoveControls
                $afterLost = & $buttonStates
                $controls.DRAGroupMoveConfirmationTextBox.Text = Get-KNATGuiDRAGroupMoveConfirmationText -Plan $state.DRAGroupMovePlan
                & $click 'DRAGroupMoveExecuteButton'
                $secondClick = [pscustomobject]@{ Runs = $harness.Runs.Count; Status = & $lastStatus; Dialogs = $harness.Dialogs.Count }

                # A new import and online validation allow a later execution as before.
                & $prepareReadyPlan
                $reimported = & $buttonStates
                & $click 'DRAGroupMoveExecuteButton'
                $retryRun = $harness.Runs[$harness.Runs.Count - 1]
                $retryName = $retryRun.ActionName
                $null = & $completeRun $retryRun ([pscustomobject]@{ ActionName = $retryName; Status = 'Failed'; ErrorMessage = 'Synthetic failure.' })
                $harness.Result = [pscustomobject]@{
                    Ready = $ready; Submitted = $submitted; AfterLost = $afterLost; SecondClick = $secondClick
                    Reimported = $reimported; RetryName = $retryName; AfterFailed = & $buttonStates
                    FailedStatus = $controls.DRAGroupMoveStatusText.Text
                }
            }
            $result = & $script:GuiDraModule $script:DraScenarioRunner $harnessText $scenario.ToString() @{ PlanPath = $planPath }

            $result.Ready.Execute | Should Be $true
            $result.Submitted.Name | Should Be 'Execute DRA Group Moves'
            $result.Submitted.Runs | Should Be 3
            $result.Submitted.Dialogs | Should Be 1
            $result.Submitted.Executed | Should Be $true
            $result.Submitted.Phrase | Should BeExactly ''
            $result.AfterLost.Execute | Should Be $false
            $result.AfterLost.WhatIf | Should Be $false
            $result.AfterLost.Import | Should Be $true
            $result.SecondClick.Runs | Should Be 3
            $result.SecondClick.Dialogs | Should Be 1
            $result.SecondClick.Status | Should BeExactly 'This plan was already submitted for execution. Import and validate the plan again before another execution.'
            $result.Reimported.WhatIf | Should Be $true
            $result.Reimported.Execute | Should Be $true
            $result.RetryName | Should Be 'Execute DRA Group Moves'
            $result.AfterFailed.Execute | Should Be $false
            $result.FailedStatus | Should Match 'Import and validate the plan again before another execution\.$'
        }

        It 'keeps the plan, the operation ID and disabled buttons while another action runs' {
            $planPath = & $script:WriteDraPlan -Name 'busy.csv' -Groups @('Group A')
            $scenario = {
                $controls.DRAGroupMovePathTextBox.Text = $Data.PlanPath
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-1'
                $controls.DRAGroupMoveReasonTextBox.Text = 'Approved realignment'
                & $click 'DRAGroupMoveImportButton'
                $null = & $completeRun $harness.Runs[0]
                $state.DRAGroupMoveOperationId = [guid]'11111111-2222-3333-4444-555555555555'
                $controls.DRAGroupMoveOperationIdTextBox.Text = $state.DRAGroupMoveOperationId.ToString('D')
                & $refreshDraGroupMoveControls
                $idleBefore = & $buttonStates

                $state.ActionRunning = $true
                $state.ActionName = 'Directory Report'
                & $refreshDraGroupMoveControls
                $busy = & $buttonStates
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-9'
                $busyAfterEdit = & $buttonStates
                $plan = $state.DRAGroupMovePlan
                & $click 'DRAGroupMoveImportButton'
                $afterImportClick = [pscustomobject]@{
                    PlanKept = [object]::ReferenceEquals($plan, $state.DRAGroupMovePlan)
                    OperationId = [string]$state.DRAGroupMoveOperationId
                    OperationBox = $controls.DRAGroupMoveOperationIdTextBox.Text
                    Status = & $lastStatus; Runs = $harness.Runs.Count; Rejected = $harness.Rejected.Count
                }
                $state.ActionRunning = $false
                & $refreshDraGroupMoveControls
                $harness.Result = [pscustomobject]@{
                    IdleBefore = $idleBefore; Busy = $busy; BusyAfterEdit = $busyAfterEdit
                    AfterImportClick = $afterImportClick; IdleAfter = & $buttonStates
                }
            }
            $result = & $script:GuiDraModule $script:DraScenarioRunner $script:DraHarnessText $scenario.ToString() @{ PlanPath = $planPath }

            foreach ($name in @('Browse', 'Import', 'Offline', 'Online', 'Refresh')) {
                $result.IdleBefore.$name | Should Be $true
                $result.IdleAfter.$name | Should Be $true
            }
            foreach ($name in @('Browse', 'Import', 'Offline', 'Online', 'WhatIf', 'Execute', 'Refresh')) {
                $result.Busy.$name | Should Be $false
                $result.BusyAfterEdit.$name | Should Be $false
            }
            $result.IdleAfter.WhatIf | Should Be $false
            $result.AfterImportClick.PlanKept | Should Be $true
            $result.AfterImportClick.OperationId | Should Be '11111111-2222-3333-4444-555555555555'
            $result.AfterImportClick.OperationBox | Should Be '11111111-2222-3333-4444-555555555555'
            $result.AfterImportClick.Status | Should Be 'Directory Report is still running. Wait for it to finish or cancel it first.'
            $result.AfterImportClick.Runs | Should Be 1
            $result.AfterImportClick.Rejected | Should Be 0
        }

        It 'refuses Browse while an action runs before it opens the file dialog' {
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($corePath, [ref]$tokens, [ref]$parseErrors)
            $wiring = @($ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                $node.Expression.Extent.Text -eq '$controls.DRAGroupMoveBrowseButton' -and $node.Member.Extent.Text -eq 'Add_Click'
            }, $true))
            $wiring.Count | Should Be 1
            $first = $wiring[0].Arguments[0].ScriptBlock.EndBlock.Statements[0]
            ($first -is [System.Management.Automation.Language.IfStatementAst]) | Should Be $true
            $first.Clauses[0].Item1.Extent.Text | Should Be '$state.ActionRunning'
            $first.Clauses[0].Item2.Extent.Text | Should Match '\breturn\b'
            $handler = $wiring[0].Arguments[0]
            $dialogIndex = $handler.Extent.Text.IndexOf('OpenFileDialog')
            $dialogIndex | Should BeGreaterThan -1
            ($handler.Extent.StartOffset + $dialogIndex) | Should BeGreaterThan $first.Extent.EndOffset
        }
    }

    Context 'Plan-level validation reasons' {
        Mock -ModuleName KNAT Get-KNATDRAProvider { [pscustomobject]@{ Ready = $false; Reason = 'Synthetic provider is not ready.' } }
        Mock -ModuleName KNAT Get-KNATDRACommand { throw 'Synthetic move command is missing.' }
        Mock -ModuleName KNAT Get-KNATDRAObject { throw 'No DRA lookup may run in this test.' }

        It 'shows why online validation did not authorize execution and marks unresolved rows' {
            $planPath = & $script:WriteDraPlan -Name 'reasons.csv' -Groups @('Group A', 'Group B')
            $scenario = {
                $Configuration.DRA.enabled = $true
                $Configuration.DRA.allowGroupMove = $true
                $controls.DRAGroupMovePathTextBox.Text = $Data.PlanPath
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-1'
                $controls.DRAGroupMoveReasonTextBox.Text = 'Approved realignment'
                & $click 'DRAGroupMoveImportButton'
                $null = & $completeRun $harness.Runs[0]
                & $click 'DRAGroupMoveOnlineValidateButton'
                $outcome = & $completeRun $harness.Runs[1]
                $harness.Result = [pscustomobject]@{
                    OutcomeStatus = $outcome.Status
                    RowStatuses = @($outcome.RawResults | ForEach-Object { [string]$_.Status }) -join ','
                    StatusText = $controls.DRAGroupMoveStatusText.Text
                    Tone = [string]$harness.Status[$harness.Status.Count - 1].Tone
                    Ready = [bool]$state.DRAGroupMovePlan.ReadyForExecution
                    Buttons = & $buttonStates
                }
            }
            $result = & $script:GuiDraModule $script:DraScenarioRunner $script:DraHarnessText $scenario.ToString() @{ PlanPath = $planPath }

            $result.OutcomeStatus | Should Be 'Completed'
            $result.Ready | Should Be $false
            $result.RowStatuses | Should Be 'NotResolved,NotResolved'
            $result.StatusText | Should BeExactly 'Online validation did not authorize execution. Invalid rows: 0. Plan-level reasons: DRA read provider is not ready. Synthetic provider is not ready. Synthetic move command is missing.'
            $result.Tone | Should Be 'Warn'
            $result.Buttons.WhatIf | Should Be $false
            $result.Buttons.Execute | Should Be $false
            Assert-MockCalled Get-KNATDRAProvider -ModuleName KNAT -Times 1 -Exactly -Scope It
            Assert-MockCalled Get-KNATDRAObject -ModuleName KNAT -Times 0 -Exactly -Scope It
        }

        It 'shows plan-level errors after offline validation and none when there are none' {
            $planPath = & $script:WriteDraPlan -Name 'limit.csv' -Groups @('Group A', 'Group B')
            $scenario = {
                $controls.DRAGroupMovePathTextBox.Text = $Data.PlanPath
                $controls.DRAGroupMoveTicketTextBox.Text = 'CHG-1'
                $controls.DRAGroupMoveReasonTextBox.Text = 'Approved realignment'
                & $click 'DRAGroupMoveImportButton'
                $null = & $completeRun $harness.Runs[0]
                & $click 'DRAGroupMoveOfflineValidateButton'
                $null = & $completeRun $harness.Runs[1]
                $withinLimit = $controls.DRAGroupMoveStatusText.Text
                $Configuration.Targeting.maximumTargets = 1
                & $click 'DRAGroupMoveOfflineValidateButton'
                $null = & $completeRun $harness.Runs[2]
                $harness.Result = [pscustomobject]@{ WithinLimit = $withinLimit; OverLimit = $controls.DRAGroupMoveStatusText.Text }
            }
            $result = & $script:GuiDraModule $script:DraScenarioRunner $script:DraHarnessText $scenario.ToString() @{ PlanPath = $planPath }

            $result.WithinLimit | Should BeExactly 'Offline validation complete: 2 valid, 0 invalid, 2 eligible. Online validation is still required for execution.'
            $result.OverLimit | Should BeExactly 'Offline validation complete: 2 valid, 0 invalid, 2 eligible. Online validation is still required for execution. Plan-level errors: Plan row count 2 exceeds configured maximum 1.'
            Assert-MockCalled Get-KNATDRAProvider -ModuleName KNAT -Times 0 -Exactly -Scope It
        }
    }
}
