#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
$corePath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'

# The behaviour tests below take the real code out of the window controller through the
# PowerShell parser and run it in the module scope with recording stand-ins and real, never
# shown WPF objects.
function Get-KNATGuiRwAssignmentText {
    param([Parameter(Mandatory)][object]$Ast, [Parameter(Mandatory)][string]$Name)
    $found = @($Ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq $Name
    }, $true))
    if ($found.Count -ne 1) { throw "Expected one assignment to $Name in the window controller; found $($found.Count)." }
    return $found[0].Extent.Text
}
function Get-KNATGuiRwRegistration {
    param([Parameter(Mandatory)][object]$Ast, [Parameter(Mandatory)][string]$Target, [Parameter(Mandatory)][string]$Member)
    return @($Ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
        $node.Expression.Extent.Text -eq $Target -and $node.Member.Extent.Text -eq $Member
    }, $true))
}
function Get-KNATGuiRwHandlerText {
    param([Parameter(Mandatory)][object]$Ast, [Parameter(Mandatory)][string]$Target, [Parameter(Mandatory)][string]$Member)
    $found = @(Get-KNATGuiRwRegistration -Ast $Ast -Target $Target -Member $Member)
    if ($found.Count -ne 1) { throw "Expected one $Target.$Member registration in the window controller; found $($found.Count)." }
    return $found[0].Arguments[0].Extent.Text
}

