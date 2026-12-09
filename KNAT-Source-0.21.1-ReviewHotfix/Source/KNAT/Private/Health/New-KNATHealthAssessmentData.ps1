function New-KNATHealthAssessmentData {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [AllowNull()][object]$EndpointHealth,
        [AllowNull()][object]$ConfigMgrHealth,
        [AllowNull()][object]$TaniumHealth,
        [AllowNull()][object]$WindowsUpdateStatus,
        [AllowNull()][object]$EndpointSecurityHealth,
        [AllowNull()][object]$WindowsBaseline,
        [AllowEmptyCollection()][string[]]$CollectionWarnings = @()
    )

    $endpointState = if ($null -eq $EndpointHealth) { 'Unavailable' } else { [string](Get-KNATObjectPropertyValue -InputObject $EndpointHealth -Name 'State') }
    $configMgrState = if ($null -eq $ConfigMgrHealth) { 'Unavailable' } else { [string](Get-KNATObjectPropertyValue -InputObject $ConfigMgrHealth -Name 'State') }
    $taniumState = if ($null -eq $TaniumHealth) { 'Unavailable' } else { [string](Get-KNATObjectPropertyValue -InputObject $TaniumHealth -Name 'State') }
    $updateState = if ($null -eq $WindowsUpdateStatus) { 'Unavailable' } else { [string](Get-KNATObjectPropertyValue -InputObject $WindowsUpdateStatus -Name 'OperationalState') }
    $securityState = if ($null -eq $EndpointSecurityHealth) { 'Unavailable' } else { [string](Get-KNATObjectPropertyValue -InputObject $EndpointSecurityHealth -Name 'State') }
    $baselineState = if ($null -eq $WindowsBaseline) { 'Unavailable' } else { [string](Get-KNATObjectPropertyValue -InputObject $WindowsBaseline -Name 'EvidenceStatus') }

    $findings = New-Object System.Collections.Generic.List[object]
    foreach ($component in @(
        [pscustomobject]@{ Name='EndpointHealth'; Data=$EndpointHealth },
        [pscustomobject]@{ Name='ConfigMgr'; Data=$ConfigMgrHealth },
        [pscustomobject]@{ Name='Tanium'; Data=$TaniumHealth },
        [pscustomobject]@{ Name='WindowsUpdate'; Data=$WindowsUpdateStatus },
        [pscustomobject]@{ Name='EndpointSecurity'; Data=$EndpointSecurityHealth }
    )) {
        if ($null -eq $component.Data) { continue }
        foreach ($finding in @(Get-KNATObjectPropertyValue -InputObject $component.Data -Name 'Findings')) {
            if ($null -eq $finding) { continue }
            $findings.Add([pscustomobject]@{
                Component = $component.Name
                Severity  = [string](Get-KNATObjectPropertyValue -InputObject $finding -Name 'Severity')
                Code      = [string](Get-KNATObjectPropertyValue -InputObject $finding -Name 'Code')
                Summary   = [string](Get-KNATObjectPropertyValue -InputObject $finding -Name 'Summary')
            })
        }
    }

    $critical = ($endpointState -eq 'Critical')
    $attentionRequired = ($endpointState -in @('Critical','Warning')) -or
        ($configMgrState -eq 'Warning') -or ($taniumState -eq 'Warning') -or
        ($updateState -eq 'AttentionRequired') -or ($securityState -eq 'Warning')
    $availableCount = 0
    $missingCount = 0
    foreach ($componentData in @($EndpointHealth, $ConfigMgrHealth, $TaniumHealth, $WindowsUpdateStatus, $EndpointSecurityHealth, $WindowsBaseline)) {
        if ($null -eq $componentData) { $missingCount++ } else { $availableCount++ }
    }
    $incomplete = $missingCount -gt 0 -or
        $endpointState -eq 'Unknown' -or $configMgrState -eq 'Unknown' -or $taniumState -eq 'Unknown' -or
        $updateState -eq 'Unknown' -or $securityState -eq 'Unknown' -or $baselineState -in @('Partial','Unknown')
    $overallState = if ($critical) { 'Critical' } elseif ($attentionRequired) { 'AttentionRequired' } elseif ($incomplete) { 'Incomplete' } else { 'Available' }

    $data = [pscustomobject]@{
        SchemaVersion           = '1.0'
        ComputerName            = $ComputerName
        OverallState            = $overallState
        ComponentCount          = 6
        AvailableComponentCount = $availableCount
        ComponentStates         = [pscustomobject]@{
            EndpointHealth   = $endpointState
            ConfigMgr        = $configMgrState
            Tanium           = $taniumState
            WindowsUpdate    = $updateState
            EndpointSecurity = $securityState
            WindowsBaseline  = $baselineState
        }
        EndpointHealth           = $EndpointHealth
        ConfigMgrHealth          = $ConfigMgrHealth
        TaniumHealth             = $TaniumHealth
        WindowsUpdateStatus      = $WindowsUpdateStatus
        EndpointSecurityHealth   = $EndpointSecurityHealth
        WindowsBaseline          = $WindowsBaseline
        Findings                 = $findings.ToArray()
        CollectionWarnings       = @($CollectionWarnings)
        ComplianceEvaluated      = $false
        ScansInitiated           = $false
        RemediationAttempted     = $false
        AssessedAt               = [datetimeoffset]::Now
    }
    $data.PSObject.TypeNames.Insert(0, 'KNAT.HealthAssessment')
    return $data
}
