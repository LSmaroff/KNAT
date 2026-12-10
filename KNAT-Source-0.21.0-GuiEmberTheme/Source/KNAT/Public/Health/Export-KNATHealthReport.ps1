function Export-KNATHealthReport {
    <#
    .SYNOPSIS
        Exports health-assessment results to a local CSV or JSON report.
    .DESCRIPTION
        Writes a local UTF-8 report. CSV contains a bounded flattened operational
        summary and omits management-server names. JSON retains nested assessment
        evidence. Network, URI, and provider-qualified output paths are rejected.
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
        $parent = Split-Path -Path $resolvedPath -Parent
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            if (-not $CreateDirectory) { throw "The report directory does not exist: $parent" }
            $null = New-Item -Path $parent -ItemType Directory -Force -ErrorAction Stop
        }
        if (Test-Path -LiteralPath $resolvedPath -PathType Leaf) {
            if (-not $Force) { throw "The health report already exists: $resolvedPath" }
        }

        $content = $null
        if ($selectedFormat -eq 'Csv') {
            $rows = @($items.ToArray() | ForEach-Object { ConvertTo-KNATHealthReportRow -InputObject $_ })
            $convertParameters = @{}
            if ($PSVersionTable.PSVersion.Major -lt 6) { $convertParameters.NoTypeInformation = $true }
            $content = (@($rows | ConvertTo-Csv @convertParameters) -join [Environment]::NewLine)
        }
        else {
            $records = @($items.ToArray() | ForEach-Object {
                $assessment = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Data'
                if ($null -eq $assessment -and $null -ne $_.PSObject.Properties['OverallState']) { $assessment = $_ }
                $errorObject = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Error'
                [pscustomobject]@{
                    ComputerName = if ($null -ne $assessment) { Get-KNATObjectPropertyValue -InputObject $assessment -Name 'ComputerName' } else { Get-KNATObjectPropertyValue -InputObject $_ -Name 'Target' }
                    Status       = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Status'
                    Succeeded    = Get-KNATObjectPropertyValue -InputObject $_ -Name 'Succeeded'
                    ErrorSummary = if ($null -eq $errorObject) { $null } else { Get-KNATObjectPropertyValue -InputObject $errorObject -Name 'Summary' }
                    Assessment   = $assessment
                }
            })
            $document = [pscustomobject]@{
                SchemaVersion = '1.0'
                GeneratedAt   = [datetimeoffset]::Now
                RecordCount   = $records.Count
                Records       = $records
            }
            $content = $document | ConvertTo-Json -Depth 12
        }

        $temporaryPath = Join-Path -Path $parent -ChildPath ('.' + [IO.Path]::GetFileName($resolvedPath) + '.' + [guid]::NewGuid().ToString('N') + '.tmp')
        try {
            $encoding = New-Object Text.UTF8Encoding($false)
            [IO.File]::WriteAllText($temporaryPath, ($content + [Environment]::NewLine), $encoding)
            if (Test-Path -LiteralPath $resolvedPath -PathType Leaf) { Remove-Item -LiteralPath $resolvedPath -Force -ErrorAction Stop }
            [IO.File]::Move($temporaryPath, $resolvedPath)
        }
        finally {
            if (Test-Path -LiteralPath $temporaryPath -PathType Leaf) { Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue }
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
