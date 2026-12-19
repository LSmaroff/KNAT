function Get-KNATGuiTreemapLayout {
    <#
    .SYNOPSIS
        Divides a rectangle into one block per size, each block's area in proportion to its size.

    .DESCRIPTION
        The "squarified" treemap layout: sizes are placed in rows along the shorter side of the
        space that is left, and a row is closed as soon as one more block would make its blocks
        longer and thinner. Give the sizes largest first for the squarest blocks.

        Returns four numbers per size, in the order given: left, top, width, height. A size of
        zero or less gets an empty block. Pure arithmetic; no window is needed.
    #>
    [CmdletBinding()]
    [OutputType([double[]])]
    param (
        [Parameter(Mandatory)][AllowEmptyCollection()][double[]]$Size,
        [double]$X = 0,
        [double]$Y = 0,
        [Parameter(Mandatory)][double]$Width,
        [Parameter(Mandatory)][double]$Height
    )

    $count = $Size.Length
    $result = New-Object 'double[]' ($count * 4)
    if ($count -eq 0 -or $Width -le 0 -or $Height -le 0) { return , $result }
    $total = 0.0
    foreach ($value in $Size) { if ($value -gt 0) { $total += $value } }
    if ($total -le 0) { return , $result }
    $scale = ($Width * $Height) / $total
    $tiny = 0.000001
    $left = $X
    $top = $Y
    $w = $Width
    $h = $Height
    $start = 0
    while ($start -lt $count) {
        $side = [math]::Max([math]::Min($w, $h), $tiny)
        $sideSquared = $side * $side
        $sum = [math]::Max($Size[$start] * $scale, $tiny)
        $largest = $sum
        $smallest = $sum
        $worst = [math]::Max(($sideSquared * $largest) / ($sum * $sum), ($sum * $sum) / ($sideSquared * $smallest))
        $end = $start + 1
        while ($end -lt $count) {
            $area = [math]::Max($Size[$end] * $scale, $tiny)
            $newSum = $sum + $area
            $newLargest = [math]::Max($largest, $area)
            $newSmallest = [math]::Min($smallest, $area)
            $newWorst = [math]::Max(($sideSquared * $newLargest) / ($newSum * $newSum), ($newSum * $newSum) / ($sideSquared * $newSmallest))
            if ($newWorst -gt $worst) { break }
            $sum = $newSum
            $largest = $newLargest
            $smallest = $newSmallest
            $worst = $newWorst
            $end++
        }
        if ($w -ge $h) {
            # A column at the left of the space that is left.
            $thick = $sum / [math]::Max($h, $tiny)
            $position = $top
            for ($i = $start; $i -lt $end; $i++) {
                $length = 0.0
                if ($Size[$i] -gt 0) { $length = ($Size[$i] * $scale) / $thick }
                $result[$i * 4] = $left
                $result[$i * 4 + 1] = $position
                $result[$i * 4 + 2] = $thick
                $result[$i * 4 + 3] = $length
                $position += $length
            }
            $left += $thick
            $w -= $thick
        }
        else {
            # A row at the top of the space that is left.
            $thick = $sum / [math]::Max($w, $tiny)
            $position = $left
            for ($i = $start; $i -lt $end; $i++) {
                $length = 0.0
                if ($Size[$i] -gt 0) { $length = ($Size[$i] * $scale) / $thick }
                $result[$i * 4] = $position
                $result[$i * 4 + 1] = $top
                $result[$i * 4 + 2] = $length
                $result[$i * 4 + 3] = $thick
                $position += $length
            }
            $top += $thick
            $h -= $thick
        }
        $start = $end
    }
    return , $result
}
