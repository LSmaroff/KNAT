# Measures the Operations tab layout of a KNAT MainWindow.xaml without showing a window.
# The root element is detached from the Window and laid out at the requested client size,
# so the result does not depend on this machine's screen size (a shown window is clamped
# to the screen and to MinWidth/MinHeight).
# Usage: powershell -STA -File measure-operations-layout.ps1 -XamlPath <path> [-Width 1240] [-Height 860] [-Rows 7] [-Tab Operations]
param([Parameter(Mandatory)][string]$XamlPath, [int]$Width = 1240, [int]$Height = 860, [int]$Rows = 7, [string]$Tab = 'Operations')
Set-StrictMode -Version Latest
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
[xml]$xaml = [IO.File]::ReadAllText($XamlPath)
$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$find = { param($n) $window.FindName($n) }
$rootElement = $window.Content
$window.Content = $null
foreach ($key in @($window.Resources.Keys)) { $rootElement.Resources[$key] = $window.Resources[$key] }
$border = New-Object Windows.Controls.Border
$border.Background = $window.Background
$border.Child = $rootElement
# Approximate non-client chrome of a standard window: 16 px wide, 39 px tall.
$client = New-Object Windows.Size ($Width - 16), ($Height - 39)
$layout = { $border.Measure($client); $border.Arrange((New-Object Windows.Rect 0, 0, $client.Width, $client.Height)); $border.UpdateLayout() }
$tabControl = & $find 'WorkspaceTabControl'
$tabItem = @($tabControl.Items | Where-Object { [string]$_.Header -like "$Tab*" })[0]
if ($null -eq $tabItem) { throw "Tab not found: $Tab" }
$tabControl.SelectedItem = $tabItem
& $layout
$out = [ordered]@{ Size = "${Width}x${Height}"; Client = "$($client.Width)x$($client.Height)"; Tab = [string]$tabItem.Header; Rows = $Rows }
if ($Tab -eq 'Operations') {
    $header = (& $find 'OperationsRootTextBox').Parent
    $labels = @($header.Children | Where-Object { $_ -is [Windows.Controls.TextBlock] })
    $inputs = @('OperationsRootTextBox','OperationsTailTextBox','OperationsFunctionTextBox','OperationsStatusComboBox') | ForEach-Object { & $find $_ }
    $out.Alignment = @(for ($i = 0; $i -lt 4; $i++) {
        $l = $labels[$i].TranslatePoint((New-Object Windows.Point 0,0), $header); $c = $inputs[$i].TranslatePoint((New-Object Windows.Point 0,0), $header)
        '{0}: labelX={1:0} inputX={2:0} inputW={3:0} delta={4:0}' -f $labels[$i].Text, $l.X, $c.X, $inputs[$i].ActualWidth, ($l.X - $c.X)
    })
    $items = New-Object System.Collections.ObjectModel.ObservableCollection[object]
    if ($Rows -gt 0) { 1..$Rows | ForEach-Object { $items.Add([pscustomobject]@{ OperationId=[guid]::NewGuid().ToString(); Function='Get-KNATComputerSummary'; Status='Completed'; StartTime=(Get-Date) }) } }
    (& $find 'OperationsDataGrid').ItemsSource = $items
}
$res = New-Object System.Collections.ObjectModel.ObservableCollection[object]
1..20 | ForEach-Object { $res.Add([pscustomobject]@{ Name="Row $_"; Value=$_ }) }
$grid = & $find 'ResultDataGrid'
$grid.ItemsSource = $res
& $layout; & $layout
if ($Tab -eq 'Operations') {
    $out.OperationsGridHeight = [int](& $find 'OperationsDataGrid').ActualHeight
    $idBox = & $find 'OperationsOperationIdTextBox'; $resultsButton = & $find 'OperationsResultsButton'; $detailButton = & $find 'OperationsDetailButton'
    $out.OperationIdBoxHeight = [int]$idBox.ActualHeight
    $out.ActionButtonsOneLine = ([int]$resultsButton.TranslatePoint((New-Object Windows.Point 0,0), $idBox.Parent).Y -eq [int]$detailButton.TranslatePoint((New-Object Windows.Point 0,0), $idBox.Parent).Y)
}
$out.WorkspaceTabHeight = [int]$tabControl.ActualHeight
$out.ResultDataGridHeight = [int]$grid.ActualHeight
$container = $grid.ItemContainerGenerator.ContainerFromIndex(0)
$rowHeight = if ($null -ne $container) { $container.ActualHeight } else { 0 }
$out.ResultRowHeight = [Math]::Round($rowHeight, 1)
$out.ResultVisibleRowsApprox = if ($rowHeight -gt 0) { [Math]::Max(0, [Math]::Floor(($grid.ActualHeight - 24) / $rowHeight)) } else { 0 }
[pscustomobject]$out | ConvertTo-Json -Depth 3