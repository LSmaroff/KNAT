param([string]$XamlPath, [int]$Width = 1240, [int]$Height = 860, [string]$Tab = 'Endpoint', [string]$Out, [int]$Rows = 20)
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
[xml]$xaml = [IO.File]::ReadAllText($XamlPath)
$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$root = $window.Content; $window.Content = $null
foreach ($key in @($window.Resources.Keys)) { $root.Resources[$key] = $window.Resources[$key] }
$border = New-Object Windows.Controls.Border; $border.Background = $window.Background; $border.Child = $root
$tc = $window.FindName('WorkspaceTabControl')
$ti = @($tc.Items | Where-Object { [string]$_.Header -like "$Tab*" })[0]; $tc.SelectedItem = $ti
$res = New-Object System.Collections.ObjectModel.ObservableCollection[object]
if ($Rows -gt 0) { 1..$Rows | ForEach-Object { $res.Add([pscustomobject]@{ ComputerName="PC$_"; Status='Completed'; Name="Row $_"; Value=$_ }) } }
$window.FindName('ResultDataGrid').ItemsSource = $res
$client = New-Object Windows.Size ($Width - 16), ($Height - 39)
$win = New-Object Windows.Window
$win.WindowStyle = 'None'; $win.ShowInTaskbar = $false; $win.ShowActivated = $false
$win.Left = -30000; $win.Top = -30000; $win.SizeToContent = 'Manual'; $win.Width = 10; $win.Height = 10
$host2 = New-Object Windows.Controls.Canvas; $win.Content = $host2
$border.Width = $client.Width; $border.Height = $client.Height
$null = $host2.Children.Add($border)
$win.Add_ContentRendered({
  $border.Measure($client); $border.Arrange((New-Object Windows.Rect 0,0,$client.Width,$client.Height)); $border.UpdateLayout()
  $win.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Background)
  $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$client.Width), ([int]$client.Height), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
  $bmp.Render($border)
  $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
  $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
  $fs = [IO.File]::Create($Out); $enc.Save($fs); $fs.Close()
  $win.Close()
})
$null = $win.ShowDialog()
"saved $Out"
