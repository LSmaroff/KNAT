function ConvertTo-KNATHealthReportRow {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][object]$InputObject)

    # Get-KNATHealthAssessment nests the six components below Data. The six component commands
    # (Get-KNATEndpointHealth and the others) carry the component object itself in Data.
    $componentByTypeName = @{
        'KNAT.HealthAssessment'       = 'Consolidated'
        'KNAT.EndpointHealth'         = 'EndpointHealth'
        'KNAT.ConfigMgrClientHealth'  = 'ConfigMgrHealth'
        'KNAT.TaniumClientHealth'     = 'TaniumHealth'
        'KNAT.WindowsUpdateStatus'    = 'WindowsUpdateStatus'
        'KNAT.EndpointSecurityHealth' = 'EndpointSecurityHealth'
        'KNAT.WindowsBaseline'        = 'WindowsBaseline'
    }
    # Results read back from operation storage lose their type names but keep the command name.
    $componentByFunction = @{
        'Get-KNATHealthAssessment'       = 'Consolidated'
        'Get-KNATEndpointHealth'         = 'EndpointHealth'
        'Get-KNATConfigMgrClientHealth'  = 'ConfigMgrHealth'
        'Get-KNATTaniumClientHealth'     = 'TaniumHealth'
        'Get-KNATWindowsUpdateStatus'    = 'WindowsUpdateStatus'
        'Get-KNATEndpointSecurityHealth' = 'EndpointSecurityHealth'
        'Get-KNATWindowsBaseline'        = 'WindowsBaseline'
    }
    $getComponentKind = {
        param([AllowNull()][object]$Candidate)
        if ($null -eq $Candidate) { return $null }
        foreach ($typeName in @($Candidate.PSObject.TypeNames)) {
            $name = ([string]$typeName) -replace '^Deserialized\.', ''
            if ($componentByTypeName.ContainsKey($name)) { return $componentByTypeName[$name] }
        }
        return $null
    }

    $data = Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Data'
    $kind = & $getComponentKind $data
    if ($null -eq $data) {
        # A health data object piped directly, without a target-result wrapper.
        $kind = & $getComponentKind $InputObject
        if ($null -ne $kind -or $null -ne $InputObject.PSObject.Properties['OverallState']) { $data = $InputObject }
    }
    if ($null -eq $kind -and $null -ne $data) {
        $functionName = [string](Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Function')
        if ($componentByFunction.ContainsKey($functionName)) { $kind = $componentByFunction[$functionName] }
    }
    $isSingleComponent = ($null -ne $kind -and $kind -ne 'Consolidated')

    $resultStatus = Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Status'
    $errorObject = Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Error'
    $errorSummary = if ($null -eq $errorObject) { $null } else { Get-KNATObjectPropertyValue -InputObject $errorObject -Name 'Summary' }

    $components = @{}
    foreach ($componentName in @('EndpointHealth', 'ConfigMgrHealth', 'TaniumHealth', 'WindowsUpdateStatus', 'EndpointSecurityHealth', 'WindowsBaseline')) {
        $component = $null
        if ($null -ne $data) {
            if ($kind -eq $componentName) { $component = $data }
            elseif (-not $isSingleComponent) { $component = Get-KNATObjectPropertyValue -InputObject $data -Name $componentName }
        }
        $components[$componentName] = $component
    }
    $endpoint = $components['EndpointHealth']
    $configMgr = $components['ConfigMgrHealth']
    $tanium = $components['TaniumHealth']
    $update = $components['WindowsUpdateStatus']
    $security = $components['EndpointSecurityHealth']
    $baseline = $components['WindowsBaseline']
    $latestHotFix = if ($null -eq $update) { $null } else { Get-KNATObjectPropertyValue -InputObject $update -Name 'LatestInstalledHotFix' }

    $computerName = if ($null -ne $data) { Get-KNATObjectPropertyValue -InputObject $data -Name 'ComputerName' } else { $null }
    if ([string]::IsNullOrWhiteSpace([string]$computerName)) { $computerName = Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Target' }

    # A missing Findings or CollectionWarnings property counts as zero; @($null).Count would be 1.
    $findings = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'Findings' }
    $collectionWarnings = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'CollectionWarnings' }
    # Windows Update status and Windows baseline evidence record CollectedAt instead of AssessedAt.
    $assessedAt = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'AssessedAt' }
    if ($null -eq $assessedAt -and $null -ne $data) { $assessedAt = Get-KNATObjectPropertyValue -InputObject $data -Name 'CollectedAt' }

    [pscustomobject]@{
        ComputerName                  = $computerName
        ResultStatus                  = $resultStatus
        ErrorSummary                  = $errorSummary
        OverallState                  = if ($null -eq $data -or $isSingleComponent) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'OverallState' }
        EndpointState                 = if ($null -eq $endpoint) { $null } else { Get-KNATObjectPropertyValue -InputObject $endpoint -Name 'State' }
        SystemDriveFreePercent        = if ($null -eq $endpoint) { $null } else { Get-KNATObjectPropertyValue -InputObject $endpoint -Name 'SystemDriveFreePercent' }
        PendingRestartState           = if ($null -eq $endpoint) { $null } else { Get-KNATObjectPropertyValue -InputObject $endpoint -Name 'PendingRestartState' }
        ConfigMgrState                = if ($null -eq $configMgr) { $null } else { Get-KNATObjectPropertyValue -InputObject $configMgr -Name 'State' }
        ConfigMgrVersion              = if ($null -eq $configMgr) { $null } else { Get-KNATObjectPropertyValue -InputObject $configMgr -Name 'ClientVersion' }
        TaniumState                   = if ($null -eq $tanium) { $null } else { Get-KNATObjectPropertyValue -InputObject $tanium -Name 'State' }
        TaniumVersion                 = if ($null -eq $tanium) { $null } else { Get-KNATObjectPropertyValue -InputObject $tanium -Name 'ClientVersion' }
        EndpointSecurityState         = if ($null -eq $security) { $null } else { Get-KNATObjectPropertyValue -InputObject $security -Name 'State' }
        EndpointSecurityAgentVersion  = if ($null -eq $security) { $null } else { Get-KNATObjectPropertyValue -InputObject $security -Name 'AgentVersion' }
        EndpointAvVersion             = if ($null -eq $security) { $null } else { Get-KNATObjectPropertyValue -InputObject $security -Name 'EndpointAvVersion' }
        WindowsUpdateState            = if ($null -eq $update) { $null } else { Get-KNATObjectPropertyValue -InputObject $update -Name 'OperationalState' }
        LatestHotFixId                = if ($null -eq $latestHotFix) { $null } else { Get-KNATObjectPropertyValue -InputObject $latestHotFix -Name 'HotFixId' }
        LatestHotFixInstalledOn       = if ($null -eq $latestHotFix) { $null } else { Get-KNATObjectPropertyValue -InputObject $latestHotFix -Name 'InstalledOn' }
        WindowsProductName            = if ($null -eq $baseline) { $null } else { Get-KNATObjectPropertyValue -InputObject $baseline -Name 'ProductName' }
        WindowsDisplayVersion         = if ($null -eq $baseline) { $null } else { Get-KNATObjectPropertyValue -InputObject $baseline -Name 'DisplayVersion' }
        WindowsFullBuild              = if ($null -eq $baseline) { $null } else { Get-KNATObjectPropertyValue -InputObject $baseline -Name 'FullBuild' }
        StandardDesktopConfiguration  = if ($null -eq $baseline) { $null } else { Get-KNATObjectPropertyValue -InputObject $baseline -Name 'StandardDesktopConfigurationVersion' }
        Manufacturer                  = if ($null -eq $baseline) { $null } else { Get-KNATObjectPropertyValue -InputObject $baseline -Name 'Manufacturer' }
        Model                         = if ($null -eq $baseline) { $null } else { Get-KNATObjectPropertyValue -InputObject $baseline -Name 'Model' }
        FindingCount                  = if ($null -eq $findings) { 0 } else { @($findings).Count }
        CollectionWarningCount        = if ($null -eq $collectionWarnings) { 0 } else { @($collectionWarnings).Count }
        ComplianceEvaluated           = if ($null -eq $data) { $false } else { [bool](Get-KNATObjectPropertyValue -InputObject $data -Name 'ComplianceEvaluated') }
        AssessedAt                    = $assessedAt
    }
}
