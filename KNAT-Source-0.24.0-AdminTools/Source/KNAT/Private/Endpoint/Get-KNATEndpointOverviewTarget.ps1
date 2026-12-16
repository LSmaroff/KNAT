function Get-KNATEndpointOverviewTarget {
    <#
    .SYNOPSIS
        Collects the overview of one endpoint.

    .DESCRIPTION
        The collector behind Get-KNATEndpointOverview. It reuses the operating-system,
        hardware, pending-restart, and session collectors over one CIM query context, and adds
        the signed-in users with their Active Directory names. Each part that fails becomes a
        warning. The collector fails only when no part answered at all. Read-only.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowNull()][object]$Configuration,
        [bool]$SkipDirectoryLookup = $false
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $warnings = New-Object System.Collections.Generic.List[string]
    $failureMessages = New-Object System.Collections.Generic.List[string]
    $queryCount = 0
    $context = $null
    $transport = if ($Target.IsLocal) { 'LocalCim' } else { 'CimWSMan' }
    $operatingSystemData = $null
    $hardwareData = $null
    $pendingRestartData = $null
    $computerSystem = $null

    # One time budget for the whole overview: the session read and the directory lookup get a
    # bounded share, a small reserve is kept for writing the result, and CIM gets the rest.
    $sessionSeconds = [int][Math]::Max(1, [Math]::Min(30, [Math]::Floor($TimeoutSeconds / 6)))
    $directorySeconds = [int][Math]::Max(1, [Math]::Min(20, [Math]::Floor($TimeoutSeconds / 6)))
    $reserveSeconds = [int][Math]::Max(1, [Math]::Min(10, [Math]::Floor($TimeoutSeconds / 10)))
    $cimSeconds = [int][Math]::Max(1, $TimeoutSeconds - $sessionSeconds - $directorySeconds - $reserveSeconds)

    try {
        try {
            $context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $cimSeconds
            $transport = [string]$context.Transport
        }
        catch {
            $failureMessages.Add([string]$_.Exception.Message)
            $warnings.Add("The computer did not answer CIM queries. $($_.Exception.Message)")
        }

        if ($null -ne $context) {
            try {
                $operatingSystemResult = Get-KNATOperatingSystemInventoryTarget -Target $Target -TimeoutSeconds $cimSeconds -Context $context
                $operatingSystemData = $operatingSystemResult.Data
                $queryCount += [int]$operatingSystemResult.QueryCount
                foreach ($warning in @($operatingSystemResult.Warnings)) { $warnings.Add("OperatingSystem: $warning") }
            }
            catch {
                $failureMessages.Add([string]$_.Exception.Message)
                $warnings.Add("Operating-system data was unavailable. $($_.Exception.Message)")
            }

            try {
                $hardwareResult = Get-KNATHardwareInventoryTarget -Target $Target -TimeoutSeconds $cimSeconds -Context $context
                $hardwareData = $hardwareResult.Data
                $queryCount += [int]$hardwareResult.QueryCount
                foreach ($warning in @($hardwareResult.Warnings)) { $warnings.Add("Hardware: $warning") }
            }
            catch {
                $failureMessages.Add([string]$_.Exception.Message)
                $warnings.Add("Hardware data was unavailable. $($_.Exception.Message)")
            }

            try {
                $computerSystem = Invoke-KNATCimQuery -Context $context -ClassName 'Win32_ComputerSystem' `
                    -Property @('DNSHostName', 'Domain', 'PartOfDomain') | Select-Object -First 1
                $queryCount++
            }
            catch {
                $warnings.Add("The DNS host name was unavailable. $($_.Exception.Message)")
            }

            try {
                $pendingRestartResult = Get-KNATPendingRestartTarget -Target $Target -TimeoutSeconds $cimSeconds -Context $context
                $pendingRestartData = $pendingRestartResult.Data
                $queryCount += [int]$pendingRestartResult.QueryCount
                foreach ($warning in @($pendingRestartResult.Warnings)) { $warnings.Add("PendingRestart: $warning") }
            }
            catch {
                $warnings.Add("Pending-restart evidence was unavailable. $($_.Exception.Message)")
            }
        }

        $signedIn = Get-KNATSignedInUserReport -Target $Target -Configuration $Configuration `
            -TimeoutSeconds $sessionSeconds -DirectoryTimeoutSeconds $directorySeconds -SkipDirectoryLookup $SkipDirectoryLookup
        $queryCount++
        foreach ($warning in @($signedIn.Warnings)) { $warnings.Add("SignedInUsers: $warning") }

        $cimAnswered = ($null -ne $operatingSystemData -or $null -ne $hardwareData -or $null -ne $computerSystem -or $null -ne $pendingRestartData)
        if (-not $cimAnswered -and -not $signedIn.Reachable) {
            # Keep the reasons (for example 'Access is denied.') so the failure can be classified.
            $causes = @($failureMessages.ToArray() | ForEach-Object { ([string]$_).Trim() } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
            throw ((@("$($Target.ComputerName) did not answer: no overview data could be read.") + $causes) -join ' ')
        }

        $pendingRestart = $null
        $pendingRestartState = 'Unknown'
        if ($null -ne $pendingRestartData) {
            $pendingRestartState = [string]$pendingRestartData.State
            if ($pendingRestartState -eq 'Pending') { $pendingRestart = $true }
            elseif ($pendingRestartState -eq 'NotPending' -or $pendingRestartState -eq 'Partial') { $pendingRestart = $false }
        }

        $dnsHostName = $null
        $domain = $null
        if ($null -ne $computerSystem) {
            $dnsHostName = [string](Get-KNATObjectPropertyValue -InputObject $computerSystem -Name 'DNSHostName')
            $domain = [string](Get-KNATObjectPropertyValue -InputObject $computerSystem -Name 'Domain')
        }
        if ([string]::IsNullOrWhiteSpace($domain) -and $null -ne $hardwareData) { $domain = [string]$hardwareData.Domain }
        if ([string]::IsNullOrWhiteSpace($dnsHostName)) { $dnsHostName = $null }
        if ([string]::IsNullOrWhiteSpace($domain)) { $domain = $null }

        $osVersion = $null
        $osBuild = $null
        $lastBoot = $null
        $uptime = $null
        if ($null -ne $operatingSystemData) {
            $osVersion = if (-not [string]::IsNullOrWhiteSpace([string]$operatingSystemData.DisplayVersion)) {
                [string]$operatingSystemData.DisplayVersion
            }
            elseif ($null -ne $operatingSystemData.Version) { [string]$operatingSystemData.Version }
            else { $null }
            $osBuild = [string]$operatingSystemData.FullBuild
            $lastBoot = $operatingSystemData.LastBoot
            $uptime = $operatingSystemData.Uptime
        }

        $data = [pscustomobject]@{
            SchemaVersion       = '1.0'
            ComputerName        = [string]$Target.ComputerName
            DnsHostName         = $dnsHostName
            Domain              = $domain
            Reachable           = $true
            OperatingSystem     = if ($null -eq $operatingSystemData) { $null } else { [string]$operatingSystemData.Caption }
            OsVersion           = $osVersion
            OsBuild             = if ([string]::IsNullOrWhiteSpace($osBuild)) { $null } else { $osBuild }
            LastBoot            = $lastBoot
            Uptime              = $uptime
            UptimeText          = ConvertTo-KNATUptimeText -Uptime $uptime
            PendingRestart      = $pendingRestart
            PendingRestartState = $pendingRestartState
            Manufacturer        = if ($null -eq $hardwareData) { $null } else { [string]$hardwareData.Manufacturer }
            Model               = if ($null -eq $hardwareData) { $null } else { [string]$hardwareData.Model }
            SerialNumber        = if ($null -eq $hardwareData) { $null } else { $hardwareData.SerialNumber }
            SignedInUsers       = [object[]]@($signedIn.Sessions)
            SignedInCount       = $signedIn.SignedInCount
            ActiveCount         = $signedIn.ActiveCount
            SignedInUsersKnown  = [bool]$signedIn.Reachable
            DirectoryLookup     = [string]$signedIn.DirectoryLookup
            Warnings            = [string[]]$warnings.ToArray()
            CollectedAt         = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.EndpointOverview')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'KNAT.EndpointOverview' -Transport $transport `
            -Data $data -Warnings $warnings.ToArray() -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }
}
