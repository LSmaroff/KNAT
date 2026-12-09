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

    function Add-SoftwareRecord {
        param(
            [string]$KeyName,
            [string]$RegistryPath,
            [string]$Architecture,
            [System.Collections.IDictionary]$Values
        )

        $displayName = [string]$Values.DisplayName
        if ([string]::IsNullOrWhiteSpace($displayName)) { return }
        $systemComponent = ([uint32]$Values.SystemComponent -eq 1)
        $releaseType = [string]$Values.ReleaseType
        $isUpdate = (-not [string]::IsNullOrWhiteSpace($releaseType) -and
            $releaseType -match 'Update|Hotfix|Security Update')
        if (-not $IncludeSystemComponents -and $systemComponent) { return }
        if (-not $IncludeUpdates -and $isUpdate) { return }

        $estimatedSizeBytes = $null
        if ($null -ne $Values.EstimatedSize) {
            $estimatedSizeBytes = [uint64]$Values.EstimatedSize * 1KB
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
            WindowsInstaller        = ([uint32]$Values.WindowsInstaller -eq 1)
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
                        finally { if ($null -ne $subKey) { $subKey.Dispose() } }
                    }
                    $queryCount++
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
                    try {
                        $response = Invoke-KNATCimRegistryMethod -Context $context -MethodName EnumKey -SubKey $source[0]
                        $queryCount++
                        if ([uint32]$response.ReturnValue -eq 2) { continue }
                        if ([uint32]$response.ReturnValue -ne 0) {
                            throw "Registry EnumKey returned $($response.ReturnValue)."
                        }
                        foreach ($keyName in @($response.sNames)) {
                            $subKeyPath = "$($source[0])\$keyName"
                            $values = [ordered]@{}
                            foreach ($name in @(
                                'DisplayName', 'DisplayVersion', 'Publisher', 'InstallDate',
                                'InstallLocation', 'UninstallString', 'QuietUninstallString',
                                'ReleaseType', 'ParentDisplayName'
                            )) {
                                $values[$name] = Get-KNATRemoteRegistryValue -Context $context -SubKey $subKeyPath -ValueName $name -ValueType String
                                $queryCount++
                            }
                            foreach ($name in @('EstimatedSize', 'WindowsInstaller', 'SystemComponent')) {
                                $values[$name] = Get-KNATRemoteRegistryValue -Context $context -SubKey $subKeyPath -ValueName $name -ValueType DWord
                                $queryCount++
                            }
                            Add-SoftwareRecord -KeyName $keyName `
                                -RegistryPath ("HKLM:\$subKeyPath") `
                                -Architecture $source[1] -Values $values
                        }
                    }
                    catch { $warnings.Add("$($source[1]) uninstall registry inventory was unavailable. $($_.Exception.Message)") }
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
