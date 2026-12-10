# Real-window harness for the KNAT 0.20.0 GUI (asynchronous actions).
# Opens the actual MainWindow, drives it in code, waits for background actions to finish, and
# writes what the controls showed at each step to JSON. Uses synthetic local operation records;
# the only live query is Computer Summary of the local computer ('.').
# Usage: pwsh -STA -File gui-harness.ps1 -PackageRoot <tree> -OutputPath <json>
param(
    [Parameter(Mandatory)][string]$PackageRoot,
    [Parameter(Mandatory)][string]$OutputPath
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$manifest = Join-Path $PackageRoot 'Source\KNAT\KNAT.psd1'
$mod = Import-Module $manifest -Force -PassThru
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$global:HarnessRoot = Join-Path ([IO.Path]::GetTempPath()) ('KNAT-GuiHarness-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $global:HarnessRoot -Force
& $mod {
    param($Root)
    $start = [datetime]::Now.AddHours(-3)
    foreach ($i in 1..3) {
        $id = [guid]::NewGuid()
        $status = @('Completed', 'CompletedWithErrors', 'Failed')[$i - 1]
        $op = New-KNATOperation -FunctionName 'Get-KNATComputerSummary' -Category Inventory -ReadOnly -OperationId $id `
            -StartTime $start.AddMinutes($i * 10) -EndTime $start.AddMinutes($i * 10 + 2) -TargetCount 2 -CompletedCount 2 `
            -SucceededCount 1 -FailedCount 1 -Status $status
        $null = Save-KNATOperationRecord -Operation $op -OperationRoot $Root
        foreach ($step in 1..4) {
            $p = New-KNATProgressEvent -OperationId $id -FunctionName 'Get-KNATComputerSummary' -TotalCount 4 -CompletedCount $step -SucceededCount $step -Message "Step $step"
            $null = Save-KNATProgressEvent -ProgressEvent $p -OperationRoot $Root
        }
        $ok = New-KNATTargetResult -OperationId $id -FunctionName 'Get-KNATComputerSummary' -Target 'PC01' -ReadOnly -Succeeded $true -Status Succeeded -Data ([pscustomobject]@{ Name='PC01'; Model='Synthetic'; Disks=@('C:','D:'); Detail=[pscustomobject]@{ Ram=16 } })
        $null = Save-KNATTargetResult -TargetResult $ok -OperationRoot $Root
        $err = New-KNATErrorRecord -Category Authorization -Summary 'Access is denied.' -Target 'PC02'
        $bad = New-KNATTargetResult -OperationId $id -FunctionName 'Get-KNATComputerSummary' -Target 'PC02' -ReadOnly -Succeeded $false -Status Failed -Error $err
        $null = Save-KNATTargetResult -TargetResult $bad -OperationRoot $Root
    }
} $global:HarnessRoot

$global:HarnessLog = New-Object 'System.Collections.Generic.List[object]'
$global:HarnessDone = $false

$handler = [System.Windows.RoutedEventHandler]{
    param($sender, $eventArgs)
    if ($global:HarnessDone) { return }
    $global:HarnessDone = $true
    $global:HarnessWindow = $sender
    $null = $global:HarnessWindow.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::ContextIdle, [Action]{
        $window = $global:HarnessWindow
        $c = @{}
        foreach ($n in @('WorkspaceTabControl','OperationsWorkspaceTabItem','OperationsRootTextBox','OperationsTailTextBox','OperationsFunctionTextBox',
                         'OperationsStatusComboBox','OperationsRefreshButton','OperationsDataGrid','OperationsOperationIdTextBox','OperationsDetailButton',
                         'OperationsProgressButton','OperationsProgressHistoryButton','OperationsResultsButton','OperationsStatusText','ResultDataGrid',
                         'OutputTextBox','HistoryDataGrid','StatusText','ExportButton','ClearButton','SummaryButton','TargetTextBox','CancelActionButton',
                         'ActionProgressBar','ResultSummaryText','DirectoryQueryTextBox','HealthReportPathTextBox','EndpointInventoryKindComboBox',
                         'EndpointFilterTextBox','EndpointProtocolComboBox','EndpointLookbackDaysTextBox','DirectoryReportKindComboBox',
                         'DirectoryInactiveDaysTextBox','DirectoryReportQueryTextBox','HealthAssessmentKindComboBox','HealthMaximumHotFixesTextBox')) {
            $c[$n] = $window.FindName($n)
        }
        $click = { param($b) $b.RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
        $pump = { $window.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Background) }
        $isBusy = { $c.ActionProgressBar.Visibility -eq [System.Windows.Visibility]::Visible }
        $waitIdle = {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            while ((& $isBusy) -and $sw.Elapsed.TotalSeconds -lt 90) { & $pump; Start-Sleep -Milliseconds 15 }
            & $pump
            return [int]$sw.ElapsedMilliseconds
        }
        $pressEnter = {
            param($element)
            $source = [System.Windows.PresentationSource]::FromVisual($element)
            $keyArgs = New-Object System.Windows.Input.KeyEventArgs ([System.Windows.Input.Keyboard]::PrimaryDevice, $source, 0, [System.Windows.Input.Key]::Return)
            $keyArgs.RoutedEvent = [System.Windows.Input.Keyboard]::KeyDownEvent
            $element.RaiseEvent($keyArgs)
        }
        $lastHistory = {
            $items = @($c.HistoryDataGrid.ItemsSource | Where-Object { $null -ne $_ })
            if ($items.Count -eq 0) { return '' }
            $h = $items[$items.Count - 1]; return ('{0}: {1}' -f $h.Action, $h.Status)
        }
        $snap = {
            param($Step, [hashtable]$Extra)
            $entry = [ordered]@{
                Step             = $Step
                OperationsRows   = $c.OperationsDataGrid.Items.Count
                SelectedId       = [string]$c.OperationsOperationIdTextBox.Text
                DetailEnabled    = [bool]$c.OperationsDetailButton.IsEnabled
                ResultRows       = $c.ResultDataGrid.Items.Count
                ResultColumns    = (@($c.ResultDataGrid.Columns | ForEach-Object { [string]$_.Header }) -join ',')
                HistoryRows      = @($c.HistoryDataGrid.ItemsSource | Where-Object { $null -ne $_ }).Count
                LastHistory      = (& $lastHistory)
                ExportEnabled    = [bool]$c.ExportButton.IsEnabled
                Busy             = (& $isBusy)
                Status           = [string]$c.StatusText.Text
                OperationsStatus = [string]$c.OperationsStatusText.Text
                ResultSummary    = [string]$c.ResultSummaryText.Text
                JsonHead         = ([string]$c.OutputTextBox.Text).Substring(0, [Math]::Min(120, ([string]$c.OutputTextBox.Text).Length))
            }
            if ($null -ne $Extra) { foreach ($k in $Extra.Keys) { $entry[$k] = $Extra[$k] } }
            $global:HarnessLog.Add([pscustomobject]$entry)
        }
        $isMarked = { param($control) $control.ReadLocalValue([System.Windows.Controls.Control]::BorderBrushProperty) -ne [System.Windows.DependencyProperty]::UnsetValue }
        try {
            & $snap 'Initial'

            # 1. First action, cancelled at once (cancel lands during worker start-up).
            & $click $c.SummaryButton
            $busyAfterClick = (& $isBusy)
            $cancelVisible = ($c.CancelActionButton.Visibility -eq [System.Windows.Visibility]::Visible)
            & $click $c.CancelActionButton
            $waited = & $waitIdle
            & $snap 'Summary cancelled' @{ BusyRightAfterClick = $busyAfterClick; CancelVisible = $cancelVisible; WaitMs = $waited }

            # 2. Summary runs; a 25 ms dispatcher timer measures UI-thread responsiveness meanwhile.
            $global:Ticks = New-Object 'System.Collections.Generic.List[double]'
            $probe = New-Object System.Windows.Threading.DispatcherTimer ([System.Windows.Threading.DispatcherPriority]::Normal)
            $probe.Interval = [TimeSpan]::FromMilliseconds(25)
            $probeWatch = [Diagnostics.Stopwatch]::StartNew()
            $probe.Add_Tick({ $global:Ticks.Add($probeWatch.Elapsed.TotalMilliseconds) })
            $probe.Start()
            & $click $c.SummaryButton
            $waited = & $waitIdle
            $probe.Stop()
            $gaps = @(for ($i = 1; $i -lt $global:Ticks.Count; $i++) { $global:Ticks[$i] - $global:Ticks[$i - 1] })
            $maxGap = if ($gaps.Count -gt 0) { [int](($gaps | Measure-Object -Maximum).Maximum) } else { -1 }
            & $snap 'Summary completed' @{ WaitMs = $waited; UiTicksDuringAction = $global:Ticks.Count; MaxUiGapMs = $maxGap }

            # 2b. Same action again (warm), and the UI-thread cost of re-binding the Table rows.
            $global:Ticks.Clear(); $probeWatch.Restart(); $probe.Start()
            & $click $c.SummaryButton
            $waited = & $waitIdle
            $probe.Stop()
            $gaps = @(for ($i = 1; $i -lt $global:Ticks.Count; $i++) { $global:Ticks[$i] - $global:Ticks[$i - 1] })
            $maxGap = if ($gaps.Count -gt 0) { [int](($gaps | Measure-Object -Maximum).Maximum) } else { -1 }
            $rows = @($c.ResultDataGrid.ItemsSource)
            $bind = [Diagnostics.Stopwatch]::StartNew()
            $c.ResultDataGrid.ItemsSource = $null
            $c.ResultDataGrid.ItemsSource = $rows
            $c.ResultDataGrid.UpdateLayout()
            $bindMs = [int]$bind.ElapsedMilliseconds
            & $snap 'Summary again' @{ WaitMs = $waited; UiTicksDuringAction = $global:Ticks.Count; MaxUiGapMs = $maxGap; RebindMs = $bindMs }

            # 3. Operations workspace.
            $c.WorkspaceTabControl.SelectedItem = $c.OperationsWorkspaceTabItem
            $c.OperationsRootTextBox.Text = $global:HarnessRoot
            $c.OperationsTailTextBox.Text = '2'
            & $click $c.OperationsRefreshButton; $null = & $waitIdle
            & $snap 'List tail 2'
            $c.OperationsTailTextBox.Text = '100'
            & $click $c.OperationsRefreshButton; $null = & $waitIdle
            & $snap 'List tail 100'
            $historyBeforeSelect = $c.HistoryDataGrid.Items.Count
            $c.OperationsDataGrid.SelectedIndex = 1
            & $pump
            & $snap 'Select row 2' @{ HistoryUnchanged = ($historyBeforeSelect -eq $c.HistoryDataGrid.Items.Count); BusyAfterSelect = (& $isBusy) }
            & $click $c.OperationsDetailButton; $null = & $waitIdle
            & $snap 'Detail'
            & $click $c.OperationsProgressButton; $null = & $waitIdle
            & $snap 'Current progress'
            $c.OperationsTailTextBox.Text = '3'
            & $click $c.OperationsProgressHistoryButton; $null = & $waitIdle
            & $snap 'Progress history tail 3'
            & $click $c.OperationsResultsButton; $null = & $waitIdle
            & $snap 'Target results'
            $c.OperationsStatusComboBox.SelectedIndex = 3
            & $click $c.OperationsRefreshButton; $null = & $waitIdle
            & $snap 'Filter status Failed'
            $rowsBefore = $c.ResultDataGrid.Items.Count
            $c.OperationsStatusComboBox.SelectedIndex = 0
            $c.OperationsTailTextBox.Text = 'abc'
            & $click $c.OperationsRefreshButton; $null = & $waitIdle
            & $snap 'Invalid tail' @{ RowsKept = ($rowsBefore -eq $c.ResultDataGrid.Items.Count); TailMarked = (& $isMarked $c.OperationsTailTextBox); TailFocused = [bool]$c.OperationsTailTextBox.IsKeyboardFocusWithin; TailToolTip = [string]$c.OperationsTailTextBox.ToolTip }
            $c.OperationsTailTextBox.Text = '100'
            & $snap 'Tail corrected' @{ TailMarked = (& $isMarked $c.OperationsTailTextBox) }
            $c.OperationsRootTextBox.Text = ([string][char]92 + [char]92 + 'server\share\ops')
            & $click $c.OperationsRefreshButton; $null = & $waitIdle
            & $snap 'UNC root' @{ RootMarked = (& $isMarked $c.OperationsRootTextBox) }
            $c.OperationsRootTextBox.Text = $global:HarnessRoot
            $c.OperationsOperationIdTextBox.Text = 'not-a-guid'
            & $pump
            & $snap 'Typed invalid ID'
            $c.OperationsOperationIdTextBox.Text = [guid]::NewGuid().ToString()
            & $click $c.OperationsDetailButton; $null = & $waitIdle
            & $snap 'Unknown ID detail'
            & $click $c.OperationsRefreshButton; $null = & $waitIdle
            $c.OperationsDataGrid.SelectedIndex = 0
            & $pressEnter $c.OperationsOperationIdTextBox; $null = & $waitIdle
            & $snap 'Enter on operation ID runs Show Detail'

            # 4. Keyboard: Enter on an empty directory query is rejected inline (no directory query
            #    is sent); Enter in the health-report path does nothing.
            $c.WorkspaceTabControl.SelectedIndex = 2
            & $pump
            $c.DirectoryQueryTextBox.Text = ''
            & $pressEnter $c.DirectoryQueryTextBox; $null = & $waitIdle
            & $snap 'Enter on empty directory query' @{ QueryMarked = (& $isMarked $c.DirectoryQueryTextBox) }
            $statusBefore = [string]$c.StatusText.Text
            $c.WorkspaceTabControl.SelectedIndex = 1
            & $pump
            $c.HealthReportPathTextBox.Text = 'C:\temp\x.json'
            & $pressEnter $c.HealthReportPathTextBox; & $pump
            & $snap 'Enter in health report path' @{ StatusUnchanged = ($statusBefore -eq [string]$c.StatusText.Text); Busy = (& $isBusy) }

            # 5. Inputs that apply to the selected view.
            $kinds = [ordered]@{}
            foreach ($tag in @('OperatingSystem', 'Process', 'NetworkConnection', 'LogonEvent')) {
                $item = @($c.EndpointInventoryKindComboBox.Items | Where-Object { [string]$_.Tag -eq $tag })[0]
                $c.EndpointInventoryKindComboBox.SelectedItem = $item
                $kinds[$tag] = 'filter={0} protocol={1} days={2}' -f $c.EndpointFilterTextBox.IsEnabled, $c.EndpointProtocolComboBox.IsEnabled, $c.EndpointLookbackDaysTextBox.IsEnabled
            }
            foreach ($tag in @('OrganizationalUnit', 'StaleAccount')) {
                $item = @($c.DirectoryReportKindComboBox.Items | Where-Object { [string]$_.Tag -eq $tag })[0]
                $c.DirectoryReportKindComboBox.SelectedItem = $item
                $kinds["Report:$tag"] = 'query={0} inactiveDays={1}' -f $c.DirectoryReportQueryTextBox.IsEnabled, $c.DirectoryInactiveDaysTextBox.IsEnabled
            }
            foreach ($tag in @('Consolidated', 'ConfigMgr')) {
                $item = @($c.HealthAssessmentKindComboBox.Items | Where-Object { [string]$_.Tag -eq $tag })[0]
                $c.HealthAssessmentKindComboBox.SelectedItem = $item
                $kinds["Health:$tag"] = 'hotfixes={0}' -f $c.HealthMaximumHotFixesTextBox.IsEnabled
            }
            & $snap 'Contextual inputs' @{ Inputs = ($kinds.GetEnumerator() | ForEach-Object { '{0}: {1}' -f $_.Key, $_.Value }) -join ' | ' }

            & $click $c.ClearButton; & $pump
            & $snap 'Cleared'
        }
        catch {
            $global:HarnessLog.Add([pscustomobject]@{ Step = 'HARNESS ERROR'; Status = $_.Exception.Message; OperationsStatus = $_.ScriptStackTrace })
        }
        $window.Close()
    })
}
[System.Windows.EventManager]::RegisterClassHandler([System.Windows.Window], [System.Windows.FrameworkElement]::LoadedEvent, $handler)

$session = & $mod {
    $configuration = Get-KNATConfiguration -DoNotUpdateLastValid
    Show-KNATMainWindowCore -XamlPath (Join-Path $script:KNATModuleRoot 'UI\MainWindow.xaml') -VersionText 'KNAT harness' -IdentityText 'harness' -Configuration $configuration
}
[pscustomobject]@{
    Host     = "$($PSVersionTable.PSVersion) $($PSVersionTable.PSEdition)"
    Session  = $session
    Steps    = @($global:HarnessLog.ToArray())
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding UTF8
Remove-Item -LiteralPath $global:HarnessRoot -Recurse -Force -ErrorAction SilentlyContinue
