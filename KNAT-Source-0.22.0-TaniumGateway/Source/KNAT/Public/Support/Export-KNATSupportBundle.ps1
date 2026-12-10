function Export-KNATSupportBundle {
    <#
    .SYNOPSIS
        Creates a local KNAT diagnostic support bundle.

    .DESCRIPTION
        Writes a ZIP containing a diagnostic snapshot and a content description.
        Effective configuration and bounded local application-log events are opt-in.
        With IncludeLogs, logs.json is a JSON array of the most recent LogTail events
        from the newest daily application logs (at most seven days), including the
        temporary fallback log; README.txt lists the event count and the dates.
        Network, URI, provider-qualified, wildcard, and mapped-network paths are rejected.
        No Tanium API token is ever included: the saved-token folder is not read, and any
        text that looks like a token is replaced with token-[REDACTED].
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([pscustomobject])]
    param (
        [string]$Path,
        [object]$Configuration,
        [switch]$IncludeConfiguration,
        [switch]$IncludeLogs,
        [ValidateRange(1, 5000)][int]$LogTail = 200,
        [switch]$CreateDirectory,
        [switch]$Force
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        $supportRoot = Join-Path -Path (Get-KNATDataRoot -EnsureExists) -ChildPath 'Support'
        $Path = Join-Path -Path $supportRoot -ChildPath ('KNAT-Support-{0}.zip' -f [datetime]::Now.ToString('yyyyMMdd-HHmmss'))
        $CreateDirectory = $true
    }
    $resolvedPath = Resolve-KNATLocalSupportBundlePath -Path $Path
    # The path was validated as a Windows file-system path, so check, create, and write it
    # through the same Windows namespace rather than through PowerShell drive names.
    $parent = [IO.Path]::GetDirectoryName($resolvedPath)
    if (-not [IO.Directory]::Exists($parent)) {
        if (-not $CreateDirectory) {
            throw "The support-bundle directory does not exist: $parent"
        }
        $null = [IO.Directory]::CreateDirectory($parent)
    }
    if ([IO.File]::Exists($resolvedPath) -and -not $Force) {
        throw "The support bundle already exists: $resolvedPath"
    }
    if (-not $PSCmdlet.ShouldProcess($resolvedPath, 'Create KNAT diagnostic support bundle')) {
        return
    }

    $configurationResult = $Configuration
    if ($null -eq $configurationResult) {
        $configurationResult = Get-KNATConfiguration -DoNotUpdateLastValid
    }
    $effectiveConfiguration = if ($null -ne $configurationResult.PSObject.Properties['EffectiveConfiguration']) {
        $configurationResult.EffectiveConfiguration
    }
    else {
        $configurationResult
    }

    $operationId = [guid]::NewGuid()
    $stagingRoot = Get-KNATTemporaryRoot -OperationId $operationId -EnsureExists
    $temporaryZip = [IO.Path]::Combine($parent, ('.' + [IO.Path]::GetFileName($resolvedPath) + '.' + $operationId.ToString('N') + '.tmp'))
    $encoding = New-Object Text.UTF8Encoding($false)
    $fileCount = 0
    try {
        $snapshot = Get-KNATDiagnosticSnapshot -Configuration $configurationResult
        # The file stores GeneratedAt as ISO 8601 text with its offset. Windows PowerShell 5.1
        # would otherwise write "\/Date(ms)\/", which drops the offset.
        $snapshotDocument = [ordered]@{}
        foreach ($property in $snapshot.PSObject.Properties) {
            $snapshotDocument[$property.Name] = $property.Value
        }
        $snapshotDocument['GeneratedAt'] = ([datetimeoffset]$snapshot.GeneratedAt).ToString('o', [System.Globalization.CultureInfo]::InvariantCulture)
        [IO.File]::WriteAllText(
            (Join-Path $stagingRoot 'diagnostics.json'),
            ((ConvertTo-Json -InputObject ([pscustomobject]$snapshotDocument) -Depth 16) + [Environment]::NewLine),
            $encoding
        )

        $events = @()
        $logDates = New-Object System.Collections.Generic.List[string]
        $logReadErrors = New-Object System.Collections.Generic.List[string]
        if ($IncludeLogs) {
            # The most recent LogTail events from the newest daily logs (at most seven days), both
            # from the normal log folder and from the temporary folder that Write-KNATLogEvent
            # falls back to when the normal log cannot be written. Get-KNATLog skips damaged lines,
            # and a file that cannot be read is listed in README.txt instead of failing the bundle.
            $logRoots = @(
                [IO.Path]::GetDirectoryName((Get-KNATLogPath)),
                (Join-Path -Path (Get-KNATTemporaryRoot) -ChildPath 'Logs\Application')
            )
            $logFilesByDate = @{}
            foreach ($logRoot in $logRoots) {
                if (-not [IO.Directory]::Exists($logRoot)) {
                    continue
                }
                foreach ($logFile in @(Get-ChildItem -LiteralPath $logRoot -Filter 'knat-application-*.jsonl' -File -ErrorAction SilentlyContinue)) {
                    if ($logFile.Name -notmatch '^knat-application-(?<date>[0-9]{8})\.jsonl$') {
                        continue
                    }
                    $dateKey = $Matches['date']
                    if (-not $logFilesByDate.ContainsKey($dateKey)) {
                        $logFilesByDate[$dateKey] = New-Object System.Collections.Generic.List[string]
                    }
                    if ($logFilesByDate[$dateKey] -notcontains $logFile.FullName) {
                        $logFilesByDate[$dateKey].Add($logFile.FullName)
                    }
                }
            }

            $remaining = $LogTail
            $dailyEvents = New-Object System.Collections.Generic.List[object]
            foreach ($dateKey in @($logFilesByDate.Keys | Sort-Object -Descending | Select-Object -First 7)) {
                if ($remaining -le 0) {
                    break
                }
                $dayFiles = @($logFilesByDate[$dateKey])
                $dayEvents = @(
                    foreach ($dayFile in $dayFiles) {
                        try {
                            Get-KNATLog -Path $dayFile -Tail $remaining
                        }
                        catch {
                            $logReadErrors.Add(('{0}: {1}' -f [IO.Path]::GetFileName($dayFile), $_.Exception.Message))
                        }
                    }
                )
                if ($dayFiles.Count -gt 1) {
                    # Put the normal and the fallback log of one day back in time order.
                    $dayEvents = @($dayEvents | Sort-Object -Property @{
                            Expression = {
                                $timestampProperty = $_.PSObject.Properties['Timestamp']
                                if ($null -ne $timestampProperty -and $timestampProperty.Value -is [datetime]) {
                                    ([datetime]$timestampProperty.Value).ToUniversalTime()
                                }
                                else {
                                    [datetime]::MinValue
                                }
                            }
                        })
                }
                if ($dayEvents.Count -gt $remaining) {
                    $dayEvents = @($dayEvents | Select-Object -Last $remaining)
                }
                if ($dayEvents.Count -gt 0) {
                    $dailyEvents.Insert(0, $dayEvents)
                    $logDates.Insert(0, ('{0}-{1}-{2}' -f $dateKey.Substring(0, 4), $dateKey.Substring(4, 2), $dateKey.Substring(6, 2)))
                    $remaining -= $dayEvents.Count
                }
            }
            $events = @(foreach ($dayChunk in $dailyEvents) { $dayChunk })
            foreach ($logReadError in $logReadErrors) {
                Write-Warning "A log file was left out of the support bundle. $logReadError"
            }
        }

        $description = @(
            'KNAT diagnostic support bundle'
            ('Generated: {0}' -f [datetimeoffset]::Now.ToString('o'))
            'diagnostics.json: local runtime, validation, GUI, path, and module-integrity information.'
            ('configuration.json included: {0}' -f [bool]$IncludeConfiguration)
            ('logs.json included: {0}' -f [bool]$IncludeLogs)
            if ($IncludeLogs) {
                $logDateText = if ($logDates.Count -gt 0) { $logDates.ToArray() -join ', ' } else { 'none found' }
                ('logs.json events: {0} (the most recent, up to {1}; application-log dates: {2})' -f $events.Count, $LogTail, $logDateText)
                foreach ($logReadError in $logReadErrors) {
                    ('logs.json could not read {0}' -f $logReadError)
                }
            }
            'No remote inventory or DRA provider discovery was performed while creating this bundle.'
            'No Tanium API token is included. Tanium Gateway was not contacted.'
        ) -join [Environment]::NewLine
        [IO.File]::WriteAllText((Join-Path $stagingRoot 'README.txt'), ($description + [Environment]::NewLine), $encoding)

        if ($IncludeConfiguration) {
            $protectedConfiguration = Protect-KNATLogData -InputObject $effectiveConfiguration
            [IO.File]::WriteAllText(
                (Join-Path $stagingRoot 'configuration.json'),
                ((ConvertTo-Json -InputObject $protectedConfiguration -Depth 16) + [Environment]::NewLine),
                $encoding
            )
        }
        if ($IncludeLogs) {
            $protectedEvents = Protect-KNATLogData -InputObject $events
            # -InputObject with @() keeps a JSON array for zero and one event; piping would write
            # nothing for zero events and a bare object for one.
            [IO.File]::WriteAllText(
                (Join-Path $stagingRoot 'logs.json'),
                ((ConvertTo-Json -InputObject @($protectedEvents) -Depth 16) + [Environment]::NewLine),
                $encoding
            )
        }

        # Guard: nothing that looks like a Tanium API token leaves the computer in a bundle, even
        # if one reached a log event. The saved-token folder (%LOCALAPPDATA%\KNAT\Secrets) is
        # never read; only the files written above are in the staging folder.
        foreach ($stagedFile in @(Get-ChildItem -LiteralPath $stagingRoot -File -Recurse -ErrorAction Stop)) {
            $stagedText = [IO.File]::ReadAllText($stagedFile.FullName, $encoding)
            $scrubbedText = Protect-KNATTaniumText -Text $stagedText
            if (-not [string]::Equals($stagedText, $scrubbedText, [StringComparison]::Ordinal)) {
                [IO.File]::WriteAllText($stagedFile.FullName, $scrubbedText, $encoding)
            }
        }

        $fileCount = @(Get-ChildItem -LiteralPath $stagingRoot -File -Recurse -ErrorAction Stop).Count
        Add-Type -AssemblyName System.IO.Compression -ErrorAction SilentlyContinue
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        if ($null -eq ('System.IO.Compression.ZipFile' -as [type])) {
            throw 'The .NET ZIP archive service is unavailable in this PowerShell runtime.'
        }
        [IO.Compression.ZipFile]::CreateFromDirectory(
            $stagingRoot,
            $temporaryZip,
            [IO.Compression.CompressionLevel]::Optimal,
            $false
        )
        if ([IO.File]::Exists($resolvedPath)) {
            # -Force replaces an existing bundle, including a read-only one, as Remove-Item -Force did.
            [IO.File]::SetAttributes($resolvedPath, [IO.FileAttributes]::Normal)
            [IO.File]::Delete($resolvedPath)
        }
        [IO.File]::Move($temporaryZip, $resolvedPath)
    }
    finally {
        if ([IO.File]::Exists($temporaryZip)) {
            try { [IO.File]::Delete($temporaryZip) } catch { }
        }
        if (Test-Path -LiteralPath $stagingRoot -PathType Container) {
            Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $artifact = [pscustomobject]@{
        SchemaVersion         = '1.0'
        Path                  = $resolvedPath
        Sha256                = Get-KNATFileSha256 -Path $resolvedPath
        FileCount             = $fileCount
        IncludedConfiguration = [bool]$IncludeConfiguration
        IncludedLogs          = [bool]$IncludeLogs
        LogTail               = if ($IncludeLogs) { $LogTail } else { 0 }
        IsLocalPath           = $true
        CreatedAt             = [datetimeoffset]::Now
    }
    $artifact.PSObject.TypeNames.Insert(0, 'KNAT.SupportBundle')
    return $artifact
}
