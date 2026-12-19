function Get-KNATGuiStorageMapIndex {
    <#
    .SYNOPSIS
        Prepares the folders and files of a storage map for drawing.

    .DESCRIPTION
        Takes the Nodes of a KNAT.StorageMap and returns a hashtable with Nodes (id to record)
        and Children (folder id to its records, largest first). The records are not copied.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)][AllowNull()][AllowEmptyCollection()][object[]]$Node
    )

    $nodes = @{}
    $lists = @{}
    # One sort for everything: each folder's list then fills largest first.
    foreach ($item in @(@($Node) | Where-Object { $null -ne $_ } | Sort-Object -Property SizeBytes -Descending)) {
        $nodes[[int]$item.Id] = $item
        $parent = [int]$item.ParentId
        if ($parent -lt 0) { continue }
        if (-not $lists.ContainsKey($parent)) { $lists[$parent] = New-Object System.Collections.Generic.List[object] }
        $lists[$parent].Add($item)
    }
    $children = @{}
    foreach ($key in @($lists.Keys)) { $children[$key] = $lists[$key].ToArray() }
    return @{ Nodes = $nodes; Children = $children }
}