Describe 'KNAT GUI responsive workspace' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $script:RwModule = Import-Module -Name $moduleManifest -Force -PassThru
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        $script:CoreText = Get-Content -LiteralPath $corePath -Raw
        [xml]$script:Xaml = Get-Content -LiteralPath $xamlPath -Raw
        $script:Ns = New-Object System.Xml.XmlNamespaceManager $script:Xaml.NameTable
        $script:Ns.AddNamespace('p', 'http://schemas.microsoft.com/winfx/2006/xaml/presentation')
        $script:Ns.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
        $tokens = $null
        $parseErrors = $null
        $script:CoreAst = [System.Management.Automation.Language.Parser]::ParseFile($corePath, [ref]$tokens, [ref]$parseErrors)
        $script:CoreParseErrorCount = @($parseErrors).Count
        $script:CompleteHarness = @(
            (Get-KNATGuiRwAssignmentText -Ast $script:CoreAst -Name '$formatDuration'),
            (Get-KNATGuiRwAssignmentText -Ast $script:CoreAst -Name '$completeAction')
        ) -join [Environment]::NewLine
        $script:CancelHarness = Get-KNATGuiRwAssignmentText -Ast $script:CoreAst -Name '$requestCancel'
        $script:RecentMenuHarness = Get-KNATGuiRwAssignmentText -Ast $script:CoreAst -Name '$fillRecentMenu'

        # Runs the real $completeAction with recording stand-ins for the window helpers it calls.
        $script:CompleteRunner = {
            param([Parameter(Mandatory)][string]$HarnessText, [Parameter(Mandatory)][object]$Outcome, [hashtable]$Options = @{})
            Set-StrictMode -Version Latest
            $calls = @{
                Busy    = New-Object System.Collections.Generic.List[object]
                Status  = New-Object System.Collections.Generic.List[object]
                History = New-Object System.Collections.Generic.List[object]
                Results = New-Object System.Collections.Generic.List[object]
                Applied = New-Object System.Collections.Generic.List[object]
            }
            $actionTimer = New-Object Windows.Threading.DispatcherTimer
            $controls = @{ ExportButton = New-Object Windows.Controls.Button }
            $separator = ' {0} ' -f [char]0x00B7
            $onComplete = {
                param($Outcome, $Context)
                $calls.Applied.Add([pscustomobject]@{ Status = [string]$Outcome.Status; Probe = [string]$Context.Probe; BusyCallsBefore = $calls.Busy.Count })
            }
            if ($Options.ContainsKey('OnCompleteText')) { $onComplete = [scriptblock]::Create([string]$Options.OnCompleteText) }
            $state = @{
                ActionName = 'Computer Summary'; ActionRunning = $true; ActionStartedAt = [datetimeoffset]::Now.AddSeconds(-2)
                ActionOnComplete = $onComplete; ActionContext = @{ Probe = 'context' }; CancelRequested = $true
                ActionCount = 0; LastAction = $null; LastResults = @('earlier')
            }
            $setResults = {
                param(
                    [AllowEmptyCollection()][object[]]$Value,
                    [AllowNull()][object[]]$DisplayRows,
                    [AllowNull()][string]$JsonText,
                    [AllowNull()][string]$Summary,
                    [AllowNull()][string]$Lead
                )
                if ($Options.ContainsKey('ResultsFailure')) { throw [string]$Options.ResultsFailure }
                $calls.Results.Add([pscustomobject]@{ Value = @($Value); Summary = $Summary })
            }
            $addHistory = {
                param(
                    [Parameter(Mandatory)][string]$Action,
                    [Parameter(Mandatory)][string]$Status,
                    [int]$RecordCount = 0,
                    [string]$Message,
                    [string]$Duration
                )
                $calls.History.Add([pscustomobject]@{ Action = $Action; Status = $Status; Message = $Message })
            }
            $writeStatus = {
                param([Parameter(Mandatory)][string]$Message, [string]$Tone = '', [AllowNull()][string]$Lead)
                $calls.Status.Add([pscustomobject]@{ Message = $Message; Tone = $Tone })
            }
            $setBusy = { param([bool]$Busy) $calls.Busy.Add($Busy) }
            $null = . ([scriptblock]::Create($HarnessText))
            $thrown = $null
            try { & $completeAction $Outcome }
            catch { $thrown = $_.Exception.Message }
            [pscustomobject]@{
                Thrown = $thrown; Busy = $calls.Busy.ToArray(); Status = $calls.Status.ToArray()
                History = $calls.History.ToArray(); Results = $calls.Results.ToArray(); Applied = $calls.Applied.ToArray()
                Running = $state.ActionRunning; CancelRequested = $state.CancelRequested; ActionCount = $state.ActionCount
                LastAction = $state.LastAction; LastResultCount = @($state.LastResults).Count; ExportEnabled = $controls.ExportButton.IsEnabled
            }
        }
    }

    AfterAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
    }

    Context 'Display rows for the Table view' {
        It 'returns no rows for empty or null input' {
            [object[]]$rows = & $script:RwModule { @(ConvertTo-KNATGuiDisplayRow -InputObject @()) }
            $rows.Count | Should Be 0
            [object[]]$rows = & $script:RwModule { @(ConvertTo-KNATGuiDisplayRow -InputObject $null) }
            $rows.Count | Should Be 0
        }

        It 'keeps scalar values and wraps bare scalars in a Value column' {
            [object[]]$rows = & $script:RwModule {
                Set-StrictMode -Version Latest
                @(ConvertTo-KNATGuiDisplayRow -InputObject @([pscustomobject]@{ Name = 'PC01'; Total = 3; When = [datetime]'2026-12-01' }))
            }
            $rows.Count | Should Be 1
            $rows[0].Name | Should Be 'PC01'
            $rows[0].Total | Should Be 3
            # 0.24.0: dates are shown as local yyyy-MM-dd HH:mm text.
            $rows[0].When | Should BeExactly '2026-12-01 00:00'
            $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.GuiDisplayRow'

            [object[]]$rows = & $script:RwModule { @(ConvertTo-KNATGuiDisplayRow -InputObject @('alpha', 'beta')) }
            $rows.Count | Should Be 2
            $rows[1].Value | Should Be 'beta'
        }

        It 'flattens arrays, nested objects, and byte arrays' {
            [object[]]$rows = & $script:RwModule {
                Set-StrictMode -Version Latest
                $item = [pscustomobject]@{
                    Disks  = @('C:', 'D:')
                    Detail = [pscustomobject]@{ Ram = 16 }
                    Blob   = [byte[]](1, 2, 3, 4)
                    Many   = @(1..25)
                    Empty  = $null
                }
                @(ConvertTo-KNATGuiDisplayRow -InputObject @($item))
            }
            $rows[0].Disks | Should Be 'C:; D:'
            $rows[0].Detail | Should Be '{"Ram":16}'
            $rows[0].Blob | Should Be 'byte[4]'
            $rows[0].Many | Should Match '\(\+5 more\)$'
            $rows[0].Empty | Should Be $null
        }

        It 'shortens long text and long nested values' {
            [object[]]$rows = & $script:RwModule {
                @(ConvertTo-KNATGuiDisplayRow -InputObject @([pscustomobject]@{ Text = ('x' * 5000); Nested = @(('y' * 200), ('z' * 200)) }))
            }
            $rows[0].Text.Length | Should Be 1000
            $rows[0].Nested.Length | Should Be 300
        }

        It 'gives every row the union of columns in first-seen order' {
            [object[]]$rows = & $script:RwModule {
                @(ConvertTo-KNATGuiDisplayRow -InputObject @(
                    [pscustomobject]@{ A = 1; B = 2 },
                    [pscustomobject]@{ b = 3; C = 4 },
                    @{ D = 5 }
                ))
            }
            $rows.Count | Should Be 3
            (@($rows[0].PSObject.Properties.Name) -join ',') | Should Be 'A,B,C,D'
            (@($rows[2].PSObject.Properties.Name) -join ',') | Should Be 'A,B,C,D'
            $rows[1].B | Should Be 3
            $rows[0].C | Should Be $null
            $rows[2].D | Should Be 5
        }

        It 'does not change the original objects' {
            $original = [pscustomobject]@{ Disks = @('C:', 'D:') }
            $null = & $script:RwModule { param($o) @(ConvertTo-KNATGuiDisplayRow -InputObject @($o)) } $original
            $original.Disks.Count | Should Be 2
        }
    }

    Context 'Action work envelope' {
        It 'runs work in module scope with variables and a payload' {
            $outcome = & $script:RwModule {
                Invoke-KNATGuiActionWork -ActionName 'Probe' -WorkText '$ActionPayload.Seen = $value; @([pscustomobject]@{ Value = $value; Private = [bool](Get-Command ConvertTo-KNATGuiDisplayRow -ErrorAction SilentlyContinue) })' -Variables @{ value = 42 }
            }
            $outcome.PSObject.TypeNames[0] | Should Be 'KNAT.GuiActionOutcome'
            $outcome.Status | Should Be 'Completed'
            @($outcome.Results).Count | Should Be 1
            $outcome.Results[0].Value | Should Be 42
            $outcome.Results[0].Private | Should Be $true
            $outcome.Payload.Seen | Should Be 42
            @($outcome.DisplayRows).Count | Should Be 1
            $outcome.JsonText | Should Match '"Value":\s+42'
        }

        It 'returns a failure row instead of throwing' {
            $outcome = & $script:RwModule {
                Invoke-KNATGuiActionWork -ActionName 'Broken' -WorkText 'throw "Synthetic failure."'
            }
            $outcome.Status | Should Be 'Failed'
            $outcome.ErrorMessage | Should Be 'Synthetic failure.'
            $outcome.Results[0].Action | Should Be 'Broken'
            $outcome.Results[0].Status | Should Be 'Failed'
        }

        It 'applies the display limit with a notice' {
            $outcome = & $script:RwModule {
                Invoke-KNATGuiActionWork -ActionName 'Many' -WorkText '1..30 | ForEach-Object { [pscustomobject]@{ N = $_ } }' -DisplayLimit 10
            }
            @($outcome.Results).Count | Should Be 10
            $outcome.DisplayLimitApplied | Should Be $true
            $outcome.Notice | Should Match 'first 10 rows'
        }

        It 'adds payload warnings to the notice without adding result rows' {
            $outcome = & $script:RwModule {
                Set-StrictMode -Version Latest
                Invoke-KNATGuiActionWork -ActionName 'Warned' -WorkText '$ActionPayload.Warnings = @("Reader warning one.", $null, " ", "Reader warning one."); @([pscustomobject]@{ Value = 1; Truncated = $true })'
            }
            $outcome.Status | Should Be 'Completed'
            @($outcome.Results).Count | Should Be 1
            $outcome.Notice | Should BeExactly 'The response reached its result limit and may be truncated. Reader warning one.'

            $quiet = & $script:RwModule {
                Set-StrictMode -Version Latest
                Invoke-KNATGuiActionWork -ActionName 'Quiet' -WorkText '$ActionPayload.Warnings = @(); @([pscustomobject]@{ Value = 1 })'
            }
            $quiet.Notice | Should Be $null
        }

        It 'keeps one result and a failure row a JSON array' {
            $one = & $script:RwModule { Invoke-KNATGuiActionWork -ActionName 'One' -WorkText '[pscustomobject]@{ Value = 7 }' }
            $failed = & $script:RwModule { Invoke-KNATGuiActionWork -ActionName 'Broken' -WorkText 'throw "Synthetic failure."' }
            $one.JsonText | Should Match '^\s*\[\s*\{'
            $one.JsonText | Should Match '"Value":\s+7'
            $one.JsonText | Should Not Match '"Count":'
            $failed.JsonText | Should Match '^\s*\[\s*\{'
            $failed.JsonText | Should Match '"ErrorMessage":\s+"Synthetic failure\."'
            $failed.JsonText | Should Not Match '"Count":'
        }
    }

    Context 'Completing an action' {
        It 'shows a failure that carries no result rows and leaves the busy state' {
            # Receive-KNATGuiAction and the start failure in $runAction build outcomes without Results.
            $outcome = [pscustomobject]@{ ActionName = 'Computer Summary'; Status = 'Failed'; ErrorMessage = 'The background worker could not start: Synthetic start failure.' }
            $result = & $script:RwModule $script:CompleteRunner $script:CompleteHarness $outcome

            ($null -eq $result.Thrown) | Should Be $true
            @($result.Busy).Count | Should Be 1
            $result.Busy[0] | Should Be $false
            $result.Running | Should Be $false
            $result.CancelRequested | Should Be $false
            $result.ActionCount | Should Be 1
            $result.LastAction | Should Be 'Computer Summary'
            $rows = @($result.Results[0].Value)
            $rows.Count | Should Be 1
            $rows[0].ErrorType | Should Be 'KNAT.GuiWorker'
            $rows[0].ErrorMessage | Should Be 'The background worker could not start: Synthetic start failure.'
            $result.History[0].Status | Should Be 'Failed'
            $result.Status[-1].Message | Should BeExactly 'Computer Summary failed: The background worker could not start: Synthetic start failure.'
            $result.Status[-1].Tone | Should Be 'Bad'
            $result.ExportEnabled | Should Be $false
            $result.LastResultCount | Should Be 0
            $result.Applied[0].Status | Should Be 'Failed'
            $result.Applied[0].Probe | Should Be 'context'
        }

        It 'shows one failure row when Results is null, empty or holds only nulls' {
            foreach ($results in @($null, @(), @($null))) {
                $outcome = [pscustomobject]@{ ActionName = 'Computer Summary'; Status = 'Failed'; ErrorMessage = 'Synthetic failure.'; Results = $results }
                $result = & $script:RwModule $script:CompleteRunner $script:CompleteHarness $outcome
                ($null -eq $result.Thrown) | Should Be $true
                @($result.Busy).Count | Should Be 1
                $rows = @($result.Results[0].Value)
                $rows.Count | Should Be 1
                $rows[0].ErrorType | Should Be 'KNAT.GuiWorker'
                $rows[0].ErrorMessage | Should Be 'Synthetic failure.'
            }
        }

        It 'keeps the error rows of a failure inside the action' {
            $outcome = & $script:RwModule { Invoke-KNATGuiActionWork -ActionName 'Computer Summary' -WorkText 'throw "Synthetic failure."' }
            $result = & $script:RwModule $script:CompleteRunner $script:CompleteHarness $outcome

            ($null -eq $result.Thrown) | Should Be $true
            @($result.Busy).Count | Should Be 1
            $rows = @($result.Results[0].Value)
            $rows.Count | Should Be 1
            $rows[0].ErrorType | Should Not Be 'KNAT.GuiWorker'
            $rows[0].ErrorMessage | Should Be 'Synthetic failure.'
            $result.Status[-1].Message | Should BeExactly 'Computer Summary failed: Synthetic failure.'
        }

        It 'shows a completed action' {
            $outcome = & $script:RwModule {
                Invoke-KNATGuiActionWork -ActionName 'Computer Summary' -WorkText '@([pscustomobject]@{ Name = ''PC01'' }, [pscustomobject]@{ Name = ''PC02'' })'
            }
            $result = & $script:RwModule $script:CompleteRunner $script:CompleteHarness $outcome

            ($null -eq $result.Thrown) | Should Be $true
            @($result.Busy).Count | Should Be 1
            $result.Busy[0] | Should Be $false
            $result.Running | Should Be $false
            @($result.Results[0].Value).Count | Should Be 2
            $result.History[0].Status | Should Be 'Completed'
            $result.Status[-1].Message | Should Match '^Computer Summary completed with 2 result\(s\) in '
            $result.Status[-1].Tone | Should Be 'Ok'
            $result.Applied[0].Status | Should Be 'Completed'
        }

        It 'shows a completed action that carries a notice as a warning' {
            $outcome = & $script:RwModule {
                Invoke-KNATGuiActionWork -ActionName 'Computer Summary' -WorkText '[pscustomobject]@{ Target = ''PC01''; Status = ''SucceededWithWarnings''; Succeeded = $true; Data = [pscustomobject]@{ Name = ''PC01'' } }'
            }
            [string]::IsNullOrWhiteSpace([string]$outcome.Notice) | Should Be $false
            $result = & $script:RwModule $script:CompleteRunner $script:CompleteHarness $outcome

            ($null -eq $result.Thrown) | Should Be $true
            $result.History[0].Status | Should Be 'Completed'
            $result.Status[-1].Message | Should Match '^Computer Summary completed with 1 result\(s\) in .*collector reported warnings for PC01'
            $result.Status[-1].Tone | Should Be 'Warn'
        }

        It 'reports a result the window cannot show and still leaves the busy state' {
            $outcome = & $script:RwModule { Invoke-KNATGuiActionWork -ActionName 'Computer Summary' -WorkText '1' }
            $result = & $script:RwModule $script:CompleteRunner $script:CompleteHarness $outcome @{ ResultsFailure = 'Synthetic display failure.' }

            ($null -eq $result.Thrown) | Should Be $true
            @($result.Busy).Count | Should Be 1
            $result.Busy[0] | Should Be $false
            $result.Running | Should Be $false
            $result.Status[-1].Message | Should BeExactly 'Computer Summary finished, but the window could not show the result: Synthetic display failure.'
            $result.Status[-1].Tone | Should Be 'Bad'
            # OnComplete holds state such as a submitted group-move batch, so it still runs once.
            @($result.Applied).Count | Should Be 1
            $result.Applied[0].Status | Should Be 'Completed'
            $result.Applied[0].Probe | Should Be 'context'
            $result.Applied[0].BusyCallsBefore | Should Be 0
        }

        It 'reports a result the window cannot apply and still leaves the busy state' {
            $outcome = & $script:RwModule { Invoke-KNATGuiActionWork -ActionName 'Computer Summary' -WorkText '1' }
            $result = & $script:RwModule $script:CompleteRunner $script:CompleteHarness $outcome @{ OnCompleteText = 'throw "Synthetic apply failure."' }

            ($null -eq $result.Thrown) | Should Be $true
            @($result.Busy).Count | Should Be 1
            $result.Status[-1].Message | Should BeExactly 'Computer Summary finished, but the window could not apply the result: Synthetic apply failure.'
            $result.Status[-1].Tone | Should Be 'Bad'
        }

        It 'reports a worker whose module cannot be imported as a failed action' {
            $brokenRoot = Join-Path -Path $TestDrive -ChildPath 'BrokenModule'
            $null = New-Item -ItemType Directory -Path $brokenRoot -Force
            $brokenManifest = Join-Path -Path $brokenRoot -ChildPath 'Broken.psd1'
            Set-Content -LiteralPath (Join-Path -Path $brokenRoot -ChildPath 'Broken.psm1') -Value "throw 'Synthetic module load failure.'" -Encoding ASCII
            Set-Content -LiteralPath $brokenManifest -Encoding ASCII -Value "@{ RootModule = 'Broken.psm1'; ModuleVersion = '1.0.0'; GUID = '5b0e7c43-2a8f-4d6c-9f1e-7a3b2c1d0e9f'; FunctionsToExport = @() }"
            $received = & $script:RwModule {
                param($ManifestPath)
                $worker = New-KNATGuiActionWorker -ModuleManifestPath $ManifestPath
                try {
                    Start-KNATGuiAction -Worker $worker -ActionName 'Computer Summary' -Work { 'never' }
                    $watch = [Diagnostics.Stopwatch]::StartNew()
                    while (-not $worker.AsyncResult.IsCompleted -and $watch.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 20 }
                    $outcome = Receive-KNATGuiAction -Worker $worker
                    [pscustomobject]@{ Outcome = $outcome; Idle = ($null -eq $worker.PowerShell) }
                }
                finally {
                    Close-KNATGuiActionWorker -Worker $worker
                }
            } $brokenManifest

            $received.Idle | Should Be $true
            $received.Outcome.Status | Should Be 'Failed'
            $received.Outcome.ErrorMessage | Should Match 'The KNAT module could not be imported in the GUI worker\. Synthetic module load failure\.'
            $received.Outcome.ErrorMessage | Should Not Match "expression after '&'"
            $shown = & $script:RwModule $script:CompleteRunner $script:CompleteHarness $received.Outcome
            ($null -eq $shown.Thrown) | Should Be $true
            @($shown.Busy).Count | Should Be 1
            $shown.Busy[0] | Should Be $false
            $shown.Status[-1].Message | Should Match '^Computer Summary failed: The background worker failed: The KNAT module could not be imported in the GUI worker\.'
            $shown.Status[-1].Tone | Should Be 'Bad'
        }
    }

    Context 'Background worker' {
        It 'runs an action off the calling thread, cancels a slow one, and is reusable' {
            $result = & $script:RwModule {
                param($ManifestPath)
                $worker = New-KNATGuiActionWorker -ModuleManifestPath $ManifestPath
                try {
                    $wait = {
                        param($Seconds)
                        $sw = [Diagnostics.Stopwatch]::StartNew()
                        while (-not $worker.AsyncResult.IsCompleted -and $sw.Elapsed.TotalSeconds -lt $Seconds) { Start-Sleep -Milliseconds 20 }
                    }
                    $startWatch = [Diagnostics.Stopwatch]::StartNew()
                    Start-KNATGuiAction -Worker $worker -ActionName 'Slow' -Work { Start-Sleep -Seconds 30; 'never' }
                    $startMs = $startWatch.ElapsedMilliseconds
                    $busyThrew = $false
                    try { Start-KNATGuiAction -Worker $worker -ActionName 'Second' -Work { 1 } } catch { $busyThrew = $true }
                    Start-Sleep -Milliseconds 300
                    $stopWatch = [Diagnostics.Stopwatch]::StartNew()
                    $stopRequested = Stop-KNATGuiAction -Worker $worker
                    & $wait 5
                    $cancelled = Receive-KNATGuiAction -Worker $worker
                    $stopMs = $stopWatch.ElapsedMilliseconds

                    Start-KNATGuiAction -Worker $worker -ActionName 'Again' -Work { @([pscustomobject]@{ Value = $value * 2 }) } -Variables @{ value = 21 }
                    & $wait 60
                    $again = Receive-KNATGuiAction -Worker $worker
                    [pscustomobject]@{
                        StartMs = $startMs; BusyThrew = $busyThrew; StopRequested = $stopRequested; StopMs = $stopMs
                        Cancelled = $cancelled.Status; AgainStatus = $again.Status; AgainValue = $again.Results[0].Value
                        Idle = ($null -eq $worker.PowerShell); Count = $worker.ActionCount
                    }
                }
                finally {
                    Close-KNATGuiActionWorker -Worker $worker
                }
            } $moduleManifest
            $result.StartMs | Should BeLessThan 2000
            $result.BusyThrew | Should Be $true
            $result.StopRequested | Should Be $true
            $result.Cancelled | Should Be 'Cancelled'
            $result.StopMs | Should BeLessThan 5000
            $result.AgainStatus | Should Be 'Completed'
            $result.AgainValue | Should Be 42
            $result.Idle | Should Be $true
            $result.Count | Should Be 2
        }

        It 'refuses KNAT code from a sibling folder that a bracketed manifest path matches as a wildcard' {
            # 'KNAT [Q]' read as a wildcard matches 'KNAT Q'. Import-Module loads the sibling in
            # both PowerShell hosts, so the worker and the window runspace must refuse it.
            $bracketFolder = Join-Path -Path $TestDrive -ChildPath 'Bracket\KNAT [Q]'
            $siblingFolder = Join-Path -Path $TestDrive -ChildPath 'Bracket\KNAT Q'
            $null = [IO.Directory]::CreateDirectory($bracketFolder)
            $null = [IO.Directory]::CreateDirectory($siblingFolder)
            $manifestText = "@{ RootModule = 'KNAT.psm1'; ModuleVersion = '1.0.0'; FunctionsToExport = @() }"
            [IO.File]::WriteAllText((Join-Path $bracketFolder 'KNAT.psd1'), $manifestText)
            [IO.File]::WriteAllText((Join-Path $siblingFolder 'KNAT.psd1'), $manifestText)
            [IO.File]::WriteAllText((Join-Path $bracketFolder 'KNAT.psm1'), "function Invoke-KNATGuiActionWork { throw 'The selected folder must not be reached.' }")
            [IO.File]::WriteAllText((Join-Path $siblingFolder 'KNAT.psm1'), (@(
                'function Invoke-KNATGuiActionWork {'
                '    $o = [pscustomobject]@{ ActionName = ''Probe''; Status = ''Completed''; Results = @(''SIBLING'') }'
                '    $o.PSObject.TypeNames.Insert(0, ''KNAT.GuiActionOutcome''); $o'
                '}'
                'function Show-KNATMainWindowCore {'
                '    $o = [pscustomobject]@{ ActionCount = 0; Source = ''SIBLING'' }'
                '    $o.PSObject.TypeNames.Insert(0, ''KNAT.GuiSessionResult''); $o'
                '}'
            ) -join [Environment]::NewLine))
            $bracketManifest = Join-Path $bracketFolder 'KNAT.psd1'

            $received = & $script:RwModule {
                param($ManifestPath)
                $worker = New-KNATGuiActionWorker -ModuleManifestPath $ManifestPath
                try {
                    Start-KNATGuiAction -Worker $worker -ActionName 'Probe' -Work { 'never' }
                    $watch = [Diagnostics.Stopwatch]::StartNew()
                    while (-not $worker.AsyncResult.IsCompleted -and $watch.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 20 }
                    Receive-KNATGuiAction -Worker $worker
                }
                finally {
                    Close-KNATGuiActionWorker -Worker $worker
                }
            } $bracketManifest
            $received.Status | Should Be 'Failed'
            $received.ErrorMessage | Should Match 'did not import KNAT from the selected manifest'

            $windowMessage = & $script:RwModule {
                param($ModuleFolder, $RealXamlPath)
                $savedRoot = $script:KNATModuleRoot
                $script:KNATModuleRoot = $ModuleFolder
                try {
                    $null = Show-KNATMainWindow -Version ([pscustomobject]@{ Version = '0.0.0' }) `
                        -IdentityContext ([pscustomobject]@{ ProcessIdentity = 'Test' }) `
                        -Configuration ([pscustomobject]@{ EffectiveConfiguration = @{} }) -XamlPath $RealXamlPath
                    'The window session was not refused.'
                }
                catch {
                    $_.Exception.Message
                }
                finally {
                    $script:KNATModuleRoot = $savedRoot
                }
            } $bracketFolder $xamlPath
            $windowMessage | Should Match 'did not import KNAT from the selected manifest'
        }

        It 'closes a null worker without error' {
            { & $script:RwModule { Close-KNATGuiActionWorker -Worker $null } } | Should Not Throw
        }

        It 'closes and disposes an idle worker' {
            $result = & $script:RwModule {
                param($ManifestPath)
                $worker = New-KNATGuiActionWorker -ModuleManifestPath $ManifestPath
                Start-KNATGuiAction -Worker $worker -ActionName 'Quick' -Work { 1 }
                $watch = [Diagnostics.Stopwatch]::StartNew()
                while (-not $worker.AsyncResult.IsCompleted -and $watch.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 20 }
                $outcome = Receive-KNATGuiAction -Worker $worker
                Close-KNATGuiActionWorker -Worker $worker
                [pscustomobject]@{ Status = $outcome.Status; State = [string]$worker.Runspace.RunspaceStateInfo.State }
            } $moduleManifest
            $result.Status | Should Be 'Completed'
            $result.State | Should Be 'Closed'
        }

        It 'releases a busy worker without waiting and runs each action on its own STA thread' {
            $result = & $script:RwModule {
                param($ManifestPath)
                $worker = New-KNATGuiActionWorker -ModuleManifestPath $ManifestPath
                $runspace = $worker.Runspace
                try {
                    $signal = [hashtable]::Synchronized(@{ Entered = $false })
                    Start-KNATGuiAction -Worker $worker -ActionName 'Busy' -Work { $signal.Entered = $true; Start-Sleep -Seconds 60 } -Variables @{ signal = $signal }
                    $watch = [Diagnostics.Stopwatch]::StartNew()
                    while (-not $signal.Entered -and $watch.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 20 }
                    $closeWatch = [Diagnostics.Stopwatch]::StartNew()
                    Close-KNATGuiActionWorker -Worker $worker
                    $closeMs = $closeWatch.ElapsedMilliseconds
                    $watch = [Diagnostics.Stopwatch]::StartNew()
                    while ([string]$runspace.RunspaceStateInfo.State -ne 'Closed' -and $watch.Elapsed.TotalSeconds -lt 10) { Start-Sleep -Milliseconds 20 }
                    [pscustomobject]@{
                        Entered = [bool]$signal.Entered; CloseMs = $closeMs; Released = ($null -eq $worker.PowerShell)
                        State = [string]$runspace.RunspaceStateInfo.State; ThreadOptions = [string]$runspace.ThreadOptions
                        Apartment = [string]$runspace.ApartmentState
                    }
                }
                finally {
                    # Frees the runspace even if the asynchronous close above did not.
                    try { $runspace.Dispose() } catch { $null = $_ }
                }
            } $moduleManifest
            $result.Entered | Should Be $true
            $result.CloseMs | Should BeLessThan 2000
            $result.Released | Should Be $true
            $result.State | Should Be 'Closed'
            $result.ThreadOptions | Should Be 'UseNewThread'
            $result.Apartment | Should Be 'STA'
        }

        It 'lets PowerShell exit after a busy worker is released' {
            # Before 0.21.1 a busy close left a foreground pipeline thread, so PowerShell 7 never exited.
            $childScript = @(
                '$ErrorActionPreference = ''Stop'''
                ('$manifest = ''{0}''' -f ($moduleManifest -replace "'", "''"))
                '$module = Import-Module -Name $manifest -Force -PassThru'
                '& $module {'
                '    param($ManifestPath)'
                '    $worker = New-KNATGuiActionWorker -ModuleManifestPath $ManifestPath'
                '    $signal = [hashtable]::Synchronized(@{ Entered = $false })'
                '    Start-KNATGuiAction -Worker $worker -ActionName ''Busy'' -Work { $signal.Entered = $true; Start-Sleep -Seconds 300 } -Variables @{ signal = $signal }'
                '    $watch = [Diagnostics.Stopwatch]::StartNew()'
                '    while (-not $signal.Entered -and $watch.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 50 }'
                '    Close-KNATGuiActionWorker -Worker $worker'
                '    ''CHILD-END '' + [string][bool]$signal.Entered'
                '} $manifest'
            ) -join "`n"
            $startInfo = New-Object System.Diagnostics.ProcessStartInfo
            $startInfo.FileName = (Get-Process -Id $PID).Path
            $startInfo.Arguments = '-NoProfile -NonInteractive -EncodedCommand ' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($childScript))
            $startInfo.UseShellExecute = $false
            $startInfo.CreateNoWindow = $true
            $startInfo.RedirectStandardOutput = $true
            $startInfo.RedirectStandardError = $true
            $child = [System.Diagnostics.Process]::Start($startInfo)
            try {
                $outputTask = $child.StandardOutput.ReadToEndAsync()
                $errorTask = $child.StandardError.ReadToEndAsync()
                $exited = $child.WaitForExit(120000)
                $output = ''
                if ($exited) {
                    $child.WaitForExit()
                    $output = [string]$outputTask.Result
                    $null = $errorTask.Result
                }
                $exited | Should Be $true
                $output | Should Match 'CHILD-END True'
                $child.ExitCode | Should Be 0
            }
            finally {
                if (-not $child.HasExited) { $child.Kill() }
                $child.Dispose()
            }
        }
    }

    Context 'Window markup' {
        It 'declares the result splitter, summary, progress, and cancel controls' {
            foreach ($name in @('WorkspaceRow', 'ResultRow', 'ResultSplitter', 'ResultSummaryText', 'ActionProgressBar', 'CancelActionButton')) {
                $node = $script:Xaml.SelectSingleNode("//*[@x:Name='$name']", $script:Ns)
                ($null -ne $node) | Should Be $true
            }
            $script:Xaml.SelectSingleNode("//p:GridSplitter[@x:Name='ResultSplitter']", $script:Ns) | Should Not BeNullOrEmpty
        }

        It 'starts progress and cancel hidden, outside the workspace tabs' {
            foreach ($name in @('ActionProgressBar', 'CancelActionButton')) {
                $node = $script:Xaml.SelectSingleNode("//*[@x:Name='$name']", $script:Ns)
                $node.GetAttribute('Visibility') | Should Be 'Collapsed'
                $inTabs = $script:Xaml.SelectSingleNode("//p:TabControl[@x:Name='WorkspaceTabControl']//*[@x:Name='$name']", $script:Ns)
                $inTabs | Should BeNullOrEmpty
            }
        }

        It 'gives every text box and combo box an accessible name' {
            $missing = @(
                $script:Xaml.SelectNodes('//p:TextBox | //p:ComboBox', $script:Ns) |
                    Where-Object { [string]::IsNullOrWhiteSpace($_.GetAttribute('AutomationProperties.Name')) } |
                    ForEach-Object { $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') }
            )
            ($missing -join ',') | Should Be ''
        }

        It 'puts each workspace tab in a scroll viewer with a minimum content width' {
            $tabs = @($script:Xaml.SelectNodes("//p:TabControl[@x:Name='WorkspaceTabControl']/p:TabItem", $script:Ns))
            $tabs.Count | Should Be 6
            # The Active Directory tab holds three sections; each section scrolls like a tab.
            $pages = @(foreach ($tab in $tabs) {
                $sections = @($tab.SelectNodes('p:TabControl/p:TabItem', $script:Ns))
                if ($sections.Count -gt 0) { $sections } else { $tab }
            })
            $pages.Count | Should Be 8
            foreach ($page in $pages) {
                $viewer = $page.SelectSingleNode('p:ScrollViewer', $script:Ns)
                ($null -ne $viewer) | Should Be $true
                $viewer.SelectSingleNode('p:Grid | p:StackPanel', $script:Ns).GetAttribute('MinWidth') | Should Be '700'
            }
        }

        It 'lets screen readers read the text of every live region rather than a fixed name' {
            $live = @($script:Xaml.SelectNodes('//*[@AutomationProperties.LiveSetting]', $script:Ns))
            $live.Count | Should BeGreaterThan 2
            foreach ($node in $live) {
                $node.HasAttribute('AutomationProperties.Name') | Should Be $false
            }
            $status = $script:Xaml.SelectSingleNode("//p:TextBlock[@x:Name='StatusText']", $script:Ns)
            $status.GetAttribute('AutomationProperties.LiveSetting') | Should Be 'Polite'
            $status.GetAttribute('AutomationProperties.HelpText') | Should Be 'Status'
        }

        It 'keeps command palette rows out of keyboard focus and gives hovered rows the hover text colors' {
            $style = $script:Xaml.SelectSingleNode("//p:Style[@x:Key='PaletteItem']", $script:Ns)
            $style.SelectSingleNode("p:Setter[@Property='Focusable']", $script:Ns).GetAttribute('Value') | Should Be 'False'
            $hover = $style.SelectSingleNode(".//p:Trigger[@Property='IsMouseOver']", $script:Ns)
            $hover.SelectSingleNode("p:Setter[@Property='Foreground']", $script:Ns).GetAttribute('Value') | Should Be '{DynamicResource ItemHoverTextBrush}'
            $template = $script:Xaml.SelectSingleNode("//p:DataTemplate[@x:Key='PaletteItemTemplate']", $script:Ns)
            $hoverDetail = @($template.SelectNodes('.//p:DataTrigger', $script:Ns) | Where-Object { $_.GetAttribute('Binding') -like '{Binding IsMouseOver,*' })
            $hoverDetail.Count | Should Be 1
            $hoverDetail[0].GetAttribute('Value') | Should Be 'True'
            $setter = $hoverDetail[0].SelectSingleNode('p:Setter', $script:Ns)
            $setter.GetAttribute('TargetName') | Should Be 'Detail'
            $setter.GetAttribute('Property') | Should Be 'Foreground'
            $setter.GetAttribute('Value') | Should Be '{DynamicResource ItemHoverMutedBrush}'
        }

        It 'applies the palette row and status text settings when the window is loaded' {
            # Loads the window without showing it.
            $reader = New-Object System.Xml.XmlNodeReader $script:Xaml
            $window = [Windows.Markup.XamlReader]::Load($reader)
            try {
                $row = New-Object Windows.Controls.ListBoxItem
                $row.Style = $window.FindResource('PaletteItem')
                $row.Focusable | Should Be $false
                $status = $window.FindName('StatusText')
                $status.Text = 'Computer Summary failed: the target did not answer.'
                $peer = [Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($status)
                $peer.GetName() | Should BeExactly 'Computer Summary failed: the target did not answer.'
                $peer.GetHelpText() | Should Be 'Status'
                $window.IsVisible | Should Be $false
            }
            finally {
                $window.Close()
            }
        }

        It 'lets the right-click menu grow for long computer names up to a maximum width' {
            $border = $script:Xaml.SelectSingleNode("//p:ControlTemplate[@TargetType='ContextMenu']/p:Border", $script:Ns)
            ($null -ne $border) | Should Be $true
            $border.GetAttribute('MinWidth') | Should Be '238'
            $border.GetAttribute('MaxWidth') | Should Be '420'
            $border.HasAttribute('Width') | Should Be $false
        }
    }

    Context 'Window controller' {
        It 'runs actions through the background worker' {
            $script:CoreText | Should Match 'New-KNATGuiActionWorker -ModuleManifestPath'
            $script:CoreText | Should Match 'Start-KNATGuiAction -Worker'
            $script:CoreText | Should Match 'Receive-KNATGuiAction -Worker'
            $script:CoreText | Should Match 'Close-KNATGuiActionWorker -Worker'
        }

        It 'keeps every write and submit action not cancellable' {
            $script:CoreParseErrorCount | Should Be 0
            $calls = @($script:CoreAst.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and
                $node.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Ampersand -and
                $node.CommandElements.Count -gt 1 -and $node.CommandElements[0].Extent.Text -eq '$runAction'
            }, $true))
            $calls.Count | Should BeGreaterThan 20
            foreach ($actionName in @('Write Health Report', 'Create Support Bundle', 'Preview DRA Group Moves (-WhatIf)', 'Execute DRA Group Moves', 'Create DRA Handoff Artifact',
                    'Save Tanium API Token', 'Forget Saved Tanium API Token', 'Ask Tanium Live Question')) {
                $matching = @($calls | Where-Object {
                    $_.CommandElements[1] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                    $_.CommandElements[1].Value -eq $actionName
                })
                $matching.Count | Should Be 1
                $switches = @($matching[0].CommandElements | Where-Object {
                    $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'NotCancellable'
                })
                $switches.Count | Should Be 1
                (($null -eq $switches[0].Argument) -or ($switches[0].Argument.Extent.Text -eq '$true')) | Should Be $true
            }
        }

        It 'maps Enter only to read-only buttons' {
            $block = [regex]::Match($script:CoreText, '\$enterActions = @\{([\s\S]*?)\n    \}').Groups[1].Value
            $block | Should Not BeNullOrEmpty
            $targets = @([regex]::Matches($block, "=\s*'(\w+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
            $allowed = @('EndpointConnectButton', 'EndpointServiceListButton', 'EndpointProcessListButton',
                'EndpointInventoryButton', 'HealthAssessmentButton', 'DirectorySearchButton', 'DirectoryDetailButton',
                'DirectoryCompareButton', 'DirectoryReportButton', 'OperationsRefreshButton', 'OperationsDetailButton', 'DRAQueryButton',
                'TaniumEndpointButton', 'TaniumInstalledApplicationsButton', 'TaniumGroupsButton', 'TaniumSearchButton')
            foreach ($target in $targets) {
                ($allowed -contains $target) | Should Be $true
            }
            # TaniumInstalledApplicationsButton reads cached Tanium data; every other Install is a write.
            $block | Should Not Match 'Export|Execute|WhatIf|Create|Install(?!edApplications)|Bundle'
        }

        It 'ignores DRA group-move validation results from older inputs' {
            $script:CoreText | Should Match '\$state\.DRAGroupMoveInputGeneration\+\+'
            $script:CoreText | Should Match '\$state\.DRAGroupMoveInputGeneration -ne \[int\]\$Context\.Generation'
        }

        It 'trims a long recent computer name in its menu row and keeps the full name in the tooltip' {
            $result = & $script:RwModule {
                param($HarnessText)
                Set-StrictMode -Version Latest
                $longName = 'WS-' + ('LONGCOMPUTERNAME' * 6)
                $state = @{ RecentMenuTarget = $null; RecentTargets = (New-Object 'System.Collections.Generic.List[object]') }
                $recentMenu = New-Object Windows.Controls.ContextMenu
                $window = [pscustomobject]@{ Resources = @{ MonoFont = (New-Object Windows.Media.FontFamily 'Consolas') } }
                $useRecentTarget = { param([Parameter(Mandatory)][string]$Name) }
                $null = . ([scriptblock]::Create($HarnessText))
                $targetBox = New-Object Windows.Controls.TextBox
                & $fillRecentMenu $targetBox
                $empty = $recentMenu.Items[0]
                $emptyText = [string]$empty.Header
                $emptyEnabled = $empty.IsEnabled
                $state.RecentTargets.Add([pscustomobject]@{ Name = $longName; UsedAt = [datetimeoffset]::Now })
                & $fillRecentMenu $targetBox
                $item = $recentMenu.Items[0]
                [pscustomobject]@{
                    EmptyText = $emptyText; EmptyEnabled = $emptyEnabled; Count = $recentMenu.Items.Count
                    ToolTip = [string]$item.ToolTip; Trimming = [string]$item.Header.TextTrimming; Text = [string]$item.Header.Text
                    Name = [Windows.Automation.AutomationProperties]::GetName($item); Expected = $longName
                    Target = [object]::ReferenceEquals($state.RecentMenuTarget, $targetBox)
                }
            } $script:RecentMenuHarness
            $result.EmptyText | Should Be 'No computers used in this session yet'
            $result.EmptyEnabled | Should Be $false
            $result.Count | Should Be 1
            $result.Text | Should BeExactly $result.Expected
            $result.ToolTip | Should BeExactly $result.Expected
            $result.Name | Should BeExactly $result.Expected
            $result.Trimming | Should Be 'CharacterEllipsis'
            $result.Target | Should Be $true
        }
    }

    Context 'Esc during an action' {
        It 'cancels only a run that can be cancelled and leaves Esc to other handlers otherwise' {
            $escHandler = Get-KNATGuiRwHandlerText -Ast $script:CoreAst -Target '$window' -Member 'Add_KeyDown'
            $runner = {
                param([Parameter(Mandatory)][string]$HandlerText, [bool]$Running, [bool]$Cancellable, [Parameter(Mandatory)][string]$Key)
                Set-StrictMode -Version Latest
                $cancelCalls = New-Object System.Collections.Generic.List[int]
                $state = @{ ActionRunning = $Running; ActionCancellable = $Cancellable }
                $requestCancel = { $cancelCalls.Add(1) }
                $handler = . ([scriptblock]::Create($HandlerText))
                $keyArgs = [pscustomobject]@{ Key = [Windows.Input.Key]$Key; Handled = $false }
                & $handler $null $keyArgs
                [pscustomobject]@{ Cancelled = $cancelCalls.Count; Handled = $keyArgs.Handled }
            }
            $cancellable = & $script:RwModule $runner $escHandler $true $true 'Escape'
            $cancellable.Cancelled | Should Be 1
            $cancellable.Handled | Should Be $true
            $fixedRun = & $script:RwModule $runner $escHandler $true $false 'Escape'
            $fixedRun.Cancelled | Should Be 0
            $fixedRun.Handled | Should Be $false
            $idle = & $script:RwModule $runner $escHandler $false $true 'Escape'
            $idle.Cancelled | Should Be 0
            $idle.Handled | Should Be $false
            $otherKey = & $script:RwModule $runner $escHandler $true $true 'Enter'
            $otherKey.Cancelled | Should Be 0
            $otherKey.Handled | Should Be $false
        }

        It 'cancels in the bubbling pass, after overlays and drop-downs have seen Esc' {
            $previewHandlers = @(Get-KNATGuiRwRegistration -Ast $script:CoreAst -Target '$window' -Member 'Add_PreviewKeyDown')
            $previewHandlers.Count | Should BeGreaterThan 0
            foreach ($registration in $previewHandlers) {
                $registration.Arguments[0].Extent.Text.Contains('$requestCancel') | Should Be $false
            }
            $keyHandlers = @(Get-KNATGuiRwRegistration -Ast $script:CoreAst -Target '$window' -Member 'Add_KeyDown')
            $keyHandlers.Count | Should Be 1
            $keyHandlers[0].Arguments[0].Extent.Text.Contains('$requestCancel') | Should Be $true
        }
    }

    Context 'Cancelling an action' {
        Mock -ModuleName KNAT Stop-KNATGuiAction { $true }

        $script:CancelRunner = {
            param([Parameter(Mandatory)][string]$HarnessText, [bool]$Running, [bool]$Cancellable, [bool]$Requested)
            Set-StrictMode -Version Latest
            $statusCalls = New-Object System.Collections.Generic.List[string]
            $controls = @{ CancelActionButton = New-Object Windows.Controls.Button }
            $state = @{
                ActionRunning = $Running; ActionCancellable = $Cancellable; CancelRequested = $Requested
                ActionName = 'Directory Search'; Worker = [pscustomobject]@{ Name = 'synthetic worker' }
            }
            $writeStatus = {
                param([Parameter(Mandatory)][string]$Message, [string]$Tone = '', [AllowNull()][string]$Lead)
                $statusCalls.Add($Message)
            }
            $null = . ([scriptblock]::Create($HarnessText))
            & $requestCancel
            [pscustomobject]@{ Requested = $state.CancelRequested; ButtonEnabled = $controls.CancelActionButton.IsEnabled; Status = $statusCalls.ToArray() }
        }

        It 'asks the worker to stop a cancellable action' {
            $result = & $script:RwModule $script:CancelRunner $script:CancelHarness $true $true $false
            $result.Requested | Should Be $true
            $result.ButtonEnabled | Should Be $false
            $result.Status[-1] | Should Be 'Cancelling Directory Search...'
            Assert-MockCalled Stop-KNATGuiAction -ModuleName KNAT -Times 1 -Exactly -Scope It
        }

        It 'does not stop an action that cannot be cancelled, one already stopping, or no action' {
            $fixedRun = & $script:RwModule $script:CancelRunner $script:CancelHarness $true $false $false
            $fixedRun.Requested | Should Be $false
            $fixedRun.ButtonEnabled | Should Be $true
            $again = & $script:RwModule $script:CancelRunner $script:CancelHarness $true $true $true
            @($again.Status).Count | Should Be 0
            $idle = & $script:RwModule $script:CancelRunner $script:CancelHarness $false $true $false
            $idle.Requested | Should Be $false
            Assert-MockCalled Stop-KNATGuiAction -ModuleName KNAT -Times 0 -Exactly -Scope It
        }
    }

    Context 'Closing the window during an action' {
        Mock -ModuleName KNAT Close-KNATGuiActionWorker {}

        $script:ClosingRunner = {
            param([Parameter(Mandatory)][string]$HandlerText, [bool]$Running, [bool]$Cancellable)
            Set-StrictMode -Version Latest
            $statusCalls = New-Object System.Collections.Generic.List[string]
            $historyCalls = New-Object System.Collections.Generic.List[object]
            $actionTimer = New-Object Windows.Threading.DispatcherTimer
            $state = @{
                ActionRunning = $Running; ActionCancellable = $Cancellable; ActionName = 'Write Health Report'
                Worker = [pscustomobject]@{ Name = 'synthetic worker' }
            }
            $writeStatus = {
                param([Parameter(Mandatory)][string]$Message, [string]$Tone = '', [AllowNull()][string]$Lead)
                $statusCalls.Add($Message)
            }
            $addHistory = {
                param(
                    [Parameter(Mandatory)][string]$Action,
                    [Parameter(Mandatory)][string]$Status,
                    [int]$RecordCount = 0,
                    [string]$Message,
                    [string]$Duration
                )
                $historyCalls.Add([pscustomobject]@{ Action = $Action; Status = $Status; Message = $Message })
            }
            $handler = . ([scriptblock]::Create($HandlerText))
            $closingArgs = New-Object System.ComponentModel.CancelEventArgs
            & $handler $null $closingArgs
            [pscustomobject]@{
                Cancel = $closingArgs.Cancel; Running = $state.ActionRunning; WorkerKept = ($null -ne $state.Worker)
                Status = $statusCalls.ToArray(); History = $historyCalls.ToArray()
            }
        }

        It 'keeps the window open while an action that cannot be cancelled runs' {
            $result = & $script:RwModule $script:ClosingRunner (Get-KNATGuiRwHandlerText -Ast $script:CoreAst -Target '$window' -Member 'Add_Closing') $true $false
            $result.Cancel | Should Be $true
            $result.Running | Should Be $true
            $result.WorkerKept | Should Be $true
            $result.Status[-1] | Should Be 'Write Health Report is still running and cannot be interrupted. Close the window after it finishes.'
            @($result.History).Count | Should Be 0
            Assert-MockCalled Close-KNATGuiActionWorker -ModuleName KNAT -Times 0 -Exactly -Scope It
        }

        It 'releases the worker of a cancellable action when the window closes' {
            $result = & $script:RwModule $script:ClosingRunner (Get-KNATGuiRwHandlerText -Ast $script:CoreAst -Target '$window' -Member 'Add_Closing') $true $true
            $result.Cancel | Should Be $false
            $result.Running | Should Be $false
            $result.WorkerKept | Should Be $false
            $result.History[0].Status | Should Be 'Cancelled'
            Assert-MockCalled Close-KNATGuiActionWorker -ModuleName KNAT -Times 1 -Exactly -Scope It
        }

        It 'closes without a worker call when no action runs' {
            $result = & $script:RwModule $script:ClosingRunner (Get-KNATGuiRwHandlerText -Ast $script:CoreAst -Target '$window' -Member 'Add_Closing') $false $false
            $result.Cancel | Should Be $false
            $result.WorkerKept | Should Be $true
            Assert-MockCalled Close-KNATGuiActionWorker -ModuleName KNAT -Times 0 -Exactly -Scope It
        }
    }

    Context 'Module surface' {
        It 'keeps the worker and display helpers private' {
            $exported = @((Get-Module -Name KNAT).ExportedFunctions.Keys)
            foreach ($name in @('ConvertTo-KNATGuiDisplayRow', 'Invoke-KNATGuiActionWork', 'New-KNATGuiActionWorker', 'Start-KNATGuiAction', 'Receive-KNATGuiAction', 'Stop-KNATGuiAction', 'Close-KNATGuiActionWorker')) {
                ($exported -contains $name) | Should Be $false
                $found = & $script:RwModule { param($n) [bool](Get-Command -Name $n -ErrorAction SilentlyContinue) } $name
                $found | Should Be $true
            }
            $exported.Count | Should Be 95
        }
    }
}

Describe 'KNAT 0.24.0 friendly result values and key columns' {
    BeforeAll { $script:FvModule = Import-Module (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'Source\KNAT\KNAT.psd1') -Force -PassThru }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    It 'shows sizes, dates, Yes/No and time spans in a readable form' {
        & $script:FvModule {
            (ConvertTo-KNATGuiFriendlyValue -Name 'TotalPhysicalMemoryBytes' -Value ([uint64]17179869184)) | Should BeExactly '16 GB'
            (ConvertTo-KNATGuiFriendlyValue -Name 'SizeBytes' -Value ([uint64]2000398934016)) | Should BeExactly '1.82 TB'
            (ConvertTo-KNATGuiFriendlyValue -Name 'EstimatedSizeKB' -Value 5120) | Should BeExactly '5 MB'
            (ConvertTo-KNATGuiFriendlyValue -Name 'FreeBytes' -Value 512) | Should BeExactly '512 bytes'
            (ConvertTo-KNATGuiFriendlyValue -Name 'Count' -Value 17179869184) | Should Be 17179869184
            (ConvertTo-KNATGuiFriendlyValue -Name 'Enabled' -Value $true) | Should BeExactly 'Yes'
            (ConvertTo-KNATGuiFriendlyValue -Name 'Loaded' -Value $false) | Should BeExactly 'No'
            (ConvertTo-KNATGuiFriendlyValue -Name 'Uptime' -Value ([timespan]::FromMinutes(2950))) | Should BeExactly '2 d 1 h 10 min'
            (ConvertTo-KNATGuiFriendlyValue -Name 'TimeCreated' -Value ([datetime]'2026-12-01 08:02:09')) | Should BeExactly '2026-12-01 08:02:09'
            (ConvertTo-KNATGuiFriendlyValue -Name 'Name' -Value 'Spooler') | Should BeExactly 'Spooler'
        }
    }
    It 'turns property names into short labels' {
        & $script:FvModule {
            (ConvertTo-KNATGuiFriendlyLabel -Name 'TotalPhysicalMemoryBytes') | Should BeExactly 'Total physical memory'
            (ConvertTo-KNATGuiFriendlyLabel -Name 'IPAddress') | Should BeExactly 'IP address'
            (ConvertTo-KNATGuiFriendlyLabel -Name 'lastLogon') | Should BeExactly 'Last logon'
            (ConvertTo-KNATGuiFriendlyLabel -Name 'OSVersion') | Should BeExactly 'OS version'
        }
    }
    It 'picks the key columns: status first, no bookkeeping, no column that is the same everywhere' {
        & $script:FvModule {
            $rows = @(
                [pscustomobject]@{ SchemaVersion = '1.0'; ComputerName = 'PC01'; Name = 'A'; Version = '1'; Description = 'long'; Status = 'OK'; Sid = 'S-1'; Empty = $null; Publisher = 'X' },
                [pscustomobject]@{ SchemaVersion = '1.0'; ComputerName = 'PC01'; Name = 'B'; Version = '2'; Description = 'long'; Status = 'Failed'; Sid = 'S-2'; Empty = $null; Publisher = 'Y' }
            )
            (@(Get-KNATGuiKeyColumn -Rows $rows -StatusColumn 'Status') -join ',') | Should BeExactly 'Status,Name,Version,Publisher'
            (@(Get-KNATGuiKeyColumn -Rows $rows -MaximumColumns 2) -join ',') | Should BeExactly 'Name,Version'
        }
    }
}

Describe 'KNAT 0.24.0 property sheet' {
    BeforeAll {
        $script:PsRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $script:PsModule = Import-Module (Join-Path $script:PsRoot 'Source\KNAT\KNAT.psd1') -Force -PassThru
    }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    It 'groups the fields of a computer summary into cards in a fixed order' {
        & $script:PsModule {
            $row = [pscustomobject]@{
                SchemaVersion = '1.0'; ComputerName = 'PC01'; OperatingSystem = 'Windows 11'; DisplayVersion = '24H2'; BuildNumber = '26100'
                UpdateBuildRevision = '4652'; LastBoot = '2026-12-01 07:00'; Uptime = '2 d'; Manufacturer = 'Contoso'; Model = 'M1'
                TotalPhysicalMemoryBytes = '16 GB'; SystemDrive = 'C:'; SystemDriveFreeBytes = '100 GB'; PrimaryIPAddress = '10.0.0.5'
                Empty = $null; Blank = ' '; CollectedAt = '2026-12-01 08:00'
            }
            $groups = @(Get-KNATGuiDetailGroup -Row $row)
            (@($groups | ForEach-Object { $_.Title }) -join ',') | Should BeExactly 'General,Windows,Hardware,Storage,Dates and times,Record'
            $byTitle = @{}
            foreach ($group in $groups) { $byTitle[$group.Title] = (@($group.Items | ForEach-Object { $_.Label }) -join ',') }
            # One network field does not earn a card: it joins General.
            $byTitle['General'] | Should BeExactly 'Computer name,Primary IP address'
            # "Update" must not be read as a date.
            $byTitle['Windows'] | Should BeExactly 'Operating system,Display version,Build number,Update build revision'
            $byTitle['Hardware'] | Should BeExactly 'Manufacturer,Model,Total physical memory'
            $byTitle['Storage'] | Should BeExactly 'System drive,System drive free'
            $byTitle['Dates and times'] | Should BeExactly 'Last boot,Uptime'
            $byTitle['Record'] | Should BeExactly 'Schema version,Collected at'
            @($groups | ForEach-Object { $_.Items } | Where-Object { $_.Label -match 'Empty|Blank' }).Count | Should Be 0
            (@($groups[0].Items)[0]).Value | Should BeExactly 'PC01'
        }
    }
    It 'names the version card Version when the row is not an operating system, and keeps a one-field Status card' {
        & $script:PsModule {
            $row = [pscustomobject]@{ DisplayName = 'App'; DisplayVersion = '1.2'; Architecture = 'x64'; Status = 'OK'; whenCreated = '2026-01-01'; lastLogon = '2026-02-02'; mail = 'a@example.test'; SamAccountName = 'operator1' }
            $groups = @(Get-KNATGuiDetailGroup -Row $row)
            (@($groups | ForEach-Object { $_.Title }) -join ',') | Should BeExactly 'General,Status,Version,Users and accounts,Dates and times'
            @($groups | Where-Object { $_.Title -eq 'Status' })[0].Items.Count | Should Be 1
            (@(@($groups | Where-Object { $_.Title -eq 'Dates and times' })[0].Items | ForEach-Object { $_.Label }) -join ',') | Should BeExactly 'When created,Last logon'
        }
    }
    It 'returns nothing for a missing row or a value that is not an object' {
        & $script:PsModule {
            @(Get-KNATGuiDetailGroup -Row $null).Count | Should Be 0
            @(Get-KNATGuiDetailGroup -Row 'text').Count | Should Be 0
            @(Split-KNATGuiDetailGroup -Group @() -ColumnCount 3).Count | Should Be 0
        }
    }
    It 'lays groups out in columns in reading order and keeps every field' {
        & $script:PsModule {
            $make = { param([string]$Title, [int]$Count) [pscustomobject]@{ Title = $Title; Items = @(1..$Count | ForEach-Object { [pscustomobject]@{ Label = "$Title$_"; Value = "$_" } }) } }
            $groups = @((& $make 'A' 2), (& $make 'B' 6), (& $make 'C' 5), (& $make 'D' 4), (& $make 'E' 2), (& $make 'F' 3))
            $one = @(Split-KNATGuiDetailGroup -Group $groups -ColumnCount 1)
            $one.Count | Should Be 1
            (@($one[0].Cards | ForEach-Object { $_.Title }) -join ',') | Should BeExactly 'A,B,C,D,E,F'
            $three = @(Split-KNATGuiDetailGroup -Group $groups -ColumnCount 3)
            $three.Count | Should Be 3
            (@($three | ForEach-Object { (@($_.Cards | ForEach-Object { $_.Title }) -join '+') }) -join ' | ') | Should BeExactly 'A+B | C+D | E+F'
            @($three | ForEach-Object { $_.Cards } | ForEach-Object { $_.Items }).Count | Should Be 22
            # Fewer groups than columns: no empty column.
            @(Split-KNATGuiDetailGroup -Group @((& $make 'A' 2), (& $make 'B' 2)) -ColumnCount 4).Count | Should Be 2
        }
    }
    It 'cuts a tall group across columns and joins parts that share a column' {
        & $script:PsModule {
            $make = { param([string]$Title, [int]$Count) [pscustomobject]@{ Title = $Title; Items = @(1..$Count | ForEach-Object { [pscustomobject]@{ Label = "$Title$_"; Value = "$_" } }) } }
            $columns = @(Split-KNATGuiDetailGroup -Group @((& $make 'General' 4), (& $make 'Hardware' 20)) -ColumnCount 3)
            $columns.Count | Should Be 3
            $titles = @($columns | ForEach-Object { $_.Cards } | ForEach-Object { $_.Title })
            ($titles -join ',') | Should BeExactly 'General,Hardware,Hardware (continued),Hardware (continued)'
            (@($columns | ForEach-Object { $_.Cards } | ForEach-Object { $_.Items } | ForEach-Object { $_.Label }) -join ',') | Should BeExactly ((@(1..4 | ForEach-Object { "General$_" }) + @(1..20 | ForEach-Object { "Hardware$_" })) -join ',')
            $narrow = @(Split-KNATGuiDetailGroup -Group @((& $make 'General' 7), (& $make 'Status' 11)) -ColumnCount 2)
            (@($narrow | ForEach-Object { (@($_.Cards | ForEach-Object { '{0}:{1}' -f $_.Title, @($_.Items).Count }) -join '+') }) -join ' | ') | Should BeExactly 'General:7 | Status:11'
        }
    }
    It 'shows percentages with a sign' {
        & $script:PsModule {
            (ConvertTo-KNATGuiFriendlyValue -Name 'SystemDriveFreePercent' -Value 30.2449) | Should BeExactly '30.2%'
            (ConvertTo-KNATGuiFriendlyValue -Name 'FreePercent' -Value 45) | Should BeExactly '45%'
            (ConvertTo-KNATGuiFriendlyValue -Name 'Percent' -Value 'n/a') | Should BeExactly 'n/a'
        }
    }
    It 'puts the cards under the table, with a Details switch and compact rows' {
        $xamlText = [IO.File]::ReadAllText((Join-Path $script:PsRoot 'Source\KNAT\UI\MainWindow.xaml'))
        [xml]$xaml = $xamlText
        $ns = New-Object Xml.XmlNamespaceManager $xaml.NameTable
        $ns.AddNamespace('p', 'http://schemas.microsoft.com/winfx/2006/xaml/presentation')
        $ns.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
        $panel = $xaml.SelectSingleNode("//p:Border[@x:Name='ResultDetailPanel']", $ns)
        $panel | Should Not BeNullOrEmpty
        $panel.GetAttribute('Grid.Row') | Should BeExactly '1'
        $xaml.SelectSingleNode("//p:RowDefinition[@x:Name='ResultTableRow']", $ns) | Should Not BeNullOrEmpty
        $xaml.SelectSingleNode("//p:RowDefinition[@x:Name='ResultDetailRow']", $ns) | Should Not BeNullOrEmpty
        $xaml.SelectSingleNode("//*[@x:Name='ResultTableColumn']", $ns) | Should BeNullOrEmpty
        $details = $xaml.SelectSingleNode("//p:CheckBox[@x:Name='ResultDetailsCheckBox']", $ns)
        $details.GetAttribute('IsChecked') | Should BeExactly 'True'
        $details.GetAttribute('AutomationProperties.Name') | Should Not BeNullOrEmpty
        $list = $xaml.SelectSingleNode("//p:ItemsControl[@x:Name='ResultDetailList']", $ns)
        $list.SelectSingleNode('.//p:UniformGrid[@Rows="1"]', $ns) | Should Not BeNullOrEmpty
        $list.SelectSingleNode('.//p:ItemsControl[@ItemsSource="{Binding Cards}"]', $ns) | Should Not BeNullOrEmpty
        $list.SelectSingleNode('.//p:ItemsControl[@ItemsSource="{Binding Items}"]', $ns) | Should Not BeNullOrEmpty
        $gridStyle = $xaml.SelectSingleNode("//p:Style[@TargetType='DataGrid' and not(@x:Key)]", $ns)
        $gridStyle.SelectSingleNode("p:Setter[@Property='RowHeight']", $ns).GetAttribute('Value') | Should BeExactly '22'
        $core = [IO.File]::ReadAllText((Join-Path $script:PsRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $core | Should Match 'Get-KNATGuiDetailGroup -Row'
        $core | Should Match 'Split-KNATGuiDetailGroup -Group'
    }
}
