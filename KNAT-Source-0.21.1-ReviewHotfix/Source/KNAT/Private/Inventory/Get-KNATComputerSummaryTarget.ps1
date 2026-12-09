function Get-KNATComputerSummaryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $context = $null
    $warnings = New-Object System.Collections.Generic.List[string]
    $operatingSystemData = $null
    $hardwareData = $null
    $networkData = $null
    $queryCount = 0
    try {
        $context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        try {
            $operatingSystemResult = Get-KNATOperatingSystemInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -Context $context
            $operatingSystemData = $operatingSystemResult.Data
            $queryCount += $operatingSystemResult.QueryCount
            foreach ($warning in $operatingSystemResult.Warnings) { $warnings.Add("OperatingSystem: $warning") }
        }
        catch { $warnings.Add("Operating-system inventory failed. $($_.Exception.Message)") }

        try {
            $hardwareResult = Get-KNATHardwareInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -Context $context
            $hardwareData = $hardwareResult.Data
            $queryCount += $hardwareResult.QueryCount
            foreach ($warning in $hardwareResult.Warnings) { $warnings.Add("Hardware: $warning") }
        }
        catch { $warnings.Add("Hardware inventory failed. $($_.Exception.Message)") }


        try {
            $networkResult = Get-KNATNetworkInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -Context $context
            $networkData = $networkResult.Data
            $queryCount += $networkResult.QueryCount
            foreach ($warning in $networkResult.Warnings) { $warnings.Add("Network: $warning") }
        }
        catch { $warnings.Add("Network inventory failed. $($_.Exception.Message)") }

        if ($null -eq $operatingSystemData -and $null -eq $hardwareData) {
            throw 'Operating-system and hardware inventory both failed.'
        }

        $systemDriveRecord = $null
        if ($null -ne $hardwareData -and $null -ne $operatingSystemData) {
            $systemDriveRecord = @($hardwareData.FixedDisks | Where-Object DeviceId -eq $operatingSystemData.SystemDrive | Select-Object -First 1)[0]
        }
        $processorSummary = $null
        if ($null -ne $hardwareData -and @($hardwareData.Processors).Count -gt 0) {
            $processorSummary = (@($hardwareData.Processors | Select-Object -ExpandProperty Name -Unique) -join '; ')
        }
        $collectionState = if ($null -ne $operatingSystemData -and $null -ne $hardwareData -and $warnings.Count -eq 0) { 'Complete' } else { 'Partial' }

        $data = [pscustomobject]@{
            SchemaVersion             = '1.0'
            ComputerName              = [string]$Target.ComputerName
            InventoryState            = $collectionState
            OperatingSystem           = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.Caption }
            DisplayVersion            = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.DisplayVersion }
            BuildNumber               = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.BuildNumber }
            UpdateBuildRevision       = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.UpdateBuildRevision }
            FullBuild                 = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.FullBuild }
            Architecture              = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.Architecture }
            LastBoot                  = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.LastBoot }
            Uptime                    = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.Uptime }
            Manufacturer              = if ($null -eq $hardwareData) { $null } else { $hardwareData.Manufacturer }
            Model                     = if ($null -eq $hardwareData) { $null } else { $hardwareData.Model }
            SerialNumber              = if ($null -eq $hardwareData) { $null } else { $hardwareData.SerialNumber }
            ProcessorSummary          = $processorSummary
            TotalPhysicalMemoryBytes  = if ($null -eq $hardwareData) { $null } else { $hardwareData.TotalPhysicalMemoryBytes }
            SystemDrive               = if ($null -eq $operatingSystemData) { $null } else { $operatingSystemData.SystemDrive }
            SystemDriveSizeBytes      = if ($null -eq $systemDriveRecord) { $null } else { $systemDriveRecord.SizeBytes }
            SystemDriveFreeBytes      = if ($null -eq $systemDriveRecord) { $null } else { $systemDriveRecord.FreeBytes }
            SystemDriveFreePercent    = if ($null -eq $systemDriveRecord) { $null } else { $systemDriveRecord.FreePercent }
            PrimaryIPAddress          = if ($null -eq $networkData) { $null } else { $networkData.PrimaryIPAddress }
            CollectionWarnings        = $warnings.ToArray()
            CollectedAt               = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.ComputerSummary')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'CIM' -Transport $context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }
}
