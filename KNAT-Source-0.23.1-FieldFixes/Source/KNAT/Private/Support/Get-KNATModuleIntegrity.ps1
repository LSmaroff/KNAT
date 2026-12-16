function Get-KNATModuleIntegrity {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [switch]$IncludeHashes
    )

    $moduleRoot = Get-KNATApplicationRoot
    $manifestPath = Join-Path -Path $moduleRoot -ChildPath 'KNAT.psd1'
    $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath -ErrorAction Stop
    $rootPrefix = $moduleRoot.TrimEnd([char]92, [char]47) + [IO.Path]::DirectorySeparatorChar
    $records = New-Object 'System.Collections.Generic.List[object]'

    foreach ($entry in @($manifest.FileList)) {
        $relativePath = [string]$entry
        if ([string]::IsNullOrWhiteSpace($relativePath)) {
            continue
        }

        $fullPath = [IO.Path]::GetFullPath((Join-Path -Path $moduleRoot -ChildPath $relativePath))
        $isWithinModule = (
            $fullPath.Equals($moduleRoot, [StringComparison]::OrdinalIgnoreCase) -or
            $fullPath.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)
        )
        $exists = ($isWithinModule -and (Test-Path -LiteralPath $fullPath -PathType Leaf))
        $length = $null
        $sha256 = $null
        if ($exists) {
            $item = Get-Item -LiteralPath $fullPath -ErrorAction Stop
            $length = [int64]$item.Length
            if ($IncludeHashes) {
                $sha256 = Get-KNATFileSha256 -Path $fullPath
            }
        }

        $records.Add([pscustomobject]@{
            RelativePath = $relativePath
            Exists       = $exists
            SafePath     = $isWithinModule
            Length       = $length
            Sha256       = $sha256
        })
    }

    $missingCount = @($records | Where-Object { -not $_.Exists }).Count
    $unsafeCount = @($records | Where-Object { -not $_.SafePath }).Count
    $result = [pscustomobject]@{
        SchemaVersion  = '1.0'
        ManifestPath   = $manifestPath
        ExpectedCount  = $records.Count
        PresentCount   = @($records | Where-Object Exists).Count
        MissingCount   = $missingCount
        UnsafeCount    = $unsafeCount
        HashesIncluded = [bool]$IncludeHashes
        IsComplete     = ($missingCount -eq 0 -and $unsafeCount -eq 0)
        Records        = $records.ToArray()
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ModuleIntegrity')
    return $result
}
