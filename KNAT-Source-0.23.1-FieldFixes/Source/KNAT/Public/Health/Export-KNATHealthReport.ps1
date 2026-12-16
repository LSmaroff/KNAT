function Export-KNATHealthReport {
    <#
    .SYNOPSIS
        Exports health-assessment results to a local CSV or JSON report.
    .DESCRIPTION
        Writes a local UTF-8 report. CSV contains a bounded flattened operational
        summary and omits management-server names. A consolidated assessment fills
        every component column; a single-component result (for example from
        Get-KNATEndpointHealth) fills only its own columns and leaves OverallState
        blank. CSV text that begins with =, +, -, @, a tab, or a line break is
        prefixed with an apostrophe so spreadsheet programs show it as text. JSON
        retains nested assessment evidence. Network, URI, and provider-qualified
        output paths, and drive letters that are not local Windows drives, are
        rejected.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)][object[]]$InputObject,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [ValidateSet('Auto','Csv','Json')][string]$Format = 'Auto',
        [switch]$CreateDirectory,
        [switch]$Force
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { if ($null -ne $item) { $items.Add($item) } } }
    end {
        if ($items.Count -eq 0) { throw 'At least one health-assessment result is required.' }
        $selectedFormat = $Format
        if ($selectedFormat -eq 'Auto') {
            $extension = [IO.Path]::GetExtension($Path)
            if ($extension -ieq '.csv') { $selectedFormat = 'Csv' }
            elseif ($extension -ieq '.json' -or [string]::IsNullOrWhiteSpace($extension)) { $selectedFormat = 'Json' }
            else { throw 'Automatic report format selection supports only .csv or .json paths.' }
        }
        $resolvedPath = Resolve-KNATLocalHealthReportPath -Path $Path -Format $selectedFormat
        # The path was validated as a Windows file-system path, so check, create, and write it
        # through the same Windows namespace rather than through PowerShell drive names.
        $parent = [IO.Path]::GetDirectoryName($resolvedPath)
        if (-not [IO.Directory]::Exists($parent)) {
            if (-not $CreateDirectory) { throw "The report directory does not exist: $parent" }
            $null = [IO.Directory]::CreateDirectory($parent)
        }
        if ([IO.File]::Exists($resolvedPath)) {
            if (-not $Force) { throw "The health report already exists: $resolvedPath" }
        }

        $content = $null
        if ($selectedFormat -eq 'Csv') {
            $rows = @($items.ToArray() | ForEach-Object { ConvertTo-KNATHealthReportRow -InputObject $_ })
            # Endpoint-reported text (for example the OEM model or agent versions) must not be
            # evaluated as a formula when the report is opened in a spreadsheet program.
            foreach ($row in $rows) {
                foreach ($property in @($row.PSObject.Properties)) {
                    if ($property.Value -is [string]) { $property.Value = ConvertTo-KNATCsvSafeValue -Value $property.Value }
                }
            }
            $convertParameters = @{}
            if ($PSVersionTable.PSVersion.Major -lt 6) { $convertParameters.NoTypeInformation = $true }
            $content = (@($rows | ConvertTo-Csv @convertParameters) -join [Environment]::NewLine)
        }
        else {
            $healthTypePattern = '^(Deserialized\.)?KNAT\.(HealthAssessment|EndpointHealth|ConfigMgrClientHealth|TaniumClientHealth|WindowsUpdateStatus|EndpointSecurityHealth|WindowsBaseline)$'
            $records = @($items.ToArray() | ForEach-Object {
                $assessment = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Data'
                if ($null -eq $assessment -and
                    ($null -ne $_.PSObject.Properties['OverallState'] -or @(@($_.PSObject.TypeNames) -match $healthTypePattern).Count -gt 0)) {
                    $assessment = $_
                }
                $errorObject = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Error'
                # Skipped and cancelled results carry Data without a ComputerName.
                $computerName = if ($null -ne $assessment) { Get-KNATObjectPropertyValue -InputObject $assessment -Name 'ComputerName' } else { $null }
                if ([string]::IsNullOrWhiteSpace([string]$computerName)) { $computerName = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Target' }
                [pscustomobject]@{
                    ComputerName = $computerName
                    Status       = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Status'
                    Succeeded    = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Succeeded'
                    ErrorSummary = if ($null -eq $errorObject) { $null } else { Get-KNATObjectPropertyValue -InputObject $errorObject -Name 'Summary' }
                    Assessment   = $assessment
                }
            })
            # Every date is written as ISO 8601 text with its offset. Windows PowerShell 5.1 would
            # otherwise write "\/Date(ms)\/", which drops the offset. Other values are kept as
            # they are, so the JSON is otherwise unchanged.
            $convertDates = {
                param ($Value, [int]$Depth)
                if ($null -eq $Value) { return $null }
                if ($Value -is [datetimeoffset] -or $Value -is [datetime]) {
                    return $Value.ToString('o', [System.Globalization.CultureInfo]::InvariantCulture)
                }
                if ($Depth -ge 32 -or
                    $Value -is [string] -or $Value -is [char] -or $Value -is [bool] -or
                    $Value -is [decimal] -or $Value -is [guid] -or $Value -is [timespan] -or
                    $Value -is [enum] -or $Value.GetType().IsPrimitive) {
                    return $Value
                }
                if ($Value -is [System.Collections.IDictionary]) {
                    $dictionary = [ordered]@{}
                    foreach ($key in @($Value.Keys)) {
                        $dictionary[[string]$key] = & $convertDates $Value[$key] ($Depth + 1)
                    }
                    return $dictionary
                }
                # [pscustomobject] means PSObject, which also matches any PSObject-wrapped .NET
                # object; only true custom objects are rebuilt.
                if ($Value -is [System.Management.Automation.PSCustomObject]) {
                    $properties = [ordered]@{}
                    foreach ($property in @($Value.PSObject.Properties)) {
                        $propertyValue = $null
                        try { $propertyValue = $property.Value } catch { $propertyValue = $null }
                        $properties[$property.Name] = & $convertDates $propertyValue ($Depth + 1)
                    }
                    return [pscustomobject]$properties
                }
                if ($Value -is [System.Collections.IEnumerable]) {
                    $elements = @(foreach ($element in $Value) { , (& $convertDates $element ($Depth + 1)) })
                    return , $elements
                }
                return $Value
            }
            $document = [pscustomobject]@{
                SchemaVersion = '1.0'
                GeneratedAt   = [datetimeoffset]::Now.ToString('o', [System.Globalization.CultureInfo]::InvariantCulture)
                RecordCount   = $records.Count
                Records       = @(foreach ($record in $records) { , (& $convertDates $record 0) })
            }
            $content = ConvertTo-Json -InputObject $document -Depth 12
        }

        $temporaryPath = [IO.Path]::Combine($parent, ('.' + [IO.Path]::GetFileName($resolvedPath) + '.' + [guid]::NewGuid().ToString('N') + '.tmp'))
        try {
            $encoding = New-Object Text.UTF8Encoding($false)
            [IO.File]::WriteAllText($temporaryPath, ($content + [Environment]::NewLine), $encoding)
            if ([IO.File]::Exists($resolvedPath)) {
                # -Force replaces an existing report, including a read-only one, as Remove-Item -Force did.
                [IO.File]::SetAttributes($resolvedPath, [IO.FileAttributes]::Normal)
                [IO.File]::Delete($resolvedPath)
            }
            [IO.File]::Move($temporaryPath, $resolvedPath)
        }
        finally {
            if ([IO.File]::Exists($temporaryPath)) {
                try { [IO.File]::Delete($temporaryPath) } catch { }
            }
        }

        $artifact = [pscustomobject]@{
            SchemaVersion          = '1.0'
            Path                   = $resolvedPath
            Format                 = $selectedFormat
            RecordCount            = $items.Count
            NestedEvidenceIncluded = ($selectedFormat -eq 'Json')
            ManagementServersInCsv = $false
            IsLocalPath            = $true
            CreatedAt              = [datetimeoffset]::Now
        }
        $artifact.PSObject.TypeNames.Insert(0, 'KNAT.HealthReportArtifact')
        return $artifact
    }
}
