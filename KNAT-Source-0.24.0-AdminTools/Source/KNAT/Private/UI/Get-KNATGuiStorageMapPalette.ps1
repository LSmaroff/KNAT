function Get-KNATGuiStorageMapPalette {
    <#
    .SYNOPSIS
        Returns the fills, outlines and text colours of the storage map.

    .DESCRIPTION
        Eight colour slots (0 to 7) in a fixed order plus a neutral slot (-1), each in four
        styles: Container (a folder drawn with its contents: a dark tint of the colour), Folder
        (a folder drawn as one block), File and Other (the "smaller files and folders" block).
        The order of the eight colours keeps neighbours apart for colour-blind readers; the
        folder names drawn on the blocks carry the identity, so colour is never the only cue.
        The text colour of each style is the light or the dark ink, whichever stands out more
        from its fill.

        Returns a hashtable keyed "<slot>:<style>" with Fill, Pen (or $null) and Text, all
        frozen. With -HighContrast every block is the Windows window colour with a window-text
        outline. The WPF assemblies must already be loaded.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)][System.Windows.Media.Color]$Surface,
        [switch]$HighContrast
    )

    $toColor = { param ([string]$Hex) [System.Windows.Media.ColorConverter]::ConvertFromString($Hex) }
    $mix = {
        param ($From, $To, [double]$Amount)
        [System.Windows.Media.Color]::FromRgb(
            [byte][math]::Round($From.R + ($To.R - $From.R) * $Amount),
            [byte][math]::Round($From.G + ($To.G - $From.G) * $Amount),
            [byte][math]::Round($From.B + ($To.B - $From.B) * $Amount))
    }
    $luminance = {
        param ($Color)
        $channels = foreach ($value in @($Color.R, $Color.G, $Color.B)) {
            $c = $value / 255.0
            if ($c -le 0.03928) { $c / 12.92 } else { [math]::Pow(($c + 0.055) / 1.055, 2.4) }
        }
        0.2126 * $channels[0] + 0.7152 * $channels[1] + 0.0722 * $channels[2]
    }
    $contrast = {
        param ($First, $Second)
        $a = & $luminance $First
        $b = & $luminance $Second
        ([math]::Max($a, $b) + 0.05) / ([math]::Min($a, $b) + 0.05)
    }
    $newBrush = { param ($Color) $brush = New-Object System.Windows.Media.SolidColorBrush $Color; $brush.Freeze(); $brush }
    $newPen = { param ($Color) $pen = New-Object System.Windows.Media.Pen ((& $newBrush $Color), 1.0); $pen.Freeze(); $pen }

    $palette = @{}
    $styles = @('Container', 'Folder', 'File', 'Other')
    if ($HighContrast) {
        $fill = & $newBrush ([System.Windows.SystemColors]::WindowColor)
        $ink = & $newBrush ([System.Windows.SystemColors]::WindowTextColor)
        $outline = & $newPen ([System.Windows.SystemColors]::WindowTextColor)
        foreach ($slot in -1..7) {
            foreach ($style in $styles) { $palette[('{0}:{1}' -f $slot, $style)] = @{ Fill = $fill; Pen = $outline; Text = $ink } }
        }
        return $palette
    }

    $lightInk = & $toColor '#EEEEF4'
    $darkInk = & $toColor '#140E1D'
    # Fixed order: blue, orange, aqua, yellow, magenta, green, violet, red. Slot -1 is neutral.
    $bases = @('#7A7C8C', '#338CED', '#E76624', '#00A888', '#D28E05', '#E24D8B', '#0AAC23', '#9887EF', '#EB6263')
    $towardSurface = @{ Container = 0.80; Folder = 0.38; File = 0.0; Other = 0.64 }
    for ($i = 0; $i -lt $bases.Count; $i++) {
        $base = & $toColor $bases[$i]
        foreach ($style in $styles) {
            $fillColor = & $mix $base $Surface $towardSurface[$style]
            $inkColor = if ((& $contrast $fillColor $lightInk) -ge (& $contrast $fillColor $darkInk)) { $lightInk } else { $darkInk }
            $pen = $null
            if ($style -eq 'Container') { $pen = & $newPen (& $mix $base $Surface 0.45) }
            $palette[('{0}:{1}' -f ($i - 1), $style)] = @{ Fill = (& $newBrush $fillColor); Pen = $pen; Text = (& $newBrush $inkColor) }
        }
    }
    return $palette
}
