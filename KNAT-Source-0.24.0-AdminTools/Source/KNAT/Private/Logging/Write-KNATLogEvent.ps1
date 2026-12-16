function Write-KNATLogEvent {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ValueFromPipeline)]
        [ValidateNotNull()]
        [object]$Event,

        [string]$Path,
        [string]$LogRoot,
        [bool]$AllowTemporaryFallback = $true
    )

    process {
        if ($Event.PSObject.TypeNames[0] -ne 'KNAT.LogEvent') {
            throw 'Event must be a KNAT.LogEvent object.'
        }
        if (-not [string]::IsNullOrWhiteSpace($Path) -and
            -not [string]::IsNullOrWhiteSpace($LogRoot)) {
            throw 'Specify either Path or LogRoot, not both.'
        }

        $primaryPath = $Path
        if ([string]::IsNullOrWhiteSpace($primaryPath)) {
            $primaryPath = Get-KNATLogPath -LogRoot $LogRoot -EnsureDirectory
        }
        elseif (-not [IO.Path]::IsPathRooted($primaryPath)) {
            throw "Log path must be absolute: $primaryPath"
        }
        else {
            $primaryPath = [IO.Path]::GetFullPath($primaryPath)
        }

        $safeEvent = Protect-KNATLogData -InputObject $Event
        $json = ConvertTo-Json -InputObject $safeEvent -Depth 24 -Compress
        $writtenPath = $primaryPath
        $fallbackUsed = $false
        $primaryError = $null

        # With a fallback available, a log file that another program keeps open is given up on
        # sooner than the default wait.
        $primaryTimeoutMilliseconds = if ($AllowTemporaryFallback) { 5000 } else { 30000 }
        try {
            Write-KNATJsonLine -Path $primaryPath -Json $json -TimeoutMilliseconds $primaryTimeoutMilliseconds
        }
        catch {
            $primaryError = $_.Exception.Message
            if (-not $AllowTemporaryFallback) {
                throw
            }

            $fallbackRoot = Join-Path -Path (Get-KNATTemporaryRoot) -ChildPath 'Logs\Application'
            $writtenPath = Get-KNATLogPath -LogRoot $fallbackRoot -EnsureDirectory
            Write-KNATJsonLine -Path $writtenPath -Json $json
            $fallbackUsed = $true
        }

        $result = [pscustomobject]@{
            SchemaVersion = '1.0'
            Path          = $writtenPath
            PrimaryPath   = $primaryPath
            FallbackUsed  = $fallbackUsed
            PrimaryError  = $primaryError
            BytesWritten  = ([Text.Encoding]::UTF8.GetByteCount($json + [Environment]::NewLine))
            WrittenAt     = [datetime]::Now
        }
        $result.PSObject.TypeNames.Insert(0, 'KNAT.LogWriteResult')
        return $result
    }
}
