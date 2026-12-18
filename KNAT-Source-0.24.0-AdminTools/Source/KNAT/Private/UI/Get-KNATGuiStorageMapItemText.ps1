function Get-KNATGuiStorageMapItemText {
    <#
    .SYNOPSIS
        Describes one block of the storage map in a line of text.

    .DESCRIPTION
        Returns Path (for the "Smaller files and folders" block and for a file: the folder it
        is in), Label (what the line starts with) and Text: the label, the size, its share of
        the drive's used space, and for a folder how many files it holds.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Item,
        [Parameter(Mandatory)][hashtable]$Index,
        [long]$UsedBytes = 0
    )

    $culture = [Globalization.CultureInfo]::InvariantCulture
    $node = $Index.Nodes[[int]$Item.NodeId]
    $path = [string]$node.Path
    $label = $path
    $kindText = 'Folder'
    $files = $null
    if ($Item.Kind -eq 'Other') {
        $label = 'Smaller files and folders in {0}' -f $path
        $kindText = 'Everything too small to show on its own'
    }
    elseif ($Item.Kind -eq 'File') {
        $kindText = 'File'
        $parentId = [int]$node.ParentId
        if ($Index.Nodes.ContainsKey($parentId)) { $path = [string]$Index.Nodes[$parentId].Path }
    }
    else { $files = [long]$node.FileCount }
    $parts = New-Object System.Collections.Generic.List[string]
    $parts.Add($label)
    $parts.Add([string](ConvertTo-KNATGuiFriendlyValue -Name 'SizeBytes' -Value ([long]$Item.SizeBytes)))
    if ($UsedBytes -gt 0) {
        $percent = 100.0 * [double]$Item.SizeBytes / [double]$UsedBytes
        if ($percent -lt 0.1) { $parts.Add('less than 0.1% of the used space') }
        else { $parts.Add(('{0}% of the used space' -f ([math]::Round($percent, 1)).ToString($culture))) }
    }
    if ($null -ne $files) {
        if ($files -eq 1) { $parts.Add('1 file') } else { $parts.Add(('{0} files' -f $files.ToString('N0', $culture))) }
    }
    $parts.Add($kindText)
    return [pscustomobject]@{ Path = $path; Label = $label; Text = ($parts -join '   |   ') }
}
