param(
    [Parameter(Mandatory)][string]$PackageRoot,
    [Parameter(Mandatory)][string]$OutputPath,
    [string]$ScreenshotPath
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
        $ok = New-KNATTargetResult -OperationId $id -FunctionName 'Get-KNATComputerSummary' -Target 'PC01' -ReadOnly -Succeeded $true -Status Succeeded -Data ([pscustomobject]@{ Name='PC01'; Model='Synthetic' })
        $null = Save-KNATTargetResult -TargetResult $ok -OperationRoot $Root
        $err = New-KNATErrorRecord -Category Authorization -Summary 'Access is denied.' -Target 'PC02'
        $bad = New-KNATTargetResult -OperationId $id -FunctionName 'Get-KNATComputerSummary' -Target 'PC02' -ReadOnly -Succeeded $false -Status Failed -Error $err
        $null = Save-KNATTargetResult -TargetResult $bad -OperationRoot $Root
    }
} $global:HarnessRoot

$global:HarnessLog = New-Object 'System.Collections.Generic.List[object]'
$global:HarnessScreenshot = $ScreenshotPath
$global:HarnessDone = $false

$handler = [System.Windows.RoutedEventHandler]{
    param($sender, $eventArgs)
    if ($global:HarnessDone) { return }
    $global:HarnessDone = $true
    $global:HarnessWindow = $sender
    $null = $global:HarnessWindow.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::ContextIdle, [Action]{
        $window = $global:HarnessWindow
        $c = @{}
        foreach ($n in @('WorkspaceTabControl','OperationsWorkspaceTabItem','OperationsRootTextBox','OperationsTailTextBox','OperationsFunctionTextBox','OperationsStatusComboBox','OperationsRefreshButton','OperationsDataGrid','OperationsOperationIdTextBox','OperationsDetailButton','OperationsProgressButton','OperationsProgressHistoryButton','OperationsResultsButton','OperationsStatusText','ResultDataGrid','OutputTextBox','HistoryDataGrid','StatusText','ExportButton')) {
            $c[$n] = $window.FindName($n)
        }
        $click = { param($b) $b.RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
        $snap = {
            param($Step)
            $global:HarnessLog.Add([pscustomobject]@{
                Step              = $Step
                OperationsRows    = $c.OperationsDataGrid.Items.Count
                SelectedId        = [string]$c.OperationsOperationIdTextBox.Text
                DetailEnabled     = [bool]$c.OperationsDetailButton.IsEnabled
                RefreshEnabled    = [bool]$c.OperationsRefreshButton.IsEnabled
                ResultRows        = $c.ResultDataGrid.Items.Count
                HistoryRows       = $c.HistoryDataGrid.Items.Count
                ExportEnabled     = [bool]$c.ExportButton.IsEnabled
                Status            = [string]$c.StatusText.Text
                OperationsStatus  = [string]$c.OperationsStatusText.Text
                JsonHead          = ([string]$c.OutputTextBox.Text).Substring(0, [Math]::Min(160, ([string]$c.OutputTextBox.Text).Length))
            })
        }
        try {
            $c.WorkspaceTabControl.SelectedItem = $c.OperationsWorkspaceTabItem
            & $snap 'Initial'
            $c.OperationsRootTextBox.Text = $global:HarnessRoot
            $c.OperationsTailTextBox.Text = '2'
            & $click $c.OperationsRefreshButton
            & $snap 'List tail 2'
            $c.OperationsTailTextBox.Text = '100'
            & $click $c.OperationsRefreshButton
            & $snap 'List tail 100'
            $c.OperationsDataGrid.SelectedIndex = 1
            & $snap 'Select row 2'
            & $click $c.OperationsDetailButton
            & $snap 'Detail'
            & $click $c.OperationsProgressButton
            & $snap 'Current progress'
            $c.OperationsTailTextBox.Text = '3'
            & $click $c.OperationsProgressHistoryButton
            & $snap 'Progress history tail 3'
            & $click $c.OperationsResultsButton
            & $snap 'Target results'
            $c.OperationsStatusComboBox.SelectedIndex = 3
            & $click $c.OperationsRefreshButton
            & $snap 'Filter status Failed'
            $c.OperationsStatusComboBox.SelectedIndex = 0
            $c.OperationsTailTextBox.Text = 'abc'
            & $click $c.OperationsRefreshButton
            & $snap 'Invalid tail'
            $c.OperationsTailTextBox.Text = '100'
            $c.OperationsRootTextBox.Text = ([string][char]92 + [char]92 + 'server\share\ops')
            & $click $c.OperationsRefreshButton
            & $snap 'UNC root'
            $c.OperationsRootTextBox.Text = $global:HarnessRoot
            $c.OperationsOperationIdTextBox.Text = 'not-a-guid'
            & $snap 'Typed invalid ID'
            $c.OperationsOperationIdTextBox.Text = [guid]::NewGuid().ToString()
            & $click $c.OperationsDetailButton
            & $snap 'Unknown ID detail'
            & $click $c.OperationsRefreshButton
            $c.OperationsDataGrid.SelectedIndex = 0
            & $click $c.OperationsResultsButton
            & $snap 'Final view'
        }
        catch {
            $global:HarnessLog.Add([pscustomobject]@{ Step = 'HARNESS ERROR'; Status = $_.Exception.Message; OperationsStatus = $_.ScriptStackTrace })
        }
        if ([string]::IsNullOrWhiteSpace($global:HarnessScreenshot)) {
            $window.Close()
            return
        }
        $window.Topmost = $true
        $window.Activate() | Out-Null
        $global:HarnessTimer = New-Object System.Windows.Threading.DispatcherTimer
        $global:HarnessTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
        $global:HarnessTimer.Add_Tick({
            $global:HarnessTimer.Stop()
            $w = $global:HarnessWindow
            try {
                $content = $w.Content
                $content.UpdateLayout()
                $width = [double]$content.ActualWidth + 36
                $height = [double]$content.ActualHeight + 36
                $visual = New-Object System.Windows.Media.DrawingVisual
                $context = $visual.RenderOpen()
                $context.DrawRectangle((New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(0xF3,0xF4,0xF6))), $null, (New-Object System.Windows.Rect 0, 0, $width, $height))
                $brush = New-Object System.Windows.Media.VisualBrush $content
                $brush.Stretch = [System.Windows.Media.Stretch]::None
                $context.DrawRectangle($brush, $null, (New-Object System.Windows.Rect 18, 18, $content.ActualWidth, $content.ActualHeight))
                $context.Close()
                $bitmap = New-Object System.Windows.Media.Imaging.RenderTargetBitmap ([int]$width), ([int]$height), 96, 96, ([System.Windows.Media.PixelFormats]::Pbgra32)
                $bitmap.Render($visual)
                $encoder = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
                $encoder.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
                $stream = [IO.File]::Create($global:HarnessScreenshot)
                try { $encoder.Save($stream) } finally { $stream.Dispose() }
            }
            catch {
                $global:HarnessLog.Add([pscustomobject]@{ Step = 'SCREENSHOT ERROR'; Status = $_.Exception.Message })
            }
            finally {
                $w.Close()
            }
        })
        $global:HarnessTimer.Start()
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
