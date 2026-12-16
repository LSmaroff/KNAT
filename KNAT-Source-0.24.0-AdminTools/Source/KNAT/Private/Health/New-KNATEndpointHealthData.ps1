function New-KNATEndpointHealthData {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [AllowNull()][object]$OperatingSystemData,
        [AllowNull()][object]$HardwareData,
        [AllowNull()][object]$PendingRestartData,
        [ValidateRange(1, 100)][int]$DiskWarningFreePercent = 15,
        [ValidateRange(0, 99)][int]$DiskCriticalFreePercent = 5,
        [AllowEmptyCollection()][string[]]$CollectionWarnings = @()
    )

    if ($DiskCriticalFreePercent -ge $DiskWarningFreePercent) {
        throw 'DiskCriticalFreePercent must be less than DiskWarningFreePercent.'
    }

    $findings = New-Object System.Collections.Generic.List[object]
    $sourcesAvailable = New-Object System.Collections.Generic.List[string]
    $systemDrive = $null
    $systemDriveFreePercent = $null

    if ($null -ne $OperatingSystemData) {
        $sourcesAvailable.Add('OperatingSystem')
        $systemDrive = [string](Get-KNATObjectPropertyValue -InputObject $OperatingSystemData -Name 'SystemDrive')
    }
    if ($null -ne $HardwareData) {
        $sourcesAvailable.Add('Hardware')
        $fixedDisks = @(Get-KNATObjectPropertyValue -InputObject $HardwareData -Name 'FixedDisks')
        if (-not [string]::IsNullOrWhiteSpace($systemDrive)) {
            $drive = $fixedDisks | Where-Object { [string]$_.DeviceId -eq $systemDrive } | Select-Object -First 1
            if ($null -ne $drive) {
                $freeValue = Get-KNATObjectPropertyValue -InputObject $drive -Name 'FreePercent'
                if ($null -ne $freeValue) { $systemDriveFreePercent = [double]$freeValue }
            }
        }
    }
    if ($null -ne $PendingRestartData) { $sourcesAvailable.Add('PendingRestart') }

    if ($null -ne $systemDriveFreePercent) {
        if ($systemDriveFreePercent -le $DiskCriticalFreePercent) {
            $findings.Add([pscustomobject]@{
                Severity = 'Critical'; Source = 'SystemDrive'; Code = 'LowDiskSpaceCritical'
                Summary = ('System drive free space is {0:N1} percent.' -f $systemDriveFreePercent)
            })
        }
        elseif ($systemDriveFreePercent -le $DiskWarningFreePercent) {
            $findings.Add([pscustomobject]@{
                Severity = 'Warning'; Source = 'SystemDrive'; Code = 'LowDiskSpaceWarning'
                Summary = ('System drive free space is {0:N1} percent.' -f $systemDriveFreePercent)
            })
        }
    }

    if ($null -ne $PendingRestartData -and [bool](Get-KNATObjectPropertyValue -InputObject $PendingRestartData -Name 'IsPending')) {
        $findings.Add([pscustomobject]@{
            Severity = 'Warning'; Source = 'PendingRestart'; Code = 'RestartPending'
            Summary = 'One or more restart indicators are present.'
        })
    }

    # Coverage is Complete only when both checks were actually evaluated. Hardware data without a
    # system-drive value (for example after a failed Win32_LogicalDisk query) or restart evidence
    # whose every check failed (State 'Unknown') leaves a check unevaluated. Restart State
    # 'Partial' counts as evaluated: it is normal where no ConfigMgr client is installed.
    $diskEvaluated = ($null -ne $systemDriveFreePercent)
    $restartState = if ($null -eq $PendingRestartData) { $null } else { [string](Get-KNATObjectPropertyValue -InputObject $PendingRestartData -Name 'State') }
    $restartEvaluated = ($null -ne $PendingRestartData -and $restartState -ne 'Unknown')
    $coverage = if ($diskEvaluated -and $restartEvaluated) { 'Complete' } elseif ($sourcesAvailable.Count -gt 0) { 'Partial' } else { 'None' }
    $state = 'Healthy'
    if (@($findings | Where-Object Severity -eq 'Critical').Count -gt 0) { $state = 'Critical' }
    elseif (@($findings | Where-Object Severity -eq 'Warning').Count -gt 0) { $state = 'Warning' }
    elseif ($coverage -ne 'Complete') { $state = 'Unknown' }

    $data = [pscustomobject]@{
        SchemaVersion            = '1.0'
        ComputerName             = $ComputerName
        State                    = $state
        CollectionCoverage       = $coverage
        SourcesAvailable         = $sourcesAvailable.ToArray()
        SystemDrive              = $systemDrive
        SystemDriveFreePercent   = $systemDriveFreePercent
        DiskWarningFreePercent   = $DiskWarningFreePercent
        DiskCriticalFreePercent  = $DiskCriticalFreePercent
        PendingRestartState      = if ($null -eq $PendingRestartData) { $null } else { Get-KNATObjectPropertyValue -InputObject $PendingRestartData -Name 'State' }
        Findings                 = $findings.ToArray()
        CollectionWarnings       = @($CollectionWarnings)
        AssessedAt               = [datetimeoffset]::Now
    }
    $data.PSObject.TypeNames.Insert(0, 'KNAT.EndpointHealth')
    return $data
}
