function New-KNATEndpointSecurityHealthData {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [AllowNull()][object]$Service,
        [AllowNull()][string]$AgentVersion,
        [AllowNull()][string]$PackageVersion,
        [AllowNull()][string]$LastUpdateCheckText,
        [AllowNull()][string]$SystemCoreVersion,
        [AllowNull()][string]$AntimalwareCoreVersion,
        [AllowNull()][string]$DataLossPreventionVersion,
        [AllowNull()][string]$EndpointAvVersion,
        [AllowNull()][string]$LatestAmCoreAvailable,
        [AllowNull()][string]$HostIntrusionPreventionVersion,
        [AllowNull()][string]$HostIntrusionPreventionCoreVersion,
        [AllowNull()][string]$NetworkIntrusionPreventionVersion,
        [AllowNull()][string]$PolicyAgentVersion,
        [AllowNull()][string]$BaselinePluginVersion,
        [AllowEmptyCollection()][string[]]$ManagementServerNames = @(),
        [bool]$IncludeManagementServerNames = $false,
        [AllowEmptyCollection()][string[]]$CollectionWarnings = @(),
        [bool]$ServiceQuerySucceeded = $true
    )

    $servicePresent = ($null -ne $Service)
    $serviceState = if ($servicePresent) { [string](Get-KNATObjectPropertyValue -InputObject $Service -Name 'State') } else { $null }
    $serviceStartMode = if ($servicePresent) { [string](Get-KNATObjectPropertyValue -InputObject $Service -Name 'StartMode') } else { $null }
    $versionEvidence = @(
        $AgentVersion, $PackageVersion, $SystemCoreVersion, $AntimalwareCoreVersion,
        $DataLossPreventionVersion, $EndpointAvVersion, $HostIntrusionPreventionVersion,
        $PolicyAgentVersion, $BaselinePluginVersion
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
    $installed = $servicePresent -or @($versionEvidence).Count -gt 0
    $findings = New-Object System.Collections.Generic.List[object]
    $state = 'NotInstalled'

    if ($installed) {
        if (-not $servicePresent -and -not $ServiceQuerySucceeded) {
            # The service query failed, so whether masvc exists is unknown; the collection
            # warning carries the reason. Do not report the service as missing.
            $state = 'Unknown'
        }
        elseif (-not $servicePresent) {
            $state = 'Warning'
            $findings.Add([pscustomobject]@{ Severity='Warning'; Code='ServiceMissing'; Summary='Endpoint-security product evidence exists but the masvc service was not found.' })
        }
        elseif ($serviceState -ne 'Running') {
            $state = 'Warning'
            $findings.Add([pscustomobject]@{ Severity='Warning'; Code='ServiceNotRunning'; Summary="The masvc service state is '$serviceState'." })
        }
        elseif ([string]::IsNullOrWhiteSpace($AgentVersion)) {
            $state = 'Warning'
            $findings.Add([pscustomobject]@{ Severity='Warning'; Code='AgentVersionUnavailable'; Summary='The endpoint-security agent version was unavailable.' })
        }
        else { $state = 'Healthy' }
    }
    elseif ($CollectionWarnings.Count -gt 0) { $state = 'Unknown' }

    # The agent records LastUpdateCheck as a compact local timestamp (yyyyMMddHHmmss), which the
    # general date conversion does not recognise. The value is the endpoint's local clock, so it
    # is kept with an unspecified kind rather than being labelled with this computer's offset.
    $lastUpdateCheck = $null
    if (-not [string]::IsNullOrWhiteSpace($LastUpdateCheckText)) {
        $parsedUpdateCheck = [datetime]::MinValue
        if ([datetime]::TryParseExact($LastUpdateCheckText.Trim(), 'yyyyMMddHHmmss', [Globalization.CultureInfo]::InvariantCulture,
                [Globalization.DateTimeStyles]::None, [ref]$parsedUpdateCheck)) {
            $lastUpdateCheck = $parsedUpdateCheck
        }
        else { $lastUpdateCheck = ConvertTo-KNATDateTime $LastUpdateCheckText }
    }

    $data = [pscustomobject]@{
        SchemaVersion                       = '1.0'
        ComputerName                        = $ComputerName
        ProductFamily                       = 'TrellixOrMcAfee'
        State                               = $state
        Installed                           = $installed
        ServiceName                         = 'masvc'
        ServiceState                        = $serviceState
        ServiceStartMode                    = $serviceStartMode
        AgentVersion                        = if ([string]::IsNullOrWhiteSpace($AgentVersion)) { $null } else { $AgentVersion }
        PackageVersion                      = if ([string]::IsNullOrWhiteSpace($PackageVersion)) { $null } else { $PackageVersion }
        LastUpdateCheck                     = $lastUpdateCheck
        LastUpdateCheckText                 = if ([string]::IsNullOrWhiteSpace($LastUpdateCheckText)) { $null } else { $LastUpdateCheckText }
        SystemCoreVersion                   = if ([string]::IsNullOrWhiteSpace($SystemCoreVersion)) { $null } else { $SystemCoreVersion }
        AntimalwareCoreVersion              = if ([string]::IsNullOrWhiteSpace($AntimalwareCoreVersion)) { $null } else { $AntimalwareCoreVersion }
        DataLossPreventionVersion           = if ([string]::IsNullOrWhiteSpace($DataLossPreventionVersion)) { $null } else { $DataLossPreventionVersion }
        EndpointAvVersion                   = if ([string]::IsNullOrWhiteSpace($EndpointAvVersion)) { $null } else { $EndpointAvVersion }
        LatestAmCoreAvailable               = if ([string]::IsNullOrWhiteSpace($LatestAmCoreAvailable)) { $null } else { $LatestAmCoreAvailable }
        HostIntrusionPreventionVersion      = if ([string]::IsNullOrWhiteSpace($HostIntrusionPreventionVersion)) { $null } else { $HostIntrusionPreventionVersion }
        HostIntrusionPreventionCoreVersion  = if ([string]::IsNullOrWhiteSpace($HostIntrusionPreventionCoreVersion)) { $null } else { $HostIntrusionPreventionCoreVersion }
        NetworkIntrusionPreventionVersion   = if ([string]::IsNullOrWhiteSpace($NetworkIntrusionPreventionVersion)) { $null } else { $NetworkIntrusionPreventionVersion }
        PolicyAgentVersion                  = if ([string]::IsNullOrWhiteSpace($PolicyAgentVersion)) { $null } else { $PolicyAgentVersion }
        BaselinePluginVersion               = if ([string]::IsNullOrWhiteSpace($BaselinePluginVersion)) { $null } else { $BaselinePluginVersion }
        ManagementServerNamesIncluded       = $IncludeManagementServerNames
        ManagementServerNames               = if ($IncludeManagementServerNames) { @($ManagementServerNames) } else { @() }
        ComplianceEvaluated                 = $false
        ScanInitiated                       = $false
        RemediationAttempted                = $false
        Findings                            = $findings.ToArray()
        CollectionWarnings                  = @($CollectionWarnings)
        AssessedAt                          = [datetimeoffset]::Now
    }
    $data.PSObject.TypeNames.Insert(0, 'KNAT.EndpointSecurityHealth')
    return $data
}
