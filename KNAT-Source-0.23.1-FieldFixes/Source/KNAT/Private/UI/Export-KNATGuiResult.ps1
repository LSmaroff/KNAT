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
        # Dates are written as ISO 8601 text with their offset in every PowerShell host.
        $jsonRecords = New-Object 'System.Collections.Generic.List[object]'
        foreach ($record in $records) {
            $jsonRecords.Add((ConvertTo-KNATGuiJsonValue -InputObject $record))
        }
        $document = [pscustomobject]@{
            SchemaVersion = '1.0'
            GeneratedAt   = ConvertTo-KNATGuiJsonValue -InputObject ([datetimeoffset]::Now)
            RecordCount   = $records.Count
            Records       = $jsonRecords.ToArray()
        }
        Write-KNATJsonFile -Path $resolvedPath -InputObject $document
    }
    else {
        # Text cells go through ConvertTo-KNATCsvSafeValue so a spreadsheet does not run
        # collected text that starts with = + - @ as a formula. Numbers and other non-text
        # values are written unchanged. Nested values are written as JSON; a collection is
        # copied into a new list first, so one item stays a JSON array, no items becomes []
        # rather than an empty cell, and Windows PowerShell 5.1 does not wrap the array.
        $rows = @($records | ForEach-Object {
            $item = $_
            $row = [ordered]@{}
            $properties = @($item.PSObject.Properties)
            if ($properties.Count -eq 0) {
                $row.Value = ConvertTo-KNATCsvSafeValue -Value ([string]$item)
            }
            else {
                foreach ($property in $properties) {
                    $value = $property.Value
                    if ($null -eq $value -or ($value -is [ValueType] -and $value -isnot [char])) {
                        $row[$property.Name] = $value
                    }
                    elseif ($value -is [string] -or $value -is [char]) {
                        $row[$property.Name] = ConvertTo-KNATCsvSafeValue -Value $value
                    }
                    elseif ($value -is [version] -or $value -is [uri] -or $value -is [System.Net.IPAddress] -or
                        $value.GetType().FullName -eq 'System.Management.Automation.SemanticVersion') {
                        $row[$property.Name] = ConvertTo-KNATCsvSafeValue -Value ([string]$value)
                    }
                    elseif ($value -is [System.Collections.IEnumerable] -and $value -isnot [System.Collections.IDictionary]) {
                        $elements = New-Object 'System.Collections.Generic.List[object]'
                        foreach ($element in $value) {
                            $elements.Add($element)
                        }
                        $row[$property.Name] = ConvertTo-KNATCsvSafeValue -Value ([string](ConvertTo-Json -InputObject $elements.ToArray() -Depth 8 -Compress))
                    }
                    else {
                        $row[$property.Name] = ConvertTo-KNATCsvSafeValue -Value ([string](ConvertTo-Json -InputObject $value -Depth 8 -Compress))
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
