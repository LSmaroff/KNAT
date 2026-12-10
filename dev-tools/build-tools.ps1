param(
    [Parameter(Mandatory)][string]$PackageRoot,
    [ValidateSet('CheckFileList', 'WriteFileList', 'WriteInventory', 'CheckInventory')][string]$Action
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$moduleRoot = Join-Path $PackageRoot 'Source\KNAT'
$manifestPath = Join-Path $moduleRoot 'KNAT.psd1'

function Get-ExpectedFileList {
    $files = @(Get-ChildItem -LiteralPath $moduleRoot -Recurse -File | ForEach-Object {
        $_.FullName.Substring($moduleRoot.Length + 1)
    })
    [Array]::Sort($files, [StringComparer]::Ordinal)
    return ,$files
}

switch ($Action) {
    'CheckFileList' {
        $expected = Get-ExpectedFileList
        $actual = @((Import-PowerShellDataFile -LiteralPath $manifestPath).FileList)
        "Expected=$($expected.Count) Manifest=$($actual.Count) Identical=$(($expected -join '|') -ceq ($actual -join '|'))"
        Compare-Object $expected $actual -CaseSensitive | ForEach-Object { "  $($_.SideIndicator) $($_.InputObject)" }
    }
    'WriteFileList' {
        $expected = Get-ExpectedFileList
        $text = [IO.File]::ReadAllText($manifestPath)
        $block = "    FileList = @(`n" + (($expected | ForEach-Object { "        '$_'" }) -join "`n") + "`n    )"
        $pattern = '(?s)    FileList = @\(\r?\n.*?\r?\n    \)'
        if (-not [regex]::IsMatch($text, $pattern)) { throw 'FileList block not found.' }
        $text = [regex]::Replace($text, $pattern, $block.Replace('$', '$$'), 1)
        $text = $text -replace "`r?`n", "`r`n"
        [IO.File]::WriteAllText($manifestPath, $text, (New-Object Text.UTF8Encoding($false)))
        "FileList entries written: $($expected.Count)"
    }
    'WriteInventory' {
        $inventoryPath = Join-Path $PackageRoot 'foundation-file-inventory.json'
        $existing = Get-Content -Raw -LiteralPath $inventoryPath | ConvertFrom-Json
        $paths = @(Get-ChildItem -LiteralPath $PackageRoot -Recurse -File | ForEach-Object {
            $_.FullName.Substring($PackageRoot.Length + 1).Replace('\', '/')
        } | Where-Object { $_ -ne 'foundation-file-inventory.json' })
        [Array]::Sort($paths, [StringComparer]::Ordinal)
        $records = foreach ($relative in $paths) {
            $full = Join-Path $PackageRoot $relative
            [ordered]@{
                path   = $relative
                sha256 = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant()
                size   = (Get-Item -LiteralPath $full).Length
            }
        }
        $document = [ordered]@{}
        foreach ($property in $existing.PSObject.Properties) {
            if ($property.Name -eq 'files') { $document.files = @($records) } else { $document[$property.Name] = $property.Value }
        }
        $json = $document | ConvertTo-Json -Depth 6
        [IO.File]::WriteAllText($inventoryPath, $json.Replace("`r`n", "`n") + "`n", (New-Object Text.UTF8Encoding($false)))
        "Inventory records written: $(@($records).Count)"
    }
    'CheckInventory' {
        $inventory = (Get-Content -Raw -LiteralPath (Join-Path $PackageRoot 'foundation-file-inventory.json') | ConvertFrom-Json).files
        $bad = 0
        foreach ($f in $inventory) {
            $p = Join-Path $PackageRoot $f.path
            if (-not (Test-Path -LiteralPath $p) -or (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $f.sha256 -or (Get-Item -LiteralPath $p).Length -ne $f.size) { $bad++; "  BAD $($f.path)" }
        }
        $onDisk = @(Get-ChildItem -LiteralPath $PackageRoot -Recurse -File).Count - 1
        "Inventory=$(@($inventory).Count) OnDisk=$onDisk Problems=$bad"
    }
}
