function Remove-KNATUserProfile {
    <#
    .SYNOPSIS
        Removes old, unused user profiles from a computer with the profile cleanup script.

    .DESCRIPTION
        Copies Tools\Remove-InactiveUserProfiles.ps1 (the operator's profile cleanup script,
        shipped with KNAT) to the computer and runs it there over PowerShell remoting. The
        script removes a profile only when it belongs to a real user account, is not loaded,
        special, temporary, mandatory, or roaming (unless -IncludeRoamingProfiles), is not the
        built-in Administrator, is not excluded, and has not been used for -InactiveDays days
        (read from the ProfileList registry times). -AllUnloadedProfiles drops the age rule.

        -Preview runs the script with -WhatIf: nothing is removed, and the result lists what
        would be. The script writes its own log on the computer under
        Windows\Logs\UserProfileCleanup; KNAT reads it back and returns one row per profile.

        Exclusions default to the Profiles settings (excludedFolderNames, excludedAccounts,
        excludedSids). The command needs an elevated session of an administrative account and
        writes one ToolInvoked event to the KNAT application log.

    .OUTPUTS
        KNAT.ProfileCleanupResult: ComputerName, Mode, Removed, WouldRemove, Failed, Skipped,
        Summary, LogPath, and Profiles (one KNAT.ProfileCleanupRecord per profile: Profile,
        Sid, Action, Reason).
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High', DefaultParameterSetName = 'ByAge')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [Parameter(Mandatory, ParameterSetName = 'ByAge')][ValidateRange(1, 3650)][int]$InactiveDays,
        [Parameter(Mandatory, ParameterSetName = 'AllUnloaded')][switch]$AllUnloadedProfiles,
        [AllowEmptyCollection()][string[]]$ExcludedProfiles,
        [switch]$IncludeRoamingProfiles,
        [switch]$Preview,
        [ValidateRange(60, 14400)][int]$TimeoutSeconds = 1800,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration } else { $Configuration }
    if (-not $PSBoundParameters.ContainsKey('ExcludedProfiles')) {
        $ExcludedProfiles = @(
            @($effective.Profiles.excludedFolderNames) + @($effective.Profiles.excludedAccounts) + @($effective.Profiles.excludedSids) |
                Where-Object { $_ -is [string] -and -not [string]::IsNullOrWhiteSpace($_) }
        )
    }
    foreach ($exclusion in @($ExcludedProfiles)) {
        if ([string]$exclusion -notmatch '^[A-Za-z0-9 ._$\\-]{1,256}$') { throw "The exclusion '$exclusion' is not a folder name, account name, or SID." }
    }
    $scriptPath = Join-Path $script:KNATModuleRoot 'Tools\Remove-InactiveUserProfiles.ps1'
    if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) { throw "The profile cleanup script is missing from this KNAT package: $scriptPath" }

    $resolved = Resolve-KNATRemoteOperationTarget -ComputerName $ComputerName -Configuration $Configuration
    $previewRun = ($Preview -or $WhatIfPreference)
    $rule = if ($AllUnloadedProfiles) { 'every unused profile' } else { ('profiles unused for {0} days' -f $InactiveDays) }
    if (-not $previewRun -and -not $PSCmdlet.ShouldProcess($resolved.ComputerName, ('Remove {0}' -f $rule))) { return }

    $scriptParameters = @{ ExcludedProfiles = [string[]]@($ExcludedProfiles) }
    if ($AllUnloadedProfiles) { $scriptParameters['IncludeAllUnloadedProfiles'] = $true } else { $scriptParameters['InactiveForDays'] = $InactiveDays }
    if ($IncludeRoamingProfiles) { $scriptParameters['IncludeRoamingProfiles'] = $true }
    if ($previewRun) { $scriptParameters['WhatIf'] = $true }

    $outcome = Invoke-KNATRemoteSessionOperation -ComputerName $resolved.ComputerName -IsLocal $resolved.IsLocal `
        -Operation RemoveUserProfiles -LocalFile $scriptPath -Arguments @{ Parameters = $scriptParameters } -TimeoutSeconds $TimeoutSeconds
    $logText = if ($null -ne $outcome.Details -and $null -ne $outcome.Details.PSObject.Properties['LogText']) { [string]$outcome.Details.LogText } else { '' }
    $remoteLog = if ($null -ne $outcome.Details -and $null -ne $outcome.Details.PSObject.Properties['LogPath']) { [string]$outcome.Details.LogPath } else { $null }
    $profiles = @(ConvertFrom-KNATProfileCleanupLog -Text $logText -Preview:$previewRun)
    $count = { param ($Action) @($profiles | Where-Object { $_.Action -eq $Action }).Count }
    $succeeded = ($outcome.ExitCode -eq 0 -and (& $count 'Failed') -eq 0)

    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Remove-KNATUserProfile' `
            -Status $(if ($succeeded) { 'Succeeded' } else { 'Failed' }) -TargetCount 1 `
            -SucceededCount $(if ($succeeded) { 1 } else { 0 }) -FailedCount $(if ($succeeded) { 0 } else { 1 }) `
            -Message ('Profile cleanup on {0} ({1}, {2}): {3}' -f $resolved.ComputerName, $(if ($previewRun) { 'preview' } else { 'live' }), $rule, [string]$outcome.Output) `
            -Data @{ ComputerName = $resolved.ComputerName; Preview = [bool]$previewRun; Removed = (& $count 'Removed'); Failed = (& $count 'Failed'); RemoteLog = $remoteLog }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        ComputerName  = $resolved.ComputerName
        Mode          = $(if ($previewRun) { 'Preview' } else { 'Live' })
        Rule          = $rule
        Removed       = & $count 'Removed'
        WouldRemove   = & $count 'Would remove'
        Failed        = & $count 'Failed'
        Skipped       = & $count 'Skipped'
        Succeeded     = $succeeded
        Summary       = [string]$outcome.Output
        LogPath       = $remoteLog
        Profiles      = $profiles
        CompletedAt   = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ProfileCleanupResult')
    return $result
}
