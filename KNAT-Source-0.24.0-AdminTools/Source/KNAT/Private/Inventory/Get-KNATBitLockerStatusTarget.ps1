function Get-KNATBitLockerStatusTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowEmptyCollection()][string[]]$MountPoint = @(),
        [AllowNull()][object]$Context
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ownsContext = ($null -eq $Context)
    $warnings = New-Object System.Collections.Generic.List[string]
    $records = New-Object System.Collections.Generic.List[object]
    $source = 'BitLockerModule'
    $queryCount = 0

    $conversionStatusMap = @{
        0 = 'FullyDecrypted'; 1 = 'FullyEncrypted'; 2 = 'EncryptionInProgress'
        3 = 'DecryptionInProgress'; 4 = 'EncryptionPaused'; 5 = 'DecryptionPaused'
    }
    $protectionStatusMap = @{ 0 = 'Off'; 1 = 'On'; 2 = 'Unknown' }
    $lockStatusMap = @{ 0 = 'Unlocked'; 1 = 'Locked' }
    $encryptionMethodMap = @{
        0 = 'None'; 1 = 'Aes128Diffuser'; 2 = 'Aes256Diffuser'; 3 = 'Aes128'
        4 = 'Aes256'; 5 = 'HardwareEncryption'; 6 = 'XtsAes128'; 7 = 'XtsAes256'
    }
    $protectorTypeMap = @{
        0 = 'Unknown'; 1 = 'Tpm'; 2 = 'ExternalKey'; 3 = 'RecoveryPassword'
        4 = 'TpmAndPin'; 5 = 'TpmAndStartupKey'; 6 = 'TpmAndPinAndStartupKey'
        7 = 'PublicKey'; 8 = 'Passphrase'; 9 = 'TpmCertificate'; 10 = 'CngOrSid'
    }

    try {
        if ($Target.IsLocal -and $null -ne (Get-Command -Name 'Get-BitLockerVolume' -ErrorAction SilentlyContinue)) {
            try {
                $parameters = @{ ErrorAction = 'Stop' }
                if ($MountPoint.Count -gt 0) { $parameters.MountPoint = $MountPoint }
                foreach ($volume in @(Get-BitLockerVolume @parameters)) {
                    $protectorTypes = @(
                        foreach ($protector in @($volume.KeyProtector)) {
                            if ($null -ne $protector.PSObject.Properties['KeyProtectorType']) {
                                [string]$protector.KeyProtectorType
                            }
                        }
                    ) | Sort-Object -Unique
                    $record = [pscustomobject]@{
                        MountPoint            = [string]$volume.MountPoint
                        VolumeType            = [string]$volume.VolumeType
                        CapacityBytes         = [uint64]([double]$volume.CapacityGB * 1GB)
                        EncryptionMethod      = [string]$volume.EncryptionMethod
                        VolumeStatus          = [string]$volume.VolumeStatus
                        EncryptionPercentage  = [uint32]$volume.EncryptionPercentage
                        ProtectionStatus      = [string]$volume.ProtectionStatus
                        LockStatus            = [string]$volume.LockStatus
                        AutoUnlockEnabled     = $volume.AutoUnlockEnabled
                        AutoUnlockKeyStored   = $volume.AutoUnlockKeyStored
                        MetadataVersion       = $volume.MetadataVersion
                        WipePercentage        = $volume.WipePercentage
                        KeyProtectorTypes     = @($protectorTypes)
                        Source                = $source
                    }
                    $record.PSObject.TypeNames.Insert(0, 'KNAT.BitLockerVolumeRecord')
                    $records.Add($record)
                }
            }
            catch {
                $warnings.Add("Get-BitLockerVolume failed; the CIM provider was used. $($_.Exception.Message)")
                $records.Clear()
            }
        }

        if ($records.Count -eq 0) {
            $source = 'CIM.Win32_EncryptableVolume'
            if ($ownsContext -and $null -eq $Context) {
                $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
            }
            elseif ($null -eq $Context) {
                $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
                $ownsContext = $true
            }

            $volumes = @(Invoke-KNATCimQuery -Context $Context -Namespace 'root/cimv2/security/microsoftvolumeencryption' -ClassName 'Win32_EncryptableVolume' -Property @('DeviceID', 'DriveLetter'))
            $queryCount++
            if ($MountPoint.Count -gt 0) {
                $volumes = @($volumes | Where-Object { [string]$_.DriveLetter -in $MountPoint })
            }
            # Assign the first row directly: @(...)[0] on an empty result throws under strict mode.
            $os = Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_OperatingSystem' -Property @('SystemDrive') | Select-Object -First 1
            $queryCount++
            $windowsVolumes = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Volume' -Property @('DriveLetter', 'DeviceID', 'Capacity'))
            $queryCount++

            foreach ($volume in $volumes) {
                $conversion = $null; $protection = $null; $lock = $null; $method = $null
                try { $conversion = Invoke-CimMethod -InputObject $volume -MethodName 'GetConversionStatus' -Arguments @{ PrecisionFactor = [uint32]0 } -ErrorAction Stop } catch { $warnings.Add("Conversion status unavailable for $($volume.DriveLetter).") }
                try { $protection = Invoke-CimMethod -InputObject $volume -MethodName 'GetProtectionStatus' -ErrorAction Stop } catch { $warnings.Add("Protection status unavailable for $($volume.DriveLetter).") }
                try { $lock = Invoke-CimMethod -InputObject $volume -MethodName 'GetLockStatus' -ErrorAction Stop } catch { $warnings.Add("Lock status unavailable for $($volume.DriveLetter).") }
                try { $method = Invoke-CimMethod -InputObject $volume -MethodName 'GetEncryptionMethod' -ErrorAction Stop } catch { $warnings.Add("Encryption method unavailable for $($volume.DriveLetter).") }

                $protectorTypes = New-Object System.Collections.Generic.List[string]
                try {
                    $protectors = Invoke-CimMethod -InputObject $volume -MethodName 'GetKeyProtectors' -Arguments @{ KeyProtectorType = [uint32]0 } -ErrorAction Stop
                    # A null protector list must not become one empty protector ID.
                    foreach ($protectorId in @($protectors.VolumeKeyProtectorID | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })) {
                        $typeResult = Invoke-CimMethod -InputObject $volume -MethodName 'GetKeyProtectorType' -Arguments @{ VolumeKeyProtectorID = [string]$protectorId } -ErrorAction Stop
                        $typeCode = [uint32]$typeResult.KeyProtectorType
                        if ($protectorTypeMap.ContainsKey([int]$typeCode)) { $protectorTypes.Add($protectorTypeMap[[int]$typeCode]) }
                        else { $protectorTypes.Add("Unknown($typeCode)") }
                    }
                }
                catch {
                    # An unprotected volume can legitimately have no protectors.
                }

                # A volume without a matching Win32_Volume row gets a null capacity instead of
                # throwing (indexing an empty result throws under strict mode).
                $capacityRecord = $windowsVolumes | Where-Object {
                    (-not [string]::IsNullOrWhiteSpace([string]$volume.DriveLetter) -and $_.DriveLetter -eq $volume.DriveLetter) -or
                    $_.DeviceID -eq $volume.DeviceID
                } | Select-Object -First 1
                $conversionCode = if ($null -eq $conversion) { $null } else { [uint32]$conversion.ConversionStatus }
                $protectionCode = if ($null -eq $protection) { $null } else { [uint32]$protection.ProtectionStatus }
                $lockCode = if ($null -eq $lock) { $null } else { [uint32]$lock.LockStatus }
                $methodCode = if ($null -eq $method) { $null } else { [uint32]$method.EncryptionMethod }

                $record = [pscustomobject]@{
                    MountPoint           = if ([string]::IsNullOrWhiteSpace([string]$volume.DriveLetter)) { $null } else { [string]$volume.DriveLetter }
                    VolumeType           = if ($null -ne $os -and $volume.DriveLetter -eq $os.SystemDrive) { 'OperatingSystem' } else { 'Data' }
                    CapacityBytes        = if ($null -eq $capacityRecord -or $null -eq $capacityRecord.Capacity) { $null } else { [uint64]$capacityRecord.Capacity }
                    EncryptionMethod     = if ($null -ne $methodCode -and $encryptionMethodMap.ContainsKey([int]$methodCode)) { $encryptionMethodMap[[int]$methodCode] } else { $null }
                    VolumeStatus         = if ($null -ne $conversionCode -and $conversionStatusMap.ContainsKey([int]$conversionCode)) { $conversionStatusMap[[int]$conversionCode] } else { $null }
                    EncryptionPercentage = if ($null -eq $conversion) { $null } else { [uint32]$conversion.EncryptionPercentage }
                    ProtectionStatus     = if ($null -ne $protectionCode -and $protectionStatusMap.ContainsKey([int]$protectionCode)) { $protectionStatusMap[[int]$protectionCode] } else { $null }
                    LockStatus           = if ($null -ne $lockCode -and $lockStatusMap.ContainsKey([int]$lockCode)) { $lockStatusMap[[int]$lockCode] } else { $null }
                    AutoUnlockEnabled    = $null
                    AutoUnlockKeyStored  = $null
                    MetadataVersion      = $null
                    WipePercentage       = if ($null -eq $conversion) { $null } else { [uint32]$conversion.WipingPercentage }
                    KeyProtectorTypes    = @($protectorTypes | Sort-Object -Unique)
                    Source               = $source
                }
                $record.PSObject.TypeNames.Insert(0, 'KNAT.BitLockerVolumeRecord')
                $records.Add($record)
            }
        }

        $data = [pscustomobject]@{
            SchemaVersion = '1.0'
            ComputerName  = [string]$Target.ComputerName
            Source        = $source
            VolumeCount   = $records.Count
            Volumes       = @($records | Sort-Object MountPoint)
            CollectedAt   = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.BitLockerStatus')
        $transport = if ($null -eq $Context) { 'LocalPowerShell' } else { $Context.Transport }
        return New-KNATInventoryProviderResult -Target $Target -Provider $source -Transport $transport -Data $data -Warnings $warnings.ToArray() -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
