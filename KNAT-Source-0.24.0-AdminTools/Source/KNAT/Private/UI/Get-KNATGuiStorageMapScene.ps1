function Get-KNATGuiStorageMapScene {
    <#
    .SYNOPSIS
        Works out the blocks of the storage map for one folder and one drawing size.

    .DESCRIPTION
        Starts at the folder -RootId and gives each of its folders and files a block whose area
        matches its size (Get-KNATGuiTreemapLayout). A folder block that is large enough gets a
        title strip and its own contents drawn inside it, and so on down. What a folder holds
        beyond its listed folders and files is one block named "Smaller files and folders".

        Returns the blocks in drawing order (a folder before its contents): NodeId (for the
        "smaller" block: the folder it belongs to), Kind (Folder, File or Other), Name,
        SizeBytes, X, Y, Width, Height, Depth, Slot and Container. Slot is the colour slot: the
        eight largest items of the root folder get 0 to 7 in size order and keep it for
        everything inside them; every other block gets -1 (neutral). Pure arithmetic; no
        window is needed.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][hashtable]$Index,
        [int]$RootId = 0,
        [Parameter(Mandatory)][double]$Width,
        [Parameter(Mandatory)][double]$Height,
        [ValidateRange(1, 20000)][int]$MaximumItems = 2500,
        [ValidateRange(1, 32)][int]$MaximumDepth = 8,
        [ValidateRange(8, 40)][double]$HeaderHeight = 18
    )

    $items = New-Object System.Collections.Generic.List[object]
    if (-not $Index.Nodes.ContainsKey($RootId) -or $Width -lt 4 -or $Height -lt 4) { return , $items.ToArray() }
    $queue = New-Object System.Collections.Queue
    $queue.Enqueue(@($RootId, 0.0, 0.0, $Width, $Height, 0, -2))
    while ($queue.Count -gt 0) {
        $entry = $queue.Dequeue()
        $folderId = [int]$entry[0]
        $depth = [int]$entry[5]
        $slot = [int]$entry[6]
        $folder = $Index.Nodes[$folderId]
        $entries = New-Object System.Collections.Generic.List[object]
        $listed = [long]0
        if ($Index.Children.ContainsKey($folderId)) {
            foreach ($child in $Index.Children[$folderId]) {
                if ([long]$child.SizeBytes -gt 0) { $entries.Add($child); $listed += [long]$child.SizeBytes }
            }
        }
        $rest = [long]$folder.SizeBytes - $listed
        if ($rest -gt 0) {
            $other = [pscustomobject]@{ Id = $folderId; Kind = 'Other'; Name = 'Smaller files and folders'; SizeBytes = $rest }
            $at = $entries.Count
            for ($i = 0; $i -lt $entries.Count; $i++) {
                if ([long]$entries[$i].SizeBytes -lt $rest) { $at = $i; break }
            }
            $entries.Insert($at, $other)
        }
        if ($entries.Count -eq 0) { continue }
        $sizes = New-Object 'double[]' $entries.Count
        for ($i = 0; $i -lt $entries.Count; $i++) { $sizes[$i] = [double]$entries[$i].SizeBytes }
        $layout = Get-KNATGuiTreemapLayout -Size $sizes -X ([double]$entry[1]) -Y ([double]$entry[2]) -Width ([double]$entry[3]) -Height ([double]$entry[4])
        $nextSlot = 0
        for ($i = 0; $i -lt $entries.Count; $i++) {
            $item = $entries[$i]
            $itemSlot = $slot
            if ($slot -eq -2) {
                # The root folder's own items: colour by size order, fixed for this folder.
                $itemSlot = -1
                if ($item.Kind -ne 'Other') {
                    if ($nextSlot -lt 8) { $itemSlot = $nextSlot }
                    $nextSlot++
                }
            }
            $w = $layout[$i * 4 + 2]
            $h = $layout[$i * 4 + 3]
            if ($w -lt 2 -or $h -lt 2) { continue }
            $x = $layout[$i * 4]
            $y = $layout[$i * 4 + 1]
            $isContainer = ($item.Kind -eq 'Folder' -and ($depth + 1) -lt $MaximumDepth -and $w -ge 64 -and $h -ge 46 -and
                $items.Count -lt $MaximumItems -and $Index.Children.ContainsKey([int]$item.Id))
            $items.Add([pscustomobject]@{
                    NodeId    = [int]$item.Id
                    Kind      = [string]$item.Kind
                    Name      = [string]$item.Name
                    SizeBytes = [long]$item.SizeBytes
                    X         = $x
                    Y         = $y
                    Width     = $w
                    Height    = $h
                    Depth     = $depth
                    Slot      = $itemSlot
                    Container = [bool]$isContainer
                })
            if ($isContainer) {
                $queue.Enqueue(@([int]$item.Id, ($x + 3), ($y + $HeaderHeight), ($w - 6), ($h - $HeaderHeight - 3), ($depth + 1), $itemSlot))
            }
        }
    }
    return , $items.ToArray()
}
