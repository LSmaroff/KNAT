# Packages one versioned KNAT source folder into a ZIP and verifies the result.
# Usage: pwsh -File package-release.ps1 -PackageRoot <folder> -ZipPath <zip>
param([Parameter(Mandatory)][string]$PackageRoot, [Parameter(Mandatory)][string]$ZipPath)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$PackageRoot = (Resolve-Path -LiteralPath $PackageRoot).Path.TrimEnd('\')
$top = Split-Path -Leaf $PackageRoot
if (Test-Path -LiteralPath $ZipPath) { throw "ZIP already exists: $ZipPath" }

# Pre-flight: no reparse points, no empty-name or suspicious entries.
$items = @(Get-ChildItem -LiteralPath $PackageRoot -Recurse -Force)
$reparse = @($items | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint })
if ($reparse.Count -gt 0) { throw "Reparse points found: $($reparse.FullName -join ', ')" }
$hidden = @($items | Where-Object { $_.Attributes -band [IO.FileAttributes]::Hidden })
if ($hidden.Count -gt 0) { throw "Hidden items found: $($hidden.FullName -join ', ')" }
$files = @($items | Where-Object { -not $_.PSIsContainer })
[string[]]$relative = @($files | ForEach-Object { $top + '/' + $_.FullName.Substring($PackageRoot.Length + 1).Replace('\', '/') })
[Array]::Sort($relative, [StringComparer]::Ordinal)

# Write the ZIP with forward-slash member names under one top-level folder.
$zip = [IO.Compression.ZipFile]::Open($ZipPath, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($member in $relative) {
        $source = Join-Path $PackageRoot ($member.Substring($top.Length + 1).Replace('/', '\'))
        $entry = $zip.CreateEntry($member, [IO.Compression.CompressionLevel]::Optimal)
        $entry.LastWriteTime = (Get-Item -LiteralPath $source).LastWriteTime
        $in = [IO.File]::OpenRead($source); $out = $entry.Open()
        try { $in.CopyTo($out) } finally { $out.Dispose(); $in.Dispose() }
    }
}
finally { $zip.Dispose() }

# Reopen and verify: safe paths, unique members, content (CRC via full read and byte compare), inventory.
$zip = [IO.Compression.ZipFile]::OpenRead($ZipPath)
try {
    $names = @($zip.Entries | ForEach-Object { $_.FullName })
    $problems = New-Object System.Collections.Generic.List[string]
    foreach ($n in $names) {
        if ($n -match '^[\/]' -or $n -match '^[A-Za-z]:' -or $n -match '(^|[\/])\.\.([\/]|$)' -or $n.Contains('\') -or -not $n.StartsWith("$top/", [StringComparison]::Ordinal)) { $problems.Add("unsafe path: $n") }
    }
    $dupes = @($names | Group-Object { $_.ToLowerInvariant() } | Where-Object Count -gt 1)
    foreach ($d in $dupes) { $problems.Add("duplicate member: $($d.Name)") }
    [string[]]$sortedNames = @($names); [Array]::Sort($sortedNames, [StringComparer]::Ordinal)
    if (($sortedNames -join '|') -cne ($relative -join '|')) { $problems.Add('ZIP members differ from the intended tree') }
    $expanded = 0L; $sha = [Security.Cryptography.SHA256]::Create()
    $memberHashes = @{}
    foreach ($entry in $zip.Entries) {
        $s = $entry.Open(); $ms = New-Object IO.MemoryStream
        try { $s.CopyTo($ms) } catch { $problems.Add("CRC/read failure: $($entry.FullName): $($_.Exception.Message)") } finally { $s.Dispose() }
        $bytes = $ms.ToArray(); $expanded += $bytes.Length
        $memberHashes[$entry.FullName.Substring($top.Length + 1)] = @{ sha = ([BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '').ToLowerInvariant()); size = $bytes.Length }
        $source = Join-Path $PackageRoot ($entry.FullName.Substring($top.Length + 1).Replace('/', '\'))
        $disk = [IO.File]::ReadAllBytes($source)
        if ($disk.Length -ne $bytes.Length -or [BitConverter]::ToString($sha.ComputeHash($disk)) -ne [BitConverter]::ToString($sha.ComputeHash($bytes))) { $problems.Add("content differs: $($entry.FullName)") }
    }
    $inventory = ([Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes((Join-Path $PackageRoot 'foundation-file-inventory.json'))) | ConvertFrom-Json).files
    $invBad = 0
    foreach ($f in $inventory) {
        $m = $memberHashes[[string]$f.path]
        if ($null -eq $m -or $m.sha -ne $f.sha256 -or $m.size -ne [long]$f.size) { $invBad++; $problems.Add("inventory mismatch: $($f.path)") }
    }
    [string[]]$invPaths = @($inventory | ForEach-Object { [string]$_.path }); [Array]::Sort($invPaths, [StringComparer]::Ordinal)
    [string[]]$memberPaths = @($memberHashes.Keys | Where-Object { $_ -ne 'foundation-file-inventory.json' }); [Array]::Sort($memberPaths, [StringComparer]::Ordinal)
    if (($invPaths -join '|') -cne ($memberPaths -join '|')) { $problems.Add('inventory paths differ from ZIP members') }
    [pscustomobject]@{
        Zip               = $ZipPath
        ZipSha256         = (Get-FileHash -LiteralPath $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
        ZipSize           = (Get-Item -LiteralPath $ZipPath).Length
        TopFolder         = $top
        Members           = $names.Count
        ExpandedBytes     = $expanded
        InventoryRecords  = @($inventory).Count
        InventoryProblems = $invBad
        Problems          = @($problems)
    } | ConvertTo-Json -Depth 4
    if ($problems.Count -gt 0) { exit 1 }
}
finally { $zip.Dispose() }
