function Update-KNATGuiStorageMapView {
    <#
    .SYNOPSIS
        Draws the storage map window for the folder it currently shows.

    .DESCRIPTION
        Reads the window's state (its Tag, set by Show-KNATGuiStorageMapWindow), works out the
        blocks for the size of the map area (Get-KNATGuiStorageMapScene), draws them as one
        picture, and rebuilds the folder trail above the map (a button for each folder above
        the one shown). A block that is wide and tall
        enough is labelled with its name, and its size when there is room for a second line.
        -Width and -Height draw for a given size instead of the size on screen.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][System.Windows.Window]$Window,
        [double]$Width = 0,
        [double]$Height = 0
    )

    $view = $Window.Tag
    if ($view -isnot [hashtable]) { return }
    $controls = $view.Controls
    if ($Width -le 0) { $Width = [math]::Floor($controls.MapHost.ActualWidth) }
    if ($Height -le 0) { $Height = [math]::Floor($controls.MapHost.ActualHeight) }
    # A window that is minimised (or not shown yet) has no size: the last drawn size is used.
    if ($Width -lt 40 -or $Height -lt 40) {
        $Width = [double]$view.DrawnWidth
        $Height = [double]$view.DrawnHeight
    }
    if ($Width -lt 40 -or $Height -lt 40) { return }
    $view.DrawnWidth = $Width
    $view.DrawnHeight = $Height

    $scene = Get-KNATGuiStorageMapScene -Index $view.Index -RootId ([int]$view.RootId) -Width $Width -Height $Height
    $view.Scene = $scene
    $view.HoverIndex = -1
    $controls.MapHighlight.Visibility = [System.Windows.Visibility]::Collapsed

    $pixelsPerDip = 1.0
    try { $pixelsPerDip = [System.Windows.Media.VisualTreeHelper]::GetDpi($Window).PixelsPerDip } catch { $pixelsPerDip = 1.0 }
    $typeface = New-Object System.Windows.Media.Typeface ($Window.FontFamily, [System.Windows.FontStyles]::Normal, [System.Windows.FontWeights]::Normal, [System.Windows.FontStretches]::Normal)
    $culture = [Globalization.CultureInfo]::CurrentUICulture
    $flow = [System.Windows.FlowDirection]::LeftToRight
    $ellipsis = [System.Windows.TextTrimming]::CharacterEllipsis
    $palette = $view.Palette
    $labelCount = 0

    $group = New-Object System.Windows.Media.DrawingGroup
    $context = $group.Open()
    try {
        # A clear rectangle of the full size, so the picture is as large as the map area.
        $context.DrawRectangle([System.Windows.Media.Brushes]::Transparent, $null, (New-Object System.Windows.Rect 0, 0, $Width, $Height))
        foreach ($item in $scene) {
            $style = if ($item.Container) { 'Container' } elseif ($item.Kind -eq 'File') { 'File' } elseif ($item.Kind -eq 'Other') { 'Other' } else { 'Folder' }
            $paint = $palette[('{0}:{1}' -f $item.Slot, $style)]
            # One unit in from each edge leaves a two-unit gap of the background between neighbours.
            $w = [math]::Max(1.0, $item.Width - 2)
            $h = [math]::Max(1.0, $item.Height - 2)
            $context.DrawRectangle($paint.Fill, $paint.Pen, (New-Object System.Windows.Rect ($item.X + 1), ($item.Y + 1), $w, $h))
            if ($w -lt 44 -or $h -lt 17 -or $labelCount -ge 1500) { continue }
            $labelCount++
            $caption = [string]$item.Name
            $sizeText = [string](ConvertTo-KNATGuiFriendlyValue -Name 'SizeBytes' -Value ([long]$item.SizeBytes))
            $twoLines = (-not $item.Container -and $h -ge 34)
            if (-not $twoLines) { $caption = '{0}   {1}' -f $caption, $sizeText }
            $text = New-Object System.Windows.Media.FormattedText ($caption, $culture, $flow, $typeface, 11.5, $paint.Text, $pixelsPerDip)
            $text.MaxTextWidth = [math]::Max(1.0, $w - 8)
            $text.MaxLineCount = 1
            $text.Trimming = $ellipsis
            $context.DrawText($text, (New-Object System.Windows.Point ($item.X + 5), ($item.Y + 2)))
            if ($twoLines) {
                $second = New-Object System.Windows.Media.FormattedText ($sizeText, $culture, $flow, $typeface, 11.5, $paint.Text, $pixelsPerDip)
                $second.MaxTextWidth = [math]::Max(1.0, $w - 8)
                $second.MaxLineCount = 1
                $second.Trimming = $ellipsis
                $context.DrawText($second, (New-Object System.Windows.Point ($item.X + 5), ($item.Y + 16)))
            }
        }
    }
    finally { $context.Close() }
    $group.Freeze()
    $picture = New-Object System.Windows.Media.DrawingImage $group
    $picture.Freeze()
    $controls.MapImage.Source = $picture

    # The folder trail: the drive, then each folder down to the one shown.
    $trail = New-Object System.Collections.Generic.List[object]
    $current = [int]$view.RootId
    while ($view.Index.Nodes.ContainsKey($current)) {
        $trail.Insert(0, $view.Index.Nodes[$current])
        $current = [int]$view.Index.Nodes[$current].ParentId
        if ($current -lt 0 -or $trail.Count -gt 64) { break }
    }
    $panel = $controls.MapBreadcrumbPanel
    $panel.Children.Clear()
    $buttonStyle = $Window.TryFindResource('GhostButton')
    for ($i = 0; $i -lt $trail.Count; $i++) {
        if ($i -gt 0) {
            $separator = New-Object System.Windows.Controls.TextBlock
            $separator.Text = '>'
            $separator.Margin = New-Object System.Windows.Thickness 2, 0, 2, 0
            $separator.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
            $separator.Opacity = 0.6
            $null = $panel.Children.Add($separator)
        }
        if ($i -eq ($trail.Count - 1)) {
            # The folder on the map now: plain text, not a button.
            $here = New-Object System.Windows.Controls.TextBlock
            $here.Text = [string]$trail[$i].Name
            $here.FontWeight = [System.Windows.FontWeights]::SemiBold
            $here.Margin = New-Object System.Windows.Thickness 8, 0, 8, 0
            $here.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
            $null = $panel.Children.Add($here)
            continue
        }
        $crumb = New-Object System.Windows.Controls.Button
        # An underscore in a folder name must not become an access key.
        $crumb.Content = ([string]$trail[$i].Name).Replace('_', '__')
        $crumb.Tag = [int]$trail[$i].Id
        if ($buttonStyle -is [System.Windows.Style]) { $crumb.Style = $buttonStyle }
        $crumb.ToolTip = 'Shows {0} on the map.' -f [string]$trail[$i].Path
        $crumb.Add_Click($view.CrumbClick)
        $null = $panel.Children.Add($crumb)
    }
    $controls.MapUpButton.IsEnabled = ($trail.Count -gt 1)
}
