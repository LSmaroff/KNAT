function Get-KNATWindowsBaselineTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $context = $null
    $warnings = New-Object System.Collections.Generic.List[string]
    $failureMessages = New-Object System.Collections.Generic.List[string]
    $operatingSystemData = $null
    $hardwareData = $null
    $oemModel = $null
    $oemManufacturer = $null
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
            $warnings.Add("Operating-system baseline evidence was unavailable. $($_.Exception.Message)")
        }

        try {
            $result = Get-KNATHardwareInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -Context $context
            $hardwareData = $result.Data
            $queryCount += $result.QueryCount
            foreach ($warning in $result.Warnings) { $warnings.Add("Hardware: $warning") }
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("Hardware baseline evidence was unavailable. $($_.Exception.Message)")
        }

        foreach ($request in @(
            @('Model', 'OemModel'),
            @('Manufacturer', 'OemManufacturer')
        )) {
            try {
                $value = Get-KNATCimRegistryValue -Context $context `
                    -SubKey 'SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation' `
                    -ValueName $request[0] -ValueType String
                $queryCount++
                switch ($request[1]) {
                    'OemModel' { $oemModel = $value }
                    'OemManufacturer' { $oemManufacturer = $value }
                }
            }
            catch {
                $failureMessages.Add([string]$_.Exception.Message)
                $warnings.Add("OEMInformation value $($request[0]) was unavailable. $($_.Exception.Message)")
            }
        }

        if ($null -eq $operatingSystemData -and $null -eq $hardwareData -and
            [string]::IsNullOrWhiteSpace($oemModel) -and [string]::IsNullOrWhiteSpace($oemManufacturer)) {
            # Keep the reasons (for example 'Access is denied.') so the failure can be classified.
            $causes = @($failureMessages.ToArray() | ForEach-Object { ([string]$_).Trim() } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
            throw ((@('No Windows baseline evidence could be collected.') + $causes) -join ' ')
        }

        $data = New-KNATWindowsBaselineData -ComputerName $Target.ComputerName `
            -OperatingSystemData $operatingSystemData -HardwareData $hardwareData `
            -OemModel $oemModel -OemManufacturer $oemManufacturer -CollectionWarnings $warnings.ToArray()
        return New-KNATInventoryProviderResult -Target $Target -Provider 'KNAT.WindowsBaseline' `
            -Transport $context.Transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }
}
