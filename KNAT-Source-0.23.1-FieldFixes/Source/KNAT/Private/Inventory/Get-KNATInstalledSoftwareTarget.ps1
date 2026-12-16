function Get-KNATInstalledSoftwareTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 300,
        [bool]$IncludeUpdates = $false,
        [bool]$IncludeSystemComponents = $false
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $warnings = New-Object System.Collections.Generic.List[string]
    $records = New-Object System.Collections.Generic.List[object]
    $queryCount = 0
    $provider = if ($Target.IsLocal) { 'Microsoft.Win32.Registry' } else { 'CIM.StdRegProv' }
    $transport = if ($Target.IsLocal) { 'LocalRegistry' } else { 'CimWSMan' }

    function ConvertTo-SoftwareUInt32 {
        param([AllowNull()][object]$Value)
        # Uninstall values are written by installers and are not type-checked. A REG_DWORD of
        # 0x80000000 or more reads locally as a negative Int32, and some installers store numbers
        # as text. Return $null for anything that is not an unsigned 32-bit number.
        if ($null -eq $Value) { return $null }
        if ($Value -is [int]) { return [uint32]([long]$Value -band 0xFFFFFFFFL) }
        $number = [uint32]0
        if ([uint32]::TryParse(([string]$Value).Trim(), [Globalization.NumberStyles]::Integer,
                [Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
            return $number
        }
        return $null
    }

    function Test-SoftwareEntryListed {
        param([AllowNull()][object]$DisplayName, [AllowNull()][object]$SystemComponent, [AllowNull()][object]$ReleaseType)
        if ([string]::IsNullOrWhiteSpace([string]$DisplayName)) { return $false }
        if (-not $IncludeSystemComponents -and (ConvertTo-SoftwareUInt32 $SystemComponent) -eq 1) { return $false }
        $releaseText = [string]$ReleaseType
        $isUpdate = (-not [string]::IsNullOrWhiteSpace($releaseText) -and
            $releaseText -match 'Update|Hotfix|Security Update')
        if (-not $IncludeUpdates -and $isUpdate) { return $false }
        return $true
    }

    function Add-SoftwareRecord {
        param(
            [string]$KeyName,
            [string]$RegistryPath,
            [string]$Architecture,
            [System.Collections.IDictionary]$Values
        )

        if (-not (Test-SoftwareEntryListed -DisplayName $Values.DisplayName -SystemComponent $Values.SystemComponent -ReleaseType $Values.ReleaseType)) { return }
        $displayName = [string]$Values.DisplayName
        $systemComponent = ((ConvertTo-SoftwareUInt32 $Values.SystemComponent) -eq 1)
        $releaseType = [string]$Values.ReleaseType

        $estimatedSizeBytes = $null
        $estimatedSize = ConvertTo-SoftwareUInt32 $Values.EstimatedSize
        if ($null -ne $estimatedSize) {
            $estimatedSizeBytes = [uint64]$estimatedSize * 1KB
        }
        $installDate = $null
        $installText = [string]$Values.InstallDate
        if ($installText -match '^\d{8}$') {
            try { $installDate = [datetime]::ParseExact($installText, 'yyyyMMdd', [Globalization.CultureInfo]::InvariantCulture) } catch { }
        }
        $productCode = $null
        if ($KeyName -match '^\{[0-9A-Fa-f-]{36}\}$') { $productCode = $KeyName }

        $record = [pscustomobject]@{
            DisplayName             = $displayName
            DisplayVersion          = [string]$Values.DisplayVersion
            Publisher               = [string]$Values.Publisher
            InstallDate             = $installDate
            InstallDateText         = $installText
            InstallLocation         = [string]$Values.InstallLocation
            EstimatedSizeBytes      = $estimatedSizeBytes
            Architecture            = $Architecture
            RegistryPath            = $RegistryPath
            ProductCode             = $productCode
            WindowsInstaller        = ((ConvertTo-SoftwareUInt32 $Values.WindowsInstaller) -eq 1)
            ReleaseType             = $releaseType
            SystemComponent         = $systemComponent
            ParentDisplayName       = [string]$Values.ParentDisplayName
            UninstallAvailable      = -not [string]::IsNullOrWhiteSpace([string]$Values.UninstallString)
            QuietUninstallAvailable = -not [string]::IsNullOrWhiteSpace([string]$Values.QuietUninstallString)
        }
        $record.PSObject.TypeNames.Insert(0, 'KNAT.InstalledSoftwareRecord')
        $records.Add($record)
    }

    try {
        if ($Target.IsLocal) {
            foreach ($source in @(
                @([Microsoft.Win32.RegistryView]::Registry64, 'x64'),
                @([Microsoft.Win32.RegistryView]::Registry32, 'x86')
            )) {
                $baseKey = $null
                $rootKey = $null
                try {
                    $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey(
                        [Microsoft.Win32.RegistryHive]::LocalMachine, $source[0])
                    $rootKey = $baseKey.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')
                    if ($null -eq $rootKey) { continue }
                    $failedEntries = 0
                    $firstFailure = $null
                    foreach ($keyName in $rootKey.GetSubKeyNames()) {
                        $subKey = $null
                        try {
                            $subKey = $rootKey.OpenSubKey($keyName)
                            if ($null -eq $subKey) { continue }
                            $values = [ordered]@{}
                            foreach ($name in @(
                                'DisplayName', 'DisplayVersion', 'Publisher', 'InstallDate',
                                'InstallLocation', 'EstimatedSize', 'WindowsInstaller',
                                'ReleaseType', 'SystemComponent', 'ParentDisplayName',
                                'UninstallString', 'QuietUninstallString'
                            )) {
                                $values[$name] = $subKey.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                            }
                            Add-SoftwareRecord -KeyName $keyName `
                                -RegistryPath ("HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$keyName") `
                                -Architecture $source[1] -Values $values
                        }
                        catch {
                            # One unreadable entry (for example an ACL-protected key) must not hide the rest of the view.
                            $failedEntries++
                            if ($null -eq $firstFailure) { $firstFailure = '{0}: {1}' -f $keyName, $_.Exception.Message }
                        }
                        finally { if ($null -ne $subKey) { $subKey.Dispose() } }
                    }
                    $queryCount++
                    if ($failedEntries -gt 0) {
                        $warnings.Add("$failedEntries $($source[1]) uninstall entries could not be read. First error: $firstFailure")
                    }
                }
                catch { $warnings.Add("$($source[1]) uninstall registry inventory was unavailable. $($_.Exception.Message)") }
                finally {
                    if ($null -ne $rootKey) { $rootKey.Dispose() }
                    if ($null -ne $baseKey) { $baseKey.Dispose() }
                }
            }
        }
        else {
            $context = $null
            try {
                $context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
                foreach ($source in @(
                    @('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'x64'),
                    @('SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'x86')
                )) {
                    $response = $null
                    try {
                        $response = Invoke-KNATCimRegistryMethod -Context $context -MethodName EnumKey -SubKey $source[0]
                        $queryCount++
                        if ([uint32]$response.ReturnValue -eq 2) { continue }
                        if ([uint32]$response.ReturnValue -ne 0) {
                            throw "Registry EnumKey returned $($response.ReturnValue)."
                        }
                    }
                    catch {
                        $warnings.Add("$($source[1]) uninstall registry inventory was unavailable. $($_.Exception.Message)")
                        continue
                    }

                    # EnumKey returns no sNames for a key without subkeys, and @($null) would read
                    # the Uninstall key itself.
                    $keyNames = @(@($response.sNames) | Where-Object { -not [string]::IsNullOrEmpty([string]$_) })
                    $failedEntries = 0
                    $firstFailure = $null
                    foreach ($keyName in $keyNames) {
                        try {
                            $subKeyPath = "$($source[0])\$keyName"
                            $values = [ordered]@{}
                            # Each read is one CIM round trip. Read the values that decide whether the
                            # entry is listed first, and skip the other reads for entries that are not.
                            $listed = $true
                            foreach ($request in @(@('DisplayName', 'String'), @('SystemComponent', 'DWord'), @('ReleaseType', 'String'))) {
                                $values[$request[0]] = Get-KNATRemoteRegistryValue -Context $context -SubKey $subKeyPath -ValueName $request[0] -ValueType $request[1]
                                $queryCount++
                                if (-not (Test-SoftwareEntryListed -DisplayName $values['DisplayName'] -SystemComponent $values['SystemComponent'] -ReleaseType $values['ReleaseType'])) {
                                    $listed = $false
                                    break
                                }
                            }
                            if (-not $listed) { continue }
                            foreach ($name in @(
                                'DisplayVersion', 'Publisher', 'InstallDate', 'InstallLocation',
                                'UninstallString', 'QuietUninstallString', 'ParentDisplayName'
                            )) {
                                $values[$name] = Get-KNATRemoteRegistryValue -Context $context -SubKey $subKeyPath -ValueName $name -ValueType String
                                $queryCount++
                            }
                            foreach ($name in @('EstimatedSize', 'WindowsInstaller')) {
                                $values[$name] = Get-KNATRemoteRegistryValue -Context $context -SubKey $subKeyPath -ValueName $name -ValueType DWord
                                $queryCount++
                            }
                            Add-SoftwareRecord -KeyName $keyName `
                                -RegistryPath ("HKLM:\$subKeyPath") `
                                -Architecture $source[1] -Values $values
                        }
                        catch {
                            # One unreadable entry must not hide the rest of the view.
                            $failedEntries++
                            if ($null -eq $firstFailure) { $firstFailure = '{0}: {1}' -f $keyName, $_.Exception.Message }
                        }
                    }
                    if ($failedEntries -gt 0) {
                        $warnings.Add("$failedEntries $($source[1]) uninstall entries could not be read. First error: $firstFailure")
                    }
                }
                $transport = $context.Transport
            }
            finally { if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context } }
        }

        $applications = @($records | Sort-Object DisplayName, DisplayVersion, Architecture, RegistryPath)
        $data = [pscustomobject]@{
            SchemaVersion          = '1.0'
            ComputerName           = [string]$Target.ComputerName
            ApplicationCount       = $applications.Count
            IncludeUpdates         = $IncludeUpdates
            IncludeSystemComponents = $IncludeSystemComponents
            Applications           = $applications
            CollectedAt            = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.InstalledSoftwareInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider $provider `
            -Transport $transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally { $stopwatch.Stop() }
}
