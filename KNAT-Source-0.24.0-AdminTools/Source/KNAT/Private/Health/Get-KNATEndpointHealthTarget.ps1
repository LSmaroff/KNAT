function Get-KNATEndpointHealthTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 100)][int]$DiskWarningFreePercent = 15,
        [ValidateRange(0, 99)][int]$DiskCriticalFreePercent = 5
    )

    if ($DiskCriticalFreePercent -ge $DiskWarningFreePercent) {
        throw 'DiskCriticalFreePercent must be less than DiskWarningFreePercent.'
    }

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $context = $null
    $warnings = New-Object System.Collections.Generic.List[string]
    $failureMessages = New-Object System.Collections.Generic.List[string]
    $operatingSystemData = $null
    $hardwareData = $null
    $pendingRestartData = $null
    $queryCount = 0
    try {
        $context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        try {
            $result = Get-KNATOperatingSystemInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -Context $context
            $operatingSystemData = $result.Data
            $queryCount += $result.QueryCount
            foreach ($warning in $result.Warnings) { $warnings.Add("OperatingSystem: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Operating-system health evidence was unavailable. $($_.Exception.Message)")
        }

        try {
            $result = Get-KNATHardwareInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -Context $context
            $hardwareData = $result.Data
            $queryCount += $result.QueryCount
            foreach ($warning in $result.Warnings) { $warnings.Add("Hardware: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Hardware health evidence was unavailable. $($_.Exception.Message)")
        }

        try {
            $result = Get-KNATPendingRestartTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -Context $context
            $pendingRestartData = $result.Data
            $queryCount += $result.QueryCount
            foreach ($warning in $result.Warnings) { $warnings.Add("PendingRestart: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Pending-restart health evidence was unavailable. $($_.Exception.Message)")
        }

        if ($null -eq $operatingSystemData -and $null -eq $hardwareData -and $null -eq $pendingRestartData) {
            # Keep the reasons (for example 'Access is denied.') so the failure can be classified.
            $causes = @($failureMessages.ToArray() | ForEach-Object { ([string]$_).Trim() } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
            throw ((@('No endpoint-health evidence could be collected.') + $causes) -join ' ')
        }
        $data = New-KNATEndpointHealthData -ComputerName $Target.ComputerName `
            -OperatingSystemData $operatingSystemData -HardwareData $hardwareData `
            -PendingRestartData $pendingRestartData -DiskWarningFreePercent $DiskWarningFreePercent `
            -DiskCriticalFreePercent $DiskCriticalFreePercent -CollectionWarnings $warnings.ToArray()
        return New-KNATInventoryProviderResult -Target $Target -Provider 'KNAT.Health' `
            -Transport $context.Transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }
}
