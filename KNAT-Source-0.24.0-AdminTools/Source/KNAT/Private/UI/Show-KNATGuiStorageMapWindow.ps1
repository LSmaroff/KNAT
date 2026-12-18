function Show-KNATGuiStorageMapWindow {
    <#
    .SYNOPSIS
        Opens the storage map of a drive in its own window.

    .DESCRIPTION
        Shows the result of Get-KNATStorageMap as coloured blocks: one block per folder or large
        file, its area in proportion to its size, with the contents of a folder drawn inside
        its block. Pointing at a block describes it under the map. Double-click a folder (or
        right-click it) to show only that folder; Up one folder, Backspace, or the folder trail
        go back. Right-click also copies the path or opens the folder in File Explorer (through
        the computer's administrative share for another computer).

        The window is separate from the main window and takes its colours from -Owner's
        resources. It only reads the map; nothing is sent to the computer. Returns the window.
        -NoShow builds the window without showing it (for tests).
    #>
    [CmdletBinding()]
    [OutputType([System.Windows.Window])]
    param (
        [Parameter(Mandatory)][object]$Map,
        [Parameter(Mandatory)][string]$XamlPath,
        [AllowNull()][System.Windows.Window]$Owner,
        [switch]$NoShow
    )

    [xml]$xaml = [IO.File]::ReadAllText($XamlPath)
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    try { $mapWindow = [Windows.Markup.XamlReader]::Load($reader) }
    finally { $reader.Dispose() }
    # The main window's colours and control styles.
    if ($null -ne $Owner) { $mapWindow.Resources.MergedDictionaries.Add($Owner.Resources) }

    $controls = @{}
    foreach ($name in @('MapSummaryText', 'MapNoteText', 'MapUpButton', 'MapBreadcrumbPanel', 'MapHost', 'MapImage', 'MapHighlight',
            'MapDetailText', 'MapMenu', 'MapMenuZoom', 'MapMenuCopy', 'MapMenuExplorer')) {
        $controls[$name] = $mapWindow.FindName($name)
        if ($null -eq $controls[$name]) { throw "The storage map window is missing the control '$name'." }
    }

    $surface = [System.Windows.SystemColors]::WindowColor
    $surfaceBrush = $mapWindow.TryFindResource('BaseBrush')
    if ($surfaceBrush -is [System.Windows.Media.SolidColorBrush]) { $surface = $surfaceBrush.Color }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $timer.Tag = $mapWindow

    $view = @{
        Map        = $Map
        Index      = Get-KNATGuiStorageMapIndex -Node @($Map.Nodes)
        RootId     = 0
        Scene      = @()
        DrawnWidth = 0.0
        DrawnHeight = 0.0
        HoverIndex = -1
        MenuIndex  = -1
        Controls   = $controls
        Palette    = Get-KNATGuiStorageMapPalette -Surface $surface -HighContrast:([System.Windows.SystemParameters]::HighContrast)
        Timer      = $timer
        IdleText   = 'Point at a block to see what it is. Double-click a folder to look inside it.'
        IsLocal    = [string]::Equals([string]$Map.ComputerName, [string]$env:COMPUTERNAME, [StringComparison]::OrdinalIgnoreCase)
    }
    # The folder a block stands for: the folder itself, or the folder a file or the "smaller" block is in.
    $view.FolderOf = {
        param ([hashtable]$View, [int]$Position)
        if ($Position -lt 0 -or $Position -ge $View.Scene.Length) { return -1 }
        $item = $View.Scene[$Position]
        if ($item.Kind -eq 'File') { return [int]$View.Index.Nodes[[int]$item.NodeId].ParentId }
        return [int]$item.NodeId
    }
    $view.ShowFolder = {
        param ([System.Windows.Window]$Target, [int]$FolderId)
        $state = $Target.Tag
        if ($FolderId -eq [int]$state.RootId -or -not $state.Index.Nodes.ContainsKey($FolderId)) { return }
        # A folder with nothing listed inside it would be one grey block.
        if ($FolderId -ne 0 -and -not $state.Index.Children.ContainsKey($FolderId)) {
            $state.Controls.MapDetailText.Text = 'Everything in {0} is too small to show on its own.' -f [string]$state.Index.Nodes[$FolderId].Path
            return
        }
        $state.RootId = $FolderId
        Update-KNATGuiStorageMapView -Window $Target
        $state.Controls.MapDetailText.Text = $state.IdleText
    }
    $view.CrumbClick = {
        try {
            $target = [System.Windows.Window]::GetWindow($this)
            if ($null -ne $target -and $target.Tag -is [hashtable]) { & $target.Tag.ShowFolder $target ([int]$this.Tag) }
        }
        catch { $null = $_ }
    }
    $mapWindow.Tag = $view

    $mapWindow.Title = 'Storage map - {0} on {1}' -f [string]$Map.Drive, [string]$Map.ComputerName
    $controls.MapSummaryText.Text = [string]$Map.Message
    $notes = New-Object System.Collections.Generic.List[string]
    $notes.Add('Each block is a folder or a large file; a bigger block uses more space.')
    if ([long]$Map.CloudOnlyBytes -gt 0) {
        $notes.Add(('{0} of cloud files are not downloaded and take no space, so they are not on the map.' -f (ConvertTo-KNATGuiFriendlyValue -Name 'CloudOnlyBytes' -Value ([long]$Map.CloudOnlyBytes))))
    }
    if ([long]$Map.NotMeasuredBytes -gt 0) {
        $notes.Add(('{0} of the used space is not on the map: Windows keeps it where an administrator cannot list files (restore points, for example).' -f (ConvertTo-KNATGuiFriendlyValue -Name 'NotMeasuredBytes' -Value ([long]$Map.NotMeasuredBytes))))
    }
    if ([bool]$Map.Truncated) { $notes.Add('The scan ran out of time: folders it did not reach are missing or too small.') }
    $controls.MapNoteText.Text = ($notes -join ' ')
    $controls.MapDetailText.Text = $view.IdleText
    foreach ($name in @('MapMenuZoom', 'MapMenuCopy', 'MapMenuExplorer')) { $controls[$name].Tag = $mapWindow }

    $timer.Add_Tick({
            try {
                $this.Stop()
                Update-KNATGuiStorageMapView -Window $this.Tag
            }
            catch { $null = $_ }
        })
    # Redrawn a moment after the size settles, not for every step of a resize.
    $controls.MapHost.Add_SizeChanged({
            try {
                $target = [System.Windows.Window]::GetWindow($this)
                if ($null -eq $target -or $target.Tag -isnot [hashtable]) { return }
                $target.Tag.Timer.Stop()
                $target.Tag.Timer.Start()
            }
            catch { $null = $_ }
        })
    $controls.MapHost.Add_MouseMove({
            try {
                $target = [System.Windows.Window]::GetWindow($this)
                if ($null -eq $target -or $target.Tag -isnot [hashtable]) { return }
                $state = $target.Tag
                $point = $_.GetPosition($state.Controls.MapImage)
                $position = Find-KNATGuiStorageMapItem -Scene $state.Scene -X $point.X -Y $point.Y
                if ($position -eq $state.HoverIndex) { return }
                $state.HoverIndex = $position
                $highlight = $state.Controls.MapHighlight
                if ($position -lt 0) {
                    $highlight.Visibility = [System.Windows.Visibility]::Collapsed
                    $state.Controls.MapDetailText.Text = $state.IdleText
                    return
                }
                $item = $state.Scene[$position]
                [System.Windows.Controls.Canvas]::SetLeft($highlight, $item.X)
                [System.Windows.Controls.Canvas]::SetTop($highlight, $item.Y)
                $highlight.Width = [math]::Max(2.0, $item.Width)
                $highlight.Height = [math]::Max(2.0, $item.Height)
                $highlight.Visibility = [System.Windows.Visibility]::Visible
                $state.Controls.MapDetailText.Text = (Get-KNATGuiStorageMapItemText -Item $item -Index $state.Index -UsedBytes ([long]$state.Map.UsedBytes)).Text
            }
            catch { $null = $_ }
        })
    $controls.MapHost.Add_MouseLeave({
            try {
                $target = [System.Windows.Window]::GetWindow($this)
                if ($null -eq $target -or $target.Tag -isnot [hashtable]) { return }
                # The menu opens over the map; the block it is for stays marked.
                if ($target.Tag.Controls.MapMenu.IsOpen) { return }
                $target.Tag.HoverIndex = -1
                $target.Tag.Controls.MapHighlight.Visibility = [System.Windows.Visibility]::Collapsed
                $target.Tag.Controls.MapDetailText.Text = $target.Tag.IdleText
            }
            catch { $null = $_ }
        })
    $controls.MapHost.Add_MouseLeftButtonDown({
            try {
                if ($_.ClickCount -ne 2) { return }
                $target = [System.Windows.Window]::GetWindow($this)
                if ($null -eq $target -or $target.Tag -isnot [hashtable]) { return }
                $state = $target.Tag
                $point = $_.GetPosition($state.Controls.MapImage)
                $position = Find-KNATGuiStorageMapItem -Scene $state.Scene -X $point.X -Y $point.Y
                $folderId = & $state.FolderOf $state $position
                if ($folderId -ge 0) { & $state.ShowFolder $target $folderId }
            }
            catch { $null = $_ }
        })
    $controls.MapHost.Add_ContextMenuOpening({
            try {
                $target = [System.Windows.Window]::GetWindow($this)
                if ($null -eq $target -or $target.Tag -isnot [hashtable]) { $_.Handled = $true; return }
                $state = $target.Tag
                $point = [System.Windows.Input.Mouse]::GetPosition($state.Controls.MapImage)
                $position = Find-KNATGuiStorageMapItem -Scene $state.Scene -X $point.X -Y $point.Y
                $state.MenuIndex = $position
                if ($position -lt 0) { $_.Handled = $true; return }
                $folderId = & $state.FolderOf $state $position
                $state.Controls.MapMenuZoom.IsEnabled = ($folderId -ne [int]$state.RootId -and $state.Index.Children.ContainsKey($folderId))
            }
            catch { $null = $_ }
        })
    $controls.MapMenuZoom.Add_Click({
            try {
                $target = $this.Tag
                $state = $target.Tag
                $folderId = & $state.FolderOf $state ([int]$state.MenuIndex)
                if ($folderId -ge 0) { & $state.ShowFolder $target $folderId }
            }
            catch { $null = $_ }
        })
    $controls.MapMenuCopy.Add_Click({
            try {
                $state = $this.Tag.Tag
                if ($state.MenuIndex -lt 0 -or $state.MenuIndex -ge $state.Scene.Length) { return }
                $item = $state.Scene[[int]$state.MenuIndex]
                $path = if ($item.Kind -eq 'Other') { (Get-KNATGuiStorageMapItemText -Item $item -Index $state.Index).Path } else { [string]$state.Index.Nodes[[int]$item.NodeId].Path }
                [System.Windows.Clipboard]::SetText($path)
                $state.Controls.MapDetailText.Text = 'Copied {0}' -f $path
            }
            catch { $this.Tag.Tag.Controls.MapDetailText.Text = 'The path could not be copied. {0}' -f $_.Exception.Message }
        })
    $controls.MapMenuExplorer.Add_Click({
            try {
                $state = $this.Tag.Tag
                if ($state.MenuIndex -lt 0 -or $state.MenuIndex -ge $state.Scene.Length) { return }
                $item = $state.Scene[[int]$state.MenuIndex]
                # For a file or the "smaller" block: the folder it is in.
                $folder = if ($item.Kind -eq 'Folder') { [string]$state.Index.Nodes[[int]$item.NodeId].Path } else { (Get-KNATGuiStorageMapItemText -Item $item -Index $state.Index).Path }
                if ($folder -notmatch '^[A-Za-z]:\\') { return }
                if (-not $state.IsLocal) { $folder = '\\{0}\{1}$\{2}' -f [string]$state.Map.ComputerName, $folder.Substring(0, 1), $folder.Substring(3) }
                $folder = $folder.TrimEnd('\')
                if ($folder.Length -eq 2) { $folder += '\' }
                Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList ('"{0}"' -f $folder)
                $state.Controls.MapDetailText.Text = 'Opening {0} in File Explorer.' -f $folder
            }
            catch { $this.Tag.Tag.Controls.MapDetailText.Text = 'File Explorer could not open the folder. {0}' -f $_.Exception.Message }
        })
    $controls.MapUpButton.Add_Click({
            try {
                $target = [System.Windows.Window]::GetWindow($this)
                $state = $target.Tag
                $parentId = [int]$state.Index.Nodes[[int]$state.RootId].ParentId
                if ($parentId -ge 0) { & $state.ShowFolder $target $parentId }
            }
            catch { $null = $_ }
        })
    $mapWindow.Add_PreviewKeyDown({
            try {
                if ($_.Key -ne [System.Windows.Input.Key]::Back) { return }
                $state = $this.Tag
                $parentId = [int]$state.Index.Nodes[[int]$state.RootId].ParentId
                if ($parentId -ge 0) { & $state.ShowFolder $this $parentId }
                $_.Handled = $true
            }
            catch { $null = $_ }
        })
    $mapWindow.Add_Closed({
            try { if ($this.Tag -is [hashtable]) { $this.Tag.Timer.Stop() } } catch { $null = $_ }
        })

    if (-not $NoShow) {
        $mapWindow.Show()
        $null = $mapWindow.Activate()
    }
    return $mapWindow
}
