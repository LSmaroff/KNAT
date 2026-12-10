function ConvertTo-KNATHealthReportRow {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][object]$InputObject)

    $data = Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Data'
    if ($null -eq $data -and $null -ne $InputObject.PSObject.Properties['OverallState']) { $data = $InputObject }
    $resultStatus = Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Status'
    $errorObject = Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Error'
    $errorSummary = if ($null -eq $errorObject) { $null } else { Get-KNATObjectPropertyValue -InputObject $errorObject -Name 'Summary' }

    $endpoint = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'EndpointHealth' }
    $configMgr = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'ConfigMgrHealth' }
    $tanium = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'TaniumHealth' }
    $update = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'WindowsUpdateStatus' }
    $security = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'EndpointSecurityHealth' }
    $baseline = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'WindowsBaseline' }
    $latestHotFix = if ($null -eq $update) { $null } else { Get-KNATObjectPropertyValue -InputObject $update -Name 'LatestInstalledHotFix' }

    $computerName = if ($null -ne $data) { Get-KNATObjectPropertyValue -InputObject $data -Name 'ComputerName' } else { $null }
    if ([string]::IsNullOrWhiteSpace([string]$computerName)) { $computerName = Get-KNATObjectPropertyValue -InputObject $InputObject -Name 'Target' }

    [pscustomobject]@{
        ComputerName                  = $computerName
        ResultStatus                  = $resultStatus
        ErrorSummary                  = $errorSummary
        OverallState                  = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'OverallState' }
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
        FindingCount                  = if ($null -eq $data) { 0 } else { @(Get-KNATObjectPropertyValue -InputObject $data -Name 'Findings').Count }
        CollectionWarningCount        = if ($null -eq $data) { 0 } else { @(Get-KNATObjectPropertyValue -InputObject $data -Name 'CollectionWarnings').Count }
        ComplianceEvaluated           = if ($null -eq $data) { $false } else { [bool](Get-KNATObjectPropertyValue -InputObject $data -Name 'ComplianceEvaluated') }
        AssessedAt                    = if ($null -eq $data) { $null } else { Get-KNATObjectPropertyValue -InputObject $data -Name 'AssessedAt' }
    }
}
