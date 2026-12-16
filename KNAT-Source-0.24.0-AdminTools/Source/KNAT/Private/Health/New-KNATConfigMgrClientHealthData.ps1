function New-KNATConfigMgrClientHealthData {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [AllowNull()][object]$Service,
        [AllowNull()][string]$ClientVersion,
        [AllowNull()][string]$AssignedSiteCode,
        [AllowNull()][string]$LastEvaluationTimeText,
        [AllowEmptyCollection()][string[]]$CollectionWarnings = @(),
        [bool]$ServiceQuerySucceeded = $true
    )

    $servicePresent = ($null -ne $Service)
    $serviceState = if ($servicePresent) { [string](Get-KNATObjectPropertyValue -InputObject $Service -Name 'State') } else { $null }
    $serviceStartMode = if ($servicePresent) { [string](Get-KNATObjectPropertyValue -InputObject $Service -Name 'StartMode') } else { $null }
    $installed = $servicePresent -or -not [string]::IsNullOrWhiteSpace($ClientVersion)
    $findings = New-Object System.Collections.Generic.List[object]
    $state = 'NotInstalled'

    if ($installed) {
        if (-not $servicePresent -and -not $ServiceQuerySucceeded) {
            # The service query failed, so whether CcmExec exists is unknown; the collection
            # warning carries the reason. Do not report the service as missing.
            $state = 'Unknown'
        }
        elseif (-not $servicePresent) {
            $state = 'Warning'
            $findings.Add([pscustomobject]@{ Severity='Warning'; Code='ServiceMissing'; Summary='ConfigMgr client evidence exists but the CcmExec service was not found.' })
        }
        elseif ($serviceState -ne 'Running') {
            $state = 'Warning'
            $findings.Add([pscustomobject]@{ Severity='Warning'; Code='ServiceNotRunning'; Summary="The CcmExec service state is '$serviceState'." })
        }
        elseif ([string]::IsNullOrWhiteSpace($ClientVersion)) {
            $state = 'Warning'
            $findings.Add([pscustomobject]@{ Severity='Warning'; Code='VersionUnavailable'; Summary='The ConfigMgr client version was unavailable.' })
        }
        else { $state = 'Healthy' }
    }
    elseif ($CollectionWarnings.Count -gt 0) { $state = 'Unknown' }

    $data = [pscustomobject]@{
        SchemaVersion          = '1.0'
        ComputerName           = $ComputerName
        State                  = $state
        Installed              = $installed
        ServiceName            = 'CcmExec'
        ServiceState           = $serviceState
        ServiceStartMode       = $serviceStartMode
        ClientVersion          = if ([string]::IsNullOrWhiteSpace($ClientVersion)) { $null } else { $ClientVersion }
        AssignedSiteCode       = if ([string]::IsNullOrWhiteSpace($AssignedSiteCode)) { $null } else { $AssignedSiteCode }
        LastEvaluationTime     = ConvertTo-KNATDateTime $LastEvaluationTimeText
        LastEvaluationTimeText = if ([string]::IsNullOrWhiteSpace($LastEvaluationTimeText)) { $null } else { $LastEvaluationTimeText }
        Findings               = $findings.ToArray()
        CollectionWarnings     = @($CollectionWarnings)
        AssessedAt             = [datetimeoffset]::Now
    }
    $data.PSObject.TypeNames.Insert(0, 'KNAT.ConfigMgrClientHealth')
    return $data
}
