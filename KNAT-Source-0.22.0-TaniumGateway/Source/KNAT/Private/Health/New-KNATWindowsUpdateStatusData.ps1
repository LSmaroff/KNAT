function New-KNATWindowsUpdateStatusData {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [AllowNull()][object]$Service,
        [AllowNull()][string]$UpdateServer,
        [AllowNull()][string]$StatusServer,
        [AllowNull()][object]$NoAutoUpdate,
        [AllowNull()][object]$AuOptions,
        [AllowEmptyCollection()][object[]]$HotFixes = @(),
        [AllowNull()][object]$PendingRestartData,
        [AllowEmptyCollection()][string[]]$CollectionWarnings = @(),
        [ValidateRange(-1, [int]::MaxValue)][int]$TotalHotFixCount = -1,
        [ValidateRange(0, 100)][int]$MaximumHotFixes = 0
    )

    $serviceState = if ($null -eq $Service) { $null } else { [string](Get-KNATObjectPropertyValue -InputObject $Service -Name 'State') }
    $serviceStartMode = if ($null -eq $Service) { $null } else { [string](Get-KNATObjectPropertyValue -InputObject $Service -Name 'StartMode') }
    $automaticUpdatesEnabled = if ($null -eq $NoAutoUpdate) { $null } else { ([uint32]$NoAutoUpdate -ne 1) }
    $updateSource = if (-not [string]::IsNullOrWhiteSpace($UpdateServer)) { 'ManagedWSUS' } else { 'MicrosoftUpdateOrLocalPolicy' }
    $pendingRestart = ($null -ne $PendingRestartData -and [bool](Get-KNATObjectPropertyValue -InputObject $PendingRestartData -Name 'IsPending'))
    $findings = New-Object System.Collections.Generic.List[object]
    $state = 'Available'

    if ($null -eq $Service) { $state = 'Unknown' }
    elseif ($serviceStartMode -eq 'Disabled') {
        $state = 'AttentionRequired'
        $findings.Add([pscustomobject]@{ Severity='Warning'; Code='ServiceDisabled'; Summary='The Windows Update service is disabled.' })
    }
    if ($automaticUpdatesEnabled -eq $false) {
        $state = 'AttentionRequired'
        $findings.Add([pscustomobject]@{ Severity='Warning'; Code='AutomaticUpdatesDisabled'; Summary='Automatic Updates are disabled by policy.' })
    }
    if ($pendingRestart) {
        $state = 'AttentionRequired'
        $findings.Add([pscustomobject]@{ Severity='Warning'; Code='RestartPending'; Summary='A restart is pending after servicing or another system change.' })
    }
    # Restart evidence whose every check failed (State 'Unknown') reports IsPending $false, which
    # is not evidence that no restart is pending.
    $restartState = if ($null -eq $PendingRestartData) { $null } else { [string](Get-KNATObjectPropertyValue -InputObject $PendingRestartData -Name 'State') }
    if ($state -eq 'Available' -and $restartState -eq 'Unknown') { $state = 'Unknown' }

    $orderedHotFixes = @($HotFixes | Sort-Object InstalledOn -Descending)
    # HotFixes may be limited to the MaximumHotFixes most recent records; keep the full count.
    $totalHotFixCount = if ($TotalHotFixCount -ge 0) { $TotalHotFixCount } else { $orderedHotFixes.Count }
    $latestHotFix = $orderedHotFixes | Where-Object { $null -ne $_.InstalledOn } | Select-Object -First 1
    $data = [pscustomobject]@{
        SchemaVersion               = '1.0'
        ComputerName                = $ComputerName
        OperationalState            = $state
        ServiceName                 = 'wuauserv'
        ServiceState                = $serviceState
        ServiceStartMode            = $serviceStartMode
        UpdateSource                = $updateSource
        UpdateServer                = if ([string]::IsNullOrWhiteSpace($UpdateServer)) { $null } else { $UpdateServer }
        StatusServer                = if ([string]::IsNullOrWhiteSpace($StatusServer)) { $null } else { $StatusServer }
        AutomaticUpdatesEnabled     = $automaticUpdatesEnabled
        AutomaticUpdateOption       = if ($null -eq $AuOptions) { $null } else { [uint32]$AuOptions }
        PendingRestart              = $pendingRestart
        LatestInstalledHotFix       = $latestHotFix
        InstalledHotFixes           = $orderedHotFixes
        InstalledHotFixCount        = $orderedHotFixes.Count
        TotalInstalledHotFixCount   = $totalHotFixCount
        MaximumHotFixes             = if ($MaximumHotFixes -gt 0) { $MaximumHotFixes } else { $null }
        Truncated                   = ($totalHotFixCount -gt $orderedHotFixes.Count)
        ApplicableUpdatesEvaluated  = $false
        ComplianceEvaluated         = $false
        ScanInitiated               = $false
        Findings                    = $findings.ToArray()
        CollectionWarnings          = @($CollectionWarnings)
        CollectedAt                 = [datetimeoffset]::Now
    }
    $data.PSObject.TypeNames.Insert(0, 'KNAT.WindowsUpdateStatus')
    return $data
}
