function Get-KNATWindowsUpdateStatusTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 100)][int]$MaximumHotFixes = 10
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $context = $null
    $warnings = New-Object System.Collections.Generic.List[string]
    $service = $null
    $updateServer = $null
    $statusServer = $null
    $noAutoUpdate = $null
    $auOptions = $null
    $pendingRestartData = $null
    $hotFixRecords = @()
    $totalHotFixCount = -1
    $queryCount = 0
    try {
        $context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        try {
            $service = Invoke-KNATCimQuery -Context $context -ClassName 'Win32_Service' `
                -Property @('Name','State','StartMode','Status','ProcessId') -Filter "Name='wuauserv'" |
                Select-Object -First 1
            $queryCount++
        }
        catch { $warnings.Add("Windows Update service state was unavailable. $($_.Exception.Message)") }

        foreach ($request in @(
            @('SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate', 'WUServer', 'String', 'UpdateServer'),
            @('SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate', 'WUStatusServer', 'String', 'StatusServer'),
            @('SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU', 'NoAutoUpdate', 'DWord', 'NoAutoUpdate'),
            @('SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU', 'AUOptions', 'DWord', 'AuOptions')
        )) {
            try {
                $value = Get-KNATCimRegistryValue -Context $context -SubKey $request[0] -ValueName $request[1] -ValueType $request[2]
                $queryCount++
                switch ($request[3]) {
                    'UpdateServer' { $updateServer = $value }
                    'StatusServer' { $statusServer = $value }
                    'NoAutoUpdate' { $noAutoUpdate = $value }
                    'AuOptions' { $auOptions = $value }
                }
            }
            catch { $warnings.Add("Windows Update policy value $($request[1]) was unavailable. $($_.Exception.Message)") }
        }

        try {
            $hotFixes = @(Invoke-KNATCimQuery -Context $context -ClassName 'Win32_QuickFixEngineering' `
                -Property @('HotFixID','Description','InstalledBy','InstalledOn','Caption'))
            $queryCount++
            $records = foreach ($hotFix in $hotFixes) {
                $record = [pscustomobject]@{
                    HotFixId    = [string]$hotFix.HotFixID
                    Description = [string]$hotFix.Description
                    InstalledBy = [string]$hotFix.InstalledBy
                    InstalledOn = ConvertTo-KNATDateTime $hotFix.InstalledOn
                    Caption     = [string]$hotFix.Caption
                }
                $record.PSObject.TypeNames.Insert(0, 'KNAT.InstalledHotFixRecord')
                $record
            }
            $sortedRecords = @($records | Sort-Object InstalledOn -Descending)
            $totalHotFixCount = $sortedRecords.Count
            $hotFixRecords = @($sortedRecords | Select-Object -First $MaximumHotFixes)
        }
        catch { $warnings.Add("Installed hot-fix inventory was unavailable. $($_.Exception.Message)") }

        try {
            $restartResult = Get-KNATPendingRestartTarget -Target $Target -TimeoutSeconds $TimeoutSeconds -Context $context
            $pendingRestartData = $restartResult.Data
            $queryCount += $restartResult.QueryCount
            foreach ($warning in $restartResult.Warnings) { $warnings.Add("PendingRestart: $warning") }
        }
        catch { $warnings.Add("Pending-restart evidence was unavailable. $($_.Exception.Message)") }

        $data = New-KNATWindowsUpdateStatusData -ComputerName $Target.ComputerName -Service $service `
            -UpdateServer $updateServer -StatusServer $statusServer -NoAutoUpdate $noAutoUpdate `
            -AuOptions $auOptions -HotFixes $hotFixRecords -PendingRestartData $pendingRestartData `
            -CollectionWarnings $warnings.ToArray() -TotalHotFixCount $totalHotFixCount -MaximumHotFixes $MaximumHotFixes
        return New-KNATInventoryProviderResult -Target $Target -Provider 'WindowsUpdate' `
            -Transport $context.Transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }
}
