function ConvertFrom-KNATStorageScanText {
    <#
    .SYNOPSIS
        Turns the text lines of a drive scan into folder and file records.

    .DESCRIPTION
        The ScanStorage operation returns one line per folder
        (D, id, parent id, bytes, files, name) and one per large file (F, parent id, bytes,
        name), separated by tabs, with every folder after its parent. Returns one
        KNAT.StorageMapNode per line: Id, ParentId (-1 for the drive), Kind (Folder or File),
        Name, Path, SizeBytes and FileCount. A line that does not fit, or whose parent is
        missing, is left out.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$Text
    )

    $nodes = New-Object System.Collections.Generic.List[object]
    if ([string]::IsNullOrEmpty($Text)) { return , $nodes.ToArray() }
    $paths = @{}
    $fileLines = New-Object System.Collections.Generic.List[object]
    $largestId = 0
    foreach ($line in $Text.Split("`n")) {
        if ($line.Length -lt 3) { continue }
        if ($line[0] -eq 'D') {
            $parts = $line.TrimEnd("`r").Split("`t", 6)
            if ($parts.Count -ne 6) { continue }
            $id = 0; $parent = 0; $size = [long]0; $files = [long]0
            if (-not ([int]::TryParse($parts[1], [ref]$id) -and [int]::TryParse($parts[2], [ref]$parent) -and
                    [long]::TryParse($parts[3], [ref]$size) -and [long]::TryParse($parts[4], [ref]$files))) { continue }
            $name = $parts[5]
            if ($parent -lt 0) { $path = $name }
            elseif ($paths.ContainsKey($parent)) { $path = $paths[$parent].TrimEnd('\') + '\' + $name }
            else { continue }
            $paths[$id] = $path
            if ($id -gt $largestId) { $largestId = $id }
            $node = [pscustomobject]@{ Id = $id; ParentId = $parent; Kind = 'Folder'; Name = $name; Path = $path; SizeBytes = $size; FileCount = $files }
            $node.PSObject.TypeNames.Insert(0, 'KNAT.StorageMapNode')
            $nodes.Add($node)
        }
        elseif ($line[0] -eq 'F') { $fileLines.Add($line) }
    }
    $nextId = $largestId + 1
    foreach ($line in $fileLines) {
        $parts = $line.TrimEnd("`r").Split("`t", 4)
        if ($parts.Count -ne 4) { continue }
        $parent = 0; $size = [long]0
        if (-not ([int]::TryParse($parts[1], [ref]$parent) -and [long]::TryParse($parts[2], [ref]$size))) { continue }
        if (-not $paths.ContainsKey($parent)) { continue }
        $node = [pscustomobject]@{ Id = $nextId; ParentId = $parent; Kind = 'File'; Name = $parts[3]; Path = ($paths[$parent].TrimEnd('\') + '\' + $parts[3]); SizeBytes = $size; FileCount = [long]1 }
        $node.PSObject.TypeNames.Insert(0, 'KNAT.StorageMapNode')
        $nodes.Add($node)
        $nextId++
    }
    return , $nodes.ToArray()
}
