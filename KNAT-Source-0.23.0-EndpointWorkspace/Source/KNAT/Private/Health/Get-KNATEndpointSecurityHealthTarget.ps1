function Get-KNATEndpointSecurityHealthTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [bool]$IncludeManagementServerNames = $false
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $context = $null
    $warnings = New-Object System.Collections.Generic.List[string]
    $service = $null
    $serviceQuerySucceeded = $false
    $agentVersion = $null
    $packageVersion = $null
    $lastUpdateCheck = $null
    $systemCoreVersion = $null
    $antimalwareCoreVersion = $null
    $dataLossPreventionVersion = $null
    $endpointAvVersion = $null
    $latestAmCoreAvailable = $null
    $hostIntrusionPreventionVersion = $null
    $hostIntrusionPreventionCoreVersion = $null
    $networkIntrusionPreventionVersion = $null
    $policyAgentVersion = $null
    $baselinePluginVersion = $null
    $managementServerNames = @()
    $queryCount = 0

    try {
        $context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        try {
            $service = Invoke-KNATCimQuery -Context $context -ClassName 'Win32_Service' `
                -Property @('Name','DisplayName','State','StartMode','Status','ProcessId') -Filter "Name='masvc'" |
                Select-Object -First 1
            $serviceQuerySucceeded = $true
            $queryCount++
        }
        catch { $warnings.Add("Endpoint-security agent service state was unavailable. $($_.Exception.Message)") }

        $requests = @(
            [pscustomobject]@{ Field='AgentVersion'; ValueName='AgentVersion'; Paths=@('SOFTWARE\McAfee\Agent','SOFTWARE\WOW6432Node\McAfee\Agent') },
            [pscustomobject]@{ Field='PackageVersion'; ValueName='certPkgVersion'; Paths=@('SOFTWARE\Network Associates\TVD\Shared Components\Framework','SOFTWARE\WOW6432Node\Network Associates\TVD\Shared Components\Framework') },
            [pscustomobject]@{ Field='LastUpdateCheck'; ValueName='LastUpdateCheck'; Paths=@('SOFTWARE\Network Associates\TVD\Shared Components\Framework','SOFTWARE\WOW6432Node\Network Associates\TVD\Shared Components\Framework') },
            [pscustomobject]@{ Field='SystemCoreVersion'; ValueName='system_core_version'; Paths=@('SOFTWARE\McAfee\SystemCore','SOFTWARE\WOW6432Node\McAfee\SystemCore') },
            [pscustomobject]@{ Field='AntimalwareCoreVersion'; ValueName='szAMCoreVersion'; Paths=@('SOFTWARE\McAfee\AVSolution\AVS\AVS','SOFTWARE\WOW6432Node\McAfee\AVSolution\AVS\AVS') },
            [pscustomobject]@{ Field='DataLossPreventionVersion'; ValueName='AgentVersion'; Paths=@('SOFTWARE\McAfee\DLP\Agent','SOFTWARE\WOW6432Node\McAfee\DLP\Agent') },
            [pscustomobject]@{ Field='EndpointAvVersion'; ValueName='ProductVersion'; Paths=@('SOFTWARE\McAfee\Endpoint\AV','SOFTWARE\WOW6432Node\McAfee\Endpoint\AV') },
            [pscustomobject]@{ Field='LatestAmCoreAvailable'; ValueName='LatestAMCoreAvailable'; Paths=@('SOFTWARE\McAfee\Endpoint\AV\ENSAMCoreVersionTrack','SOFTWARE\WOW6432Node\McAfee\Endpoint\AV\ENSAMCoreVersionTrack') },
            [pscustomobject]@{ Field='HostIntrusionPreventionVersion'; ValueName='VERSION'; Paths=@('SOFTWARE\McAfee\Endpoint\Ips\HIP','SOFTWARE\WOW6432Node\McAfee\Endpoint\Ips\HIP') },
            [pscustomobject]@{ Field='HostIntrusionPreventionCoreVersion'; ValueName='HipsCoreVersion'; Paths=@('SOFTWARE\McAfee\HIP','SOFTWARE\WOW6432Node\McAfee\HIP') },
            [pscustomobject]@{ Field='NetworkIntrusionPreventionVersion'; ValueName='NipsVersion'; Paths=@('SOFTWARE\McAfee\HIP','SOFTWARE\WOW6432Node\McAfee\HIP') },
            [pscustomobject]@{ Field='PolicyAgentVersion'; ValueName='Version'; Paths=@('SOFTWARE\Network Associates\ePolicy Orchestrator\Application Plugins\PHCONTEN6000','SOFTWARE\WOW6432Node\Network Associates\ePolicy Orchestrator\Application Plugins\PHCONTEN6000') },
            [pscustomobject]@{ Field='BaselinePluginVersion'; ValueName='Version'; Paths=@('SOFTWARE\Network Associates\ePolicy Orchestrator\Application Plugins\S_USAF021001','SOFTWARE\WOW6432Node\Network Associates\ePolicy Orchestrator\Application Plugins\S_USAF021001') }
        )
        foreach ($request in $requests) {
            $selectedValue = $null
            foreach ($key in @($request.Paths)) {
                try {
                    $value = Get-KNATCimRegistryValue -Context $context -SubKey $key -ValueName $request.ValueName -ValueType String
                    $queryCount++
                    if (-not [string]::IsNullOrWhiteSpace([string]$value)) {
                        $selectedValue = [string]$value
                        break
                    }
                }
                catch { $warnings.Add("Endpoint-security registry value $($request.ValueName) was unavailable at $key. $($_.Exception.Message)") }
            }
            switch ($request.Field) {
                'AgentVersion' { $agentVersion = $selectedValue }
                'PackageVersion' { $packageVersion = $selectedValue }
                'LastUpdateCheck' { $lastUpdateCheck = $selectedValue }
                'SystemCoreVersion' { $systemCoreVersion = $selectedValue }
                'AntimalwareCoreVersion' { $antimalwareCoreVersion = $selectedValue }
                'DataLossPreventionVersion' { $dataLossPreventionVersion = $selectedValue }
                'EndpointAvVersion' { $endpointAvVersion = $selectedValue }
                'LatestAmCoreAvailable' { $latestAmCoreAvailable = $selectedValue }
                'HostIntrusionPreventionVersion' { $hostIntrusionPreventionVersion = $selectedValue }
                'HostIntrusionPreventionCoreVersion' { $hostIntrusionPreventionCoreVersion = $selectedValue }
                'NetworkIntrusionPreventionVersion' { $networkIntrusionPreventionVersion = $selectedValue }
                'PolicyAgentVersion' { $policyAgentVersion = $selectedValue }
                'BaselinePluginVersion' { $baselinePluginVersion = $selectedValue }
            }
        }

        if ($IncludeManagementServerNames) {
            foreach ($key in @('SOFTWARE\Network Associates\ePolicy Orchestrator\Agent','SOFTWARE\WOW6432Node\Network Associates\ePolicy Orchestrator\Agent')) {
                try {
                    $serverText = Get-KNATCimRegistryValue -Context $context -SubKey $key -ValueName 'ePOServerList' -ValueType String
                    $queryCount++
                    if (-not [string]::IsNullOrWhiteSpace([string]$serverText)) {
                        $managementServerNames = @(
                            ([string]$serverText -split ';') |
                                ForEach-Object { $_.Trim() } |
                                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                                Sort-Object -Unique
                        )
                        break
                    }
                }
                catch { $warnings.Add("Endpoint-security management-server data was unavailable at $key. $($_.Exception.Message)") }
            }
        }

        $data = New-KNATEndpointSecurityHealthData -ComputerName $Target.ComputerName -Service $service `
            -AgentVersion $agentVersion -PackageVersion $packageVersion -LastUpdateCheckText $lastUpdateCheck `
            -SystemCoreVersion $systemCoreVersion -AntimalwareCoreVersion $antimalwareCoreVersion `
            -DataLossPreventionVersion $dataLossPreventionVersion -EndpointAvVersion $endpointAvVersion `
            -LatestAmCoreAvailable $latestAmCoreAvailable `
            -HostIntrusionPreventionVersion $hostIntrusionPreventionVersion `
            -HostIntrusionPreventionCoreVersion $hostIntrusionPreventionCoreVersion `
            -NetworkIntrusionPreventionVersion $networkIntrusionPreventionVersion `
            -PolicyAgentVersion $policyAgentVersion -BaselinePluginVersion $baselinePluginVersion `
            -ManagementServerNames $managementServerNames `
            -IncludeManagementServerNames $IncludeManagementServerNames -CollectionWarnings $warnings.ToArray() `
            -ServiceQuerySucceeded $serviceQuerySucceeded
        return New-KNATInventoryProviderResult -Target $Target -Provider 'TrellixMcAfee' `
            -Transport $context.Transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }
}
