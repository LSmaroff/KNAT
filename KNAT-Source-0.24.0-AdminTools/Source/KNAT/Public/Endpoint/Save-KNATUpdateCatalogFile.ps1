function Save-KNATUpdateCatalogFile {
    <#
    .SYNOPSIS
        Downloads the files of one Microsoft Update Catalog update.

    .DESCRIPTION
        Asks the catalog for the download links of the update (UpdateId from
        Find-KNATUpdateCatalog) and downloads each .msu or .cab file into -Destination
        (default Documents\KNAT\Updates). Only links on Microsoft download hosts are
        followed. A file that is already there with the same name is kept. Returns one
        record per file: FileName, Path, Sha256, Url.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidatePattern('^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')][string]$UpdateId,
        [string]$Destination,
        [ValidateRange(5, 600)][int]$TimeoutSeconds = 60,
        [ValidateRange(30, 14400)][int]$DownloadTimeoutSeconds = 3600
    )
    if ([string]::IsNullOrWhiteSpace($Destination)) { $Destination = Join-Path (Get-KNATDataRoot) 'Updates' }
    if (-not (Test-Path -LiteralPath $Destination -PathType Container)) { $null = New-Item -Path $Destination -ItemType Directory -Force -ErrorAction Stop }
    $payload = '[{"size":0,"languages":"","uidInfo":"' + $UpdateId + '","updateID":"' + $UpdateId + '"}]'
    $body = 'updateIDs=' + [Uri]::EscapeDataString($payload)
    $text = Invoke-KNATUpdateCatalogRequest -Uri 'https://www.catalog.update.microsoft.com/DownloadDialog.aspx' -Body $body -TimeoutSeconds $TimeoutSeconds
    $urls = @([regex]::Matches($text, "\.url\s*=\s*'(https?://[^']+)'") | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
    if ($urls.Count -eq 0) { throw 'The catalog returned no download link for this update.' }
    $records = New-Object System.Collections.Generic.List[object]
    foreach ($url in $urls) {
        $uri = [Uri]$url
        if ($uri.Host -notmatch '(?i)(^|\.)(windowsupdate\.com|microsoft\.com)$') { throw "The catalog returned a link to an unexpected host: $($uri.Host)" }
        $fileName = [IO.Path]::GetFileName($uri.AbsolutePath)
        if ($fileName -notmatch '(?i)^[A-Za-z0-9._()+-]{1,200}\.(msu|cab)$') { continue }
        $path = Join-Path $Destination $fileName
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Save-KNATDownload -Uri $uri.AbsoluteUri -Path $path -TimeoutSeconds $DownloadTimeoutSeconds
        }
        $record = [pscustomobject]@{ UpdateId = $UpdateId; FileName = $fileName; Path = $path; Sha256 = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash; Url = $uri.AbsoluteUri }
        $record.PSObject.TypeNames.Insert(0, 'KNAT.UpdateCatalogFile')
        $records.Add($record)
    }
    if ($records.Count -eq 0) { throw 'The update has no .msu or .cab file to download.' }
    return $records.ToArray()
}
