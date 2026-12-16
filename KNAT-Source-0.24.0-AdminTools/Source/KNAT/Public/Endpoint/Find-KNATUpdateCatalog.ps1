function Find-KNATUpdateCatalog {
    <#
    .SYNOPSIS
        Searches the Microsoft Update Catalog for an update by KB number.

    .DESCRIPTION
        Sends the search to https://www.catalog.update.microsoft.com and returns one record
        per update found: Title, Products, Classification, LastUpdated, Size, and UpdateId
        (for Save-KNATUpdateCatalogFile). -Product and -Architecture keep only titles that
        contain those words, for example -Product 'Windows 11' -Architecture x64. Nothing is
        downloaded or installed.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidatePattern('^(?i)(KB)?\d{6,8}$')][string]$KB,
        [string]$Product,
        [ValidateSet('Any', 'x64', 'x86', 'arm64')][string]$Architecture = 'Any',
        [ValidateRange(5, 600)][int]$TimeoutSeconds = 60
    )
    $number = ($KB -replace '(?i)^KB', '')
    $html = Invoke-KNATUpdateCatalogRequest -Uri ('https://www.catalog.update.microsoft.com/Search.aspx?q=KB{0}' -f $number) -TimeoutSeconds $TimeoutSeconds
    $decode = { param ([string]$Text) ([System.Net.WebUtility]::HtmlDecode($Text) -replace '\s+', ' ').Trim() }
    $cell = {
        param ([string]$Id, [int]$Column)
        $match = [regex]::Match($html, ('id="{0}_C{1}_R\d+"[^>]*>(.*?)</td>' -f [regex]::Escape($Id), $Column), 'Singleline')
        if ($match.Success) { return (& $decode ([regex]::Replace($match.Groups[1].Value, '<[^>]+>', ' '))) }
        return $null
    }
    $records = New-Object System.Collections.Generic.List[object]
    foreach ($link in [regex]::Matches($html, 'id="([0-9a-fA-F-]{36})_link"[^>]*>(.*?)</a>', 'Singleline')) {
        $id = $link.Groups[1].Value
        $title = & $decode $link.Groups[2].Value
        if (-not [string]::IsNullOrWhiteSpace($Product) -and $title.IndexOf($Product, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        if ($Architecture -ne 'Any') {
            $pattern = switch ($Architecture) { 'x64' { '(?i)x64|amd64' } 'x86' { '(?i)x86' } 'arm64' { '(?i)arm64' } }
            if ($title -notmatch $pattern) { continue }
        }
        $sizeMatch = [regex]::Match($html, ('id="{0}_size"[^>]*>([^<]+)<' -f [regex]::Escape($id)))
        $record = [pscustomobject]@{
            KB             = 'KB' + $number
            Title          = $title
            Products       = & $cell $id 2
            Classification = & $cell $id 3
            LastUpdated    = & $cell $id 4
            Size           = $(if ($sizeMatch.Success) { (& $decode $sizeMatch.Groups[1].Value) } else { $null })
            UpdateId       = $id
        }
        $record.PSObject.TypeNames.Insert(0, 'KNAT.UpdateCatalogEntry')
        $records.Add($record)
    }
    return $records.ToArray()
}
