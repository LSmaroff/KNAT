function Get-KNATHardwareInventoryTarget {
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
        # throws under strict mode before the null checks below can run.
        $computerSystem = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_ComputerSystem' -Property @(
            'Manufacturer', 'Model', 'SystemFamily', 'SystemSKUNumber', 'SystemType',
            'Domain', 'TotalPhysicalMemory', 'NumberOfProcessors', 'NumberOfLogicalProcessors'
        ) | Select-Object -First 1
        $queryCount++
        if ($null -eq $computerSystem) { throw 'Win32_ComputerSystem returned no data.' }

        $computerProduct = $null
        $bios = $null
        $processors = @()
        $memoryModules = @()
        $disks = @()
        try { $computerProduct = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_ComputerSystemProduct' -Property @('UUID', 'IdentifyingNumber', 'Name', 'Vendor') | Select-Object -First 1; $queryCount++ } catch { $warnings.Add("Computer-product data was unavailable. $($_.Exception.Message)") }
        try { $bios = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_BIOS' -Property @('SerialNumber', 'SMBIOSBIOSVersion', 'SMBIOSMajorVersion', 'SMBIOSMinorVersion', 'ReleaseDate', 'Manufacturer') | Select-Object -First 1; $queryCount++ } catch { $warnings.Add("BIOS data was unavailable. $($_.Exception.Message)") }
        try {
            $processorRows = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Processor' -Property @('Name', 'Manufacturer', 'SocketDesignation', 'NumberOfCores', 'NumberOfLogicalProcessors', 'MaxClockSpeed', 'Architecture')); $queryCount++
            $processors = @($processorRows | ForEach-Object {
                [pscustomobject]@{
                    Name = [string]$_.Name; Manufacturer = [string]$_.Manufacturer
                    Socket = [string]$_.SocketDesignation; PhysicalCores = [int]$_.NumberOfCores
                    LogicalProcessors = [int]$_.NumberOfLogicalProcessors; MaximumClockMHz = [uint32]$_.MaxClockSpeed
                    ArchitectureCode = [uint16]$_.Architecture
                }
            })
        } catch { $warnings.Add("Processor data was unavailable. $($_.Exception.Message)") }
        try {
            $memoryRows = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_PhysicalMemory' -Property @('Capacity', 'Manufacturer', 'PartNumber', 'SerialNumber', 'Speed', 'ConfiguredClockSpeed', 'DeviceLocator')); $queryCount++
            $memoryModules = @($memoryRows | ForEach-Object {
                [pscustomobject]@{
                    CapacityBytes = [uint64]$_.Capacity; Manufacturer = [string]$_.Manufacturer
                    PartNumber = ([string]$_.PartNumber).Trim(); SerialNumber = ([string]$_.SerialNumber).Trim()
                    SpeedMHz = if ($null -eq $_.Speed) { $null } else { [uint32]$_.Speed }
                    ConfiguredClockMHz = if ($null -eq $_.ConfiguredClockSpeed) { $null } else { [uint32]$_.ConfiguredClockSpeed }
                    DeviceLocator = [string]$_.DeviceLocator
                }
            })
        } catch { $warnings.Add("Physical-memory data was unavailable. $($_.Exception.Message)") }
        try {
            $diskRows = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_LogicalDisk' -Filter 'DriveType = 3' -Property @('DeviceID', 'VolumeName', 'FileSystem', 'Size', 'FreeSpace')); $queryCount++
            $disks = @($diskRows | ForEach-Object {
                $size = if ($null -eq $_.Size) { $null } else { [uint64]$_.Size }
                $free = if ($null -eq $_.FreeSpace) { $null } else { [uint64]$_.FreeSpace }
                [pscustomobject]@{
                    DeviceId = [string]$_.DeviceID; VolumeName = [string]$_.VolumeName
                    FileSystem = [string]$_.FileSystem; SizeBytes = $size; FreeBytes = $free
                    FreePercent = if ($null -ne $size -and $size -gt 0 -and $null -ne $free) { [math]::Round(($free / $size) * 100, 2) } else { $null }
                }
            })
        } catch { $warnings.Add("Logical-disk data was unavailable. $($_.Exception.Message)") }

        $data = [pscustomobject]@{
            SchemaVersion              = '1.0'
            ComputerName               = [string]$Target.ComputerName
            Manufacturer               = [string]$computerSystem.Manufacturer
            Model                      = [string]$computerSystem.Model
            SystemFamily               = [string]$computerSystem.SystemFamily
            SystemSKU                  = [string]$computerSystem.SystemSKUNumber
            SystemType                 = [string]$computerSystem.SystemType
            Domain                     = [string]$computerSystem.Domain
            TotalPhysicalMemoryBytes   = [uint64]$computerSystem.TotalPhysicalMemory
            NumberOfProcessors         = [uint32]$computerSystem.NumberOfProcessors
            NumberOfLogicalProcessors  = [uint32]$computerSystem.NumberOfLogicalProcessors
            UUID                       = if ($null -eq $computerProduct) { $null } else { [string]$computerProduct.UUID }
            SerialNumber               = if ($null -eq $bios) { $null } else { ([string]$bios.SerialNumber).Trim() }
            BIOSVersion                = if ($null -eq $bios) { $null } else { [string]$bios.SMBIOSBIOSVersion }
            BIOSManufacturer           = if ($null -eq $bios) { $null } else { [string]$bios.Manufacturer }
            BIOSReleaseDate            = if ($null -eq $bios) { $null } else { ConvertTo-KNATDateTime $bios.ReleaseDate }
            SMBIOSVersion              = if ($null -eq $bios) { $null } else { '{0}.{1}' -f $bios.SMBIOSMajorVersion, $bios.SMBIOSMinorVersion }
            Processors                 = $processors
            MemoryModules              = $memoryModules
            FixedDisks                 = $disks
            CollectedAt                = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.HardwareInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'CIM' -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
