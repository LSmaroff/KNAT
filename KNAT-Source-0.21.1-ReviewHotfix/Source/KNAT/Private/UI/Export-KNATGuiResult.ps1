function Export-KNATGuiResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$InputObject,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [Parameter(Mandatory)][ValidateSet('Csv','Json')][string]$Format
    )

    $records = @($InputObject | Where-Object { $null -ne $_ })
    if ($records.Count -eq 0) {
        throw 'At least one GUI result is required for export.'
    }

    $resolvedPath = Resolve-KNATLocalGuiExportPath -Path $Path -Format $Format
    $parent = Split-Path -Path $resolvedPath -Parent
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
        throw "The GUI export directory does not exist: $parent"
    }

    if ($Format -eq 'Json') {
        $document = [pscustomobject]@{
            SchemaVersion = '1.0'
            GeneratedAt   = [datetimeoffset]::Now
            RecordCount   = $records.Count
            Records       = $records
        }
        Write-KNATJsonFile -Path $resolvedPath -InputObject $document
    }
    else {
        $rows = @($records | ForEach-Object {
            $item = $_
            $row = [ordered]@{}
            $properties = @($item.PSObject.Properties)
            if ($properties.Count -eq 0) {
                $row.Value = [string]$item
            }
            else {
                foreach ($property in $properties) {
                    $value = $property.Value
                    if ($null -eq $value -or $value -is [string] -or $value -is [ValueType]) {
                        $row[$property.Name] = $value
                    }
                    else {
                        $row[$property.Name] = [string]($value | ConvertTo-Json -Depth 8 -Compress)
                    }
                }
            }
            [pscustomobject]$row
        })
        $convertParameters = @{}
        if ($PSVersionTable.PSVersion.Major -lt 6) {
            $convertParameters.NoTypeInformation = $true
        }
        $content = (@($rows | ConvertTo-Csv @convertParameters) -join [Environment]::NewLine)
        $encoding = New-Object Text.UTF8Encoding($false)
        $temporaryPath = Join-Path -Path $parent -ChildPath ('.{0}.tmp' -f [guid]::NewGuid().ToString('N'))
        $backupPath = Join-Path -Path $parent -ChildPath ('.{0}.bak' -f [guid]::NewGuid().ToString('N'))
        try {
            [IO.File]::WriteAllText($temporaryPath, $content + [Environment]::NewLine, $encoding)
            if (Test-Path -LiteralPath $resolvedPath -PathType Leaf) {
                [IO.File]::Replace($temporaryPath, $resolvedPath, $backupPath, $true)
            }
            else {
                [IO.File]::Move($temporaryPath, $resolvedPath)
            }
        }
        finally {
            if (Test-Path -LiteralPath $temporaryPath -PathType Leaf) {
                Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
            }
            if (Test-Path -LiteralPath $backupPath -PathType Leaf) {
                Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
            }
        }
    }

    $artifact = [pscustomobject]@{
        SchemaVersion = '1.0'
        Path          = $resolvedPath
        Format        = $Format
        RecordCount   = $records.Count
        Length        = (Get-Item -LiteralPath $resolvedPath -ErrorAction Stop).Length
        ExportedAt    = [datetimeoffset]::Now
    }
    $artifact.PSObject.TypeNames.Insert(0, 'KNAT.GuiExportArtifact')
    return $artifact
}
