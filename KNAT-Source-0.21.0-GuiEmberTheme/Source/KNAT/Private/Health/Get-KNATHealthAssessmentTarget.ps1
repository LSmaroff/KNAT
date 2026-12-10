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
    $transports = New-Object System.Collections.Generic.List[string]
    $queryCount = 0
    $endpointHealth = $null
    $configMgrHealth = $null
    $taniumHealth = $null
    $windowsUpdateStatus = $null
    $endpointSecurityHealth = $null
    $windowsBaseline = $null

    try {
        try {
            $result = Get-KNATEndpointHealthTarget -Target $Target -TimeoutSeconds $TimeoutSeconds `
                -DiskWarningFreePercent $DiskWarningFreePercent -DiskCriticalFreePercent $DiskCriticalFreePercent
            $endpointHealth = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("EndpointHealth: $warning") }
        }
        catch { $warnings.Add("Endpoint health was unavailable. $($_.Exception.Message)") }

        try {
            $result = Get-KNATConfigMgrClientHealthTarget -Target $Target -TimeoutSeconds $TimeoutSeconds
            $configMgrHealth = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("ConfigMgr: $warning") }
        }
        catch { $warnings.Add("ConfigMgr client health was unavailable. $($_.Exception.Message)") }

        try {
            $result = Get-KNATTaniumClientHealthTarget -Target $Target -TimeoutSeconds $TimeoutSeconds `
                -IncludeServerNames $IncludeTaniumServerNames
            $taniumHealth = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("Tanium: $warning") }
        }
        catch { $warnings.Add("Tanium client health was unavailable. $($_.Exception.Message)") }

        try {
            $result = Get-KNATWindowsUpdateStatusTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -MaximumHotFixes $MaximumHotFixes
            $windowsUpdateStatus = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("WindowsUpdate: $warning") }
        }
        catch { $warnings.Add("Windows Update status was unavailable. $($_.Exception.Message)") }

        try {
            $result = Get-KNATEndpointSecurityHealthTarget -Target $Target -TimeoutSeconds $TimeoutSeconds `
                -IncludeManagementServerNames $IncludeSecurityManagementServerNames
            $endpointSecurityHealth = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("EndpointSecurity: $warning") }
        }
        catch { $warnings.Add("Endpoint-security client health was unavailable. $($_.Exception.Message)") }

        try {
            $result = Get-KNATWindowsBaselineTarget -Target $Target -TimeoutSeconds $TimeoutSeconds
            $windowsBaseline = $result.Data; $queryCount += $result.QueryCount; $transports.Add([string]$result.Transport)
            foreach ($warning in $result.Warnings) { $warnings.Add("WindowsBaseline: $warning") }
        }
        catch { $warnings.Add("Windows baseline evidence was unavailable. $($_.Exception.Message)") }

        $availableCount = 0
        foreach ($componentData in @($endpointHealth, $configMgrHealth, $taniumHealth, $windowsUpdateStatus, $endpointSecurityHealth, $windowsBaseline)) {
            if ($null -ne $componentData) { $availableCount++ }
        }
        if ($availableCount -eq 0) { throw 'No health-assessment evidence could be collected.' }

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
