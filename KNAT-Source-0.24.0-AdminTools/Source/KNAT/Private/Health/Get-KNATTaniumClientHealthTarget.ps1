function Get-KNATTaniumClientHealthTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [bool]$IncludeServerNames = $false
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $context = $null
    $warnings = New-Object System.Collections.Generic.List[string]
    $service = $null
    $serviceQuerySucceeded = $false
    $clientVersion = $null
    $firstStart = $null
    $lastStatusUpdate = $null
    $serverNames = @()
    $queryCount = 0
    $sensorKeys = @(
        'SOFTWARE\Tanium\Tanium Client\Sensor Data\Applications\TaniumClient',
        'SOFTWARE\WOW6432Node\Tanium\Tanium Client\Sensor Data\Applications\TaniumClient'
    )
    try {
        $context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        try {
            $service = Invoke-KNATCimQuery -Context $context -ClassName 'Win32_Service' `
                -Property @('Name','State','StartMode','Status','ProcessId') -Filter "Name='Tanium Client'" |
                Select-Object -First 1
            $serviceQuerySucceeded = $true
            $queryCount++
        }
        catch { $warnings.Add("Tanium Client service state was unavailable. $($_.Exception.Message)") }

        foreach ($request in @(
            @('Version', 'ClientVersion'),
            @('First Start', 'FirstStart'),
            @('LastStatUpdate', 'LastStatusUpdate')
        )) {
            foreach ($key in $sensorKeys) {
                try {
                    $value = Get-KNATCimRegistryValue -Context $context -SubKey $key -ValueName $request[0] -ValueType String
                    $queryCount++
                    if (-not [string]::IsNullOrWhiteSpace([string]$value)) {
                        switch ($request[1]) {
                            'ClientVersion' { $clientVersion = $value }
                            'FirstStart' { $firstStart = $value }
                            'LastStatusUpdate' { $lastStatusUpdate = $value }
                        }
                        break
                    }
                }
                catch { $warnings.Add("Tanium registry value $($request[0]) was unavailable at $key. $($_.Exception.Message)") }
            }
        }

        if ($IncludeServerNames) {
            foreach ($key in @('SOFTWARE\Tanium\Tanium Client','SOFTWARE\WOW6432Node\Tanium\Tanium Client')) {
                try {
                    $values = @(Get-KNATCimRegistryMultiStringValue -Context $context -SubKey $key -ValueName 'ServerNameList')
                    $queryCount++
                    if ($values.Count -gt 0) { $serverNames = $values; break }
                }
                catch { $warnings.Add("Tanium server-name data was unavailable at $key. $($_.Exception.Message)") }
            }
        }

        $data = New-KNATTaniumClientHealthData -ComputerName $Target.ComputerName -Service $service `
            -ClientVersion $clientVersion -FirstStartText $firstStart -LastStatusUpdateText $lastStatusUpdate `
            -ServerNames $serverNames -IncludeServerNames $IncludeServerNames -CollectionWarnings $warnings.ToArray() `
            -ServiceQuerySucceeded $serviceQuerySucceeded
        return New-KNATInventoryProviderResult -Target $Target -Provider 'Tanium' `
            -Transport $context.Transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }
}
