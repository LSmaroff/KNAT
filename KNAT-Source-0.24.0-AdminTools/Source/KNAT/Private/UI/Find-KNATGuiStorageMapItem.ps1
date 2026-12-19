function Find-KNATGuiStorageMapItem {
    <#
    .SYNOPSIS
        Finds the block of the storage map at a point.

    .DESCRIPTION
        Returns the position in -Scene of the innermost block that contains the point, or -1.
        The scene lists a folder before its contents, so the search runs from the end.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param (
        [Parameter(Mandatory)][AllowNull()][AllowEmptyCollection()][object[]]$Scene,
        [Parameter(Mandatory)][double]$X,
        [Parameter(Mandatory)][double]$Y
    )

    if ($null -eq $Scene) { return -1 }
    for ($i = $Scene.Length - 1; $i -ge 0; $i--) {
        $item = $Scene[$i]
        if ($X -ge $item.X -and $Y -ge $item.Y -and $X -lt ($item.X + $item.Width) -and $Y -lt ($item.Y + $item.Height)) { return $i }
    }
    return -1
}
