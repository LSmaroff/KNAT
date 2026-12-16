function Install-KNATRsat {
    <#
    .SYNOPSIS
        Installs Remote Server Administration Tools (RSAT) on this PC.

    .DESCRIPTION
        Adds RSAT Features on Demand to this PC with Add-WindowsCapability -Online. With no
        -Name, the recommended tools that are not installed yet are added (Active Directory,
        Group Policy, DNS, DHCP, BitLocker recovery). -Name takes short names such as
        Rsat.ActiveDirectory.DS-LDS.Tools.

        Windows downloads the tools from Windows Update or the configured update server. When
        RSAT.featureSource is set (a folder with the Features on Demand files), that folder
        is used instead (-Source -LimitAccess). Installing needs an elevated session and is
        refused when RSAT.allowInstall is false. One record per tool is returned, and one
        ToolInvoked event is written to the KNAT application log.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param (
        [ValidatePattern('^Rsat\.[A-Za-z0-9.-]+$')][string[]]$Name,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )
    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration } else { $Configuration }
    if (-not ($effective.RSAT.allowInstall -is [bool] -and $effective.RSAT.allowInstall)) {
        throw 'Installing RSAT is turned off in the settings (RSAT.allowInstall).'
    }
    $identity = Get-KNATIdentityContext
    if (-not [bool]$identity.IsElevated) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ELEVATION_REQUIRED' -Category PermissionDenied -TargetObject 'RSAT' `
                -Message 'Installing RSAT needs KNAT to run as administrator.')
    }
    $status = @(Get-KNATRsatStatus)
    $names = @($Name | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $wanted = @(
        if ($names.Count -eq 0) { $status | Where-Object { $_.Recommended -and $_.State -ne 'Installed' } }
        else { $status | Where-Object { $names -contains $_.ShortName } }
    )
    if ($names.Count -gt 0) {
        $offered = @($status | ForEach-Object { $_.ShortName })
        $missing = @($names | Where-Object { $offered -notcontains $_ })
        if ($missing.Count -gt 0) { throw ('This PC does not offer: {0}' -f ($missing -join ', ')) }
    }
    $source = [string]$effective.RSAT.featureSource
    $results = New-Object System.Collections.Generic.List[object]
    foreach ($tool in $wanted) {
        if ($tool.State -eq 'Installed') {
            $results.Add([pscustomobject]@{ Name = $tool.ShortName; State = 'Installed'; Succeeded = $true; RestartNeeded = $false; Message = 'Already installed.' })
            continue
        }
        if (-not $PSCmdlet.ShouldProcess('this PC', ('Install {0}' -f $tool.ShortName))) { continue }
        try {
            $outcome = Add-KNATWindowsCapability -Name $tool.Name -Source $source
            $restart = ($null -ne $outcome -and $null -ne $outcome.PSObject.Properties['RestartNeeded'] -and [bool]$outcome.RestartNeeded)
            $results.Add([pscustomobject]@{ Name = $tool.ShortName; State = 'Installed'; Succeeded = $true; RestartNeeded = $restart; Message = 'Installed.' })
        }
        catch {
            $results.Add([pscustomobject]@{ Name = $tool.ShortName; State = $tool.State; Succeeded = $false; RestartNeeded = $false; Message = $_.Exception.Message })
        }
    }
    $succeeded = @($results | Where-Object { $_.Succeeded }).Count
    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Install-KNATRsat' `
            -Status $(if ($succeeded -eq $results.Count) { 'Succeeded' } else { 'Failed' }) `
            -TargetCount $results.Count -SucceededCount $succeeded -FailedCount ($results.Count - $succeeded) `
            -Message ('RSAT install on this PC: {0} of {1} tools ready.' -f $succeeded, $results.Count) `
            -Data @{ Tools = @($results | ForEach-Object { $_.Name }) }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }
    foreach ($result in $results) { $result.PSObject.TypeNames.Insert(0, 'KNAT.RsatInstallResult') }
    return $results.ToArray()
}
