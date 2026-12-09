function Get-KNATOperatingSystemInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowNull()][object]$Context
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ownsContext = ($null -eq $Context)
    $warnings = New-Object System.Collections.Generic.List[string]
    $queryCount = 0
    try {
        if ($ownsContext) { $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds }
        # Assign the first row directly: no row gives $null, while @(...)[0] on an empty result
        # throws under strict mode before the null check below can run.
        $operatingSystem = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_OperatingSystem' -Property @(
            'Caption', 'Version', 'BuildNumber', 'OSArchitecture', 'InstallDate',
            'LastBootUpTime', 'LocalDateTime', 'SystemDirectory', 'WindowsDirectory',
            'SystemDrive', 'MUILanguages', 'Locale', 'BootDevice', 'Organization'
        ) | Select-Object -First 1
        $queryCount++
        if ($null -eq $operatingSystem) { throw 'Win32_OperatingSystem returned no data.' }

        $timeZone = $null
        try {
            $timeZone = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_TimeZone' -Property @('Caption', 'Bias') | Select-Object -First 1
            $queryCount++
        }
        catch { $warnings.Add("Time-zone data was unavailable. $($_.Exception.Message)") }

        $currentVersionKey = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $displayVersion = $null
        $edition = $null
        $productName = $null
        $updateBuildRevision = $null
        foreach ($request in @(
            @('DisplayVersion', 'String'),
            @('EditionID', 'String'),
            @('ProductName', 'String'),
            @('UBR', 'DWord')
        )) {
            try {
                $value = Get-KNATCimRegistryValue -Context $Context -SubKey $currentVersionKey -ValueName $request[0] -ValueType $request[1]
                $queryCount++
                switch ($request[0]) {
                    'DisplayVersion' { $displayVersion = $value }
                    'EditionID' { $edition = $value }
                    'ProductName' { $productName = $value }
                    'UBR' { $updateBuildRevision = $value }
                }
            }
            catch { $warnings.Add("Registry value $($request[0]) was unavailable. $($_.Exception.Message)") }
        }

        $installDate = ConvertTo-KNATDateTime $operatingSystem.InstallDate
        $lastBoot = ConvertTo-KNATDateTime $operatingSystem.LastBootUpTime
        $localDateTime = ConvertTo-KNATDateTime $operatingSystem.LocalDateTime
        $uptime = $null
        if ($null -ne $lastBoot) {
            $referenceTime = if ($null -ne $localDateTime -and $localDateTime -ge $lastBoot) { $localDateTime } else { [datetime]::Now }
            if ($referenceTime -ge $lastBoot) { $uptime = $referenceTime - $lastBoot }
        }
        $fullBuild = [string]$operatingSystem.BuildNumber
        if ($null -ne $updateBuildRevision) { $fullBuild = '{0}.{1}' -f $operatingSystem.BuildNumber, $updateBuildRevision }

        $data = [pscustomobject]@{
            SchemaVersion          = '1.0'
            ComputerName           = [string]$Target.ComputerName
            Caption                = [string]$operatingSystem.Caption
            ProductName            = $productName
            Edition                = $edition
            DisplayVersion         = $displayVersion
            Version                = [version][string]$operatingSystem.Version
            BuildNumber            = [string]$operatingSystem.BuildNumber
            UpdateBuildRevision    = if ($null -eq $updateBuildRevision) { $null } else { [uint32]$updateBuildRevision }
            FullBuild              = $fullBuild
            Architecture           = [string]$operatingSystem.OSArchitecture
            InstallDate            = $installDate
            LastBoot               = $lastBoot
            Uptime                 = $uptime
            LocalDateTime          = $localDateTime
            TimeZone               = if ($null -eq $timeZone) { $null } else { [string]$timeZone.Caption }
            TimeZoneBiasMinutes    = if ($null -eq $timeZone) { $null } else { [int]$timeZone.Bias }
            SystemDirectory        = [string]$operatingSystem.SystemDirectory
            WindowsDirectory       = [string]$operatingSystem.WindowsDirectory
            SystemDrive            = [string]$operatingSystem.SystemDrive
            Languages              = @($operatingSystem.MUILanguages | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
            Locale                 = [string]$operatingSystem.Locale
            BootDevice             = [string]$operatingSystem.BootDevice
            RegisteredOrganization = [string]$operatingSystem.Organization
            CollectedAt            = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.OperatingSystemInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'CIM' -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
