function Get-KNATHealthAssessmentTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 300,
        [ValidateRange(1, 100)][int]$DiskWarningFreePercent = 15,
        [ValidateRange(0, 99)][int]$DiskCriticalFreePercent = 5,
        [ValidateRange(1, 100)][int]$MaximumHotFixes = 10,
        [bool]$IncludeTaniumServerNames = $false,
        [bool]$IncludeSecurityManagementServerNames = $false
    )

    if ($DiskCriticalFreePercent -ge $DiskWarningFreePercent) {
        throw 'DiskCriticalFreePercent must be less than DiskWarningFreePercent.'
    }

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $warnings = New-Object System.Collections.Generic.List[string]
    $failureMessages = New-Object System.Collections.Generic.List[string]
    $transports = New-Object System.Collections.Generic.List[string]
    $queryCount = 0
    $endpointHealth = $null
    $configMgrHealth = $null
    $taniumHealth = $null
    $windowsUpdateStatus = $null
    $endpointSecurityHealth = $null
    $windowsBaseline = $null

    # TimeoutSeconds is also the worker deadline for this target. Keep a reserve for module import
    # and result handling, and give each remaining component an equal share of what is left, so a
    # stalled component fails inside its own catch block (keeping the other components' evidence)
    # instead of reaching the worker deadline, which discards all of it.
    $budgetSeconds = $TimeoutSeconds - [Math]::Min(30.0, [Math]::Max(1.0, $TimeoutSeconds * 0.2))
    $getComponentTimeout = {
        param([int]$RemainingComponents)
        $remainingSeconds = $budgetSeconds - $stopwatch.Elapsed.TotalSeconds
        [int][Math]::Max(1, [Math]::Floor($remainingSeconds / $RemainingComponents))
    }

    try {
        try {
            $result = Get-KNATEndpointHealthTarget -Target $Target -TimeoutSeconds (& $getComponentTimeout 6) `
                -DiskWarningFreePercent $DiskWarningFreePercent -DiskCriticalFreePercent $DiskCriticalFreePercent
            $endpointHealth = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("EndpointHealth: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Endpoint health was unavailable. $($_.Exception.Message)")
        }

        try {
            $result = Get-KNATConfigMgrClientHealthTarget -Target $Target -TimeoutSeconds (& $getComponentTimeout 5)
            $configMgrHealth = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("ConfigMgr: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("ConfigMgr client health was unavailable. $($_.Exception.Message)")
        }

        try {
            $result = Get-KNATTaniumClientHealthTarget -Target $Target -TimeoutSeconds (& $getComponentTimeout 4) `
                -IncludeServerNames $IncludeTaniumServerNames
            $taniumHealth = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("Tanium: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Tanium client health was unavailable. $($_.Exception.Message)")
        }

        try {
            $result = Get-KNATWindowsUpdateStatusTarget -Target $Target -TimeoutSeconds (& $getComponentTimeout 3) -MaximumHotFixes $MaximumHotFixes
            $windowsUpdateStatus = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("WindowsUpdate: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Windows Update status was unavailable. $($_.Exception.Message)")
        }

        try {
            $result = Get-KNATEndpointSecurityHealthTarget -Target $Target -TimeoutSeconds (& $getComponentTimeout 2) `
                -IncludeManagementServerNames $IncludeSecurityManagementServerNames
            $endpointSecurityHealth = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("EndpointSecurity: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Endpoint-security client health was unavailable. $($_.Exception.Message)")
        }

        try {
            $result = Get-KNATWindowsBaselineTarget -Target $Target -TimeoutSeconds (& $getComponentTimeout 1)
            $windowsBaseline = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("WindowsBaseline: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Windows baseline evidence was unavailable. $($_.Exception.Message)")
        }

        $availableCount = 0
        foreach ($componentData in @($endpointHealth, $configMgrHealth, $taniumHealth, $windowsUpdateStatus, $endpointSecurityHealth, $windowsBaseline)) {
            if ($null -ne $componentData) { $availableCount++ }
        }
        if ($availableCount -eq 0) {
            # Keep the collectors' reasons (for example 'Access is denied.') so the worker can
            # classify the failure and the operator can see its cause.
            $causes = @($failureMessages.ToArray() | ForEach-Object { ([string]$_).Trim() } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
            throw ((@('No health-assessment evidence could be collected.') + $causes) -join ' ')
        }

        $data = New-KNATHealthAssessmentData -ComputerName $Target.ComputerName `
            -EndpointHealth $endpointHealth -ConfigMgrHealth $configMgrHealth -TaniumHealth $taniumHealth `
            -WindowsUpdateStatus $windowsUpdateStatus -EndpointSecurityHealth $endpointSecurityHealth `
            -WindowsBaseline $windowsBaseline -CollectionWarnings $warnings.ToArray()
        $uniqueTransports = @($transports.ToArray() | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
        $transport = if ($uniqueTransports.Count -eq 1) { $uniqueTransports[0] } elseif ($uniqueTransports.Count -gt 1) { 'Multiple' } else { 'Unknown' }
        return New-KNATInventoryProviderResult -Target $Target -Provider 'KNAT.HealthAssessment' `
            -Transport $transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally { $stopwatch.Stop() }
}
