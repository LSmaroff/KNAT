function Split-KNATGuiDetailGroup {
    <#
    .SYNOPSIS
        Lays the groups of the property sheet out in columns of about the same height.
    .DESCRIPTION
        Keeps the order of the groups: the first column is filled, then the next, as in a
        newspaper. With more than one column, a group that is taller than a column is cut
        into parts titled "<title> (continued)"; parts that land in the same column are joined
        again. Returns one object per column that holds
        cards, each with a Cards array; a card has Title and Items.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param (
        [AllowNull()][AllowEmptyCollection()][object[]]$Group,
        [ValidateRange(1, 12)][int]$ColumnCount = 1
    )
    $groups = @($Group | Where-Object { $null -ne $_ -and @($_.Items).Count -gt 0 })
    if ($groups.Count -eq 0) { return @() }
    # A card costs two rows for its title and spacing, then one row for each field.
    $total = 0
    foreach ($item in $groups) { $total += @($item.Items).Count + 2 }
    $target = [int][Math]::Ceiling($total / $ColumnCount)
    $pieces = New-Object 'System.Collections.Generic.List[object]'
    $origin = -1
    foreach ($item in $groups) {
        $origin++
        $fields = @($item.Items)
        $largest = [Math]::Max(8, $target - 2)
        if ($ColumnCount -gt 1 -and $fields.Count -gt $largest) {
            $partCount = [int][Math]::Ceiling($fields.Count / $largest)
            $partSize = [int][Math]::Ceiling($fields.Count / $partCount)
            for ($start = 0; $start -lt $fields.Count; $start += $partSize) {
                $end = [Math]::Min($start + $partSize, $fields.Count) - 1
                $title = if ($start -eq 0) { [string]$item.Title } else { '{0} (continued)' -f $item.Title }
                $pieces.Add([pscustomobject]@{ Title = $title; Items = @($fields[$start..$end]); Origin = $origin })
            }
        }
        else {
            $pieces.Add([pscustomobject]@{ Title = [string]$item.Title; Items = $fields; Origin = $origin })
        }
    }
    $total = 0
    foreach ($piece in $pieces) { $total += @($piece.Items).Count + 2 }
    $target = $total / $ColumnCount
    $columns = New-Object 'System.Collections.Generic.List[object]'
    $current = New-Object 'System.Collections.Generic.List[object]'
    $used = 0
    foreach ($piece in $pieces) {
        $weight = @($piece.Items).Count + 2
        if ($current.Count -gt 0 -and $columns.Count -lt ($ColumnCount - 1) -and ($used + ($weight / 2)) -gt $target) {
            $columns.Add([pscustomobject]@{ Cards = $current.ToArray() })
            $current = New-Object 'System.Collections.Generic.List[object]'
            $used = 0
        }
        if ($current.Count -gt 0 -and $current[$current.Count - 1].Origin -eq $piece.Origin) {
            # Two parts of one group in the same column: one card again.
            $last = $current[$current.Count - 1]
            $current[$current.Count - 1] = [pscustomobject]@{ Title = $last.Title; Items = @($last.Items) + @($piece.Items); Origin = $last.Origin }
            $used += @($piece.Items).Count
        }
        else {
            $current.Add($piece)
            $used += $weight
        }
    }
    if ($current.Count -gt 0) { $columns.Add([pscustomobject]@{ Cards = $current.ToArray() }) }
    return $columns.ToArray()
}
