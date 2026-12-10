function Test-KNATConfigurationData {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Configuration
    )

    $errors = New-Object System.Collections.Generic.List[string]
    $requiredSections = @(
        'Application', 'Paths', 'Runtime', 'Logging', 'Operations',
        'Targeting', 'Remoting', 'Safety', 'Identity', 'Inventory', 'Profiles',
        'ActiveDirectory', 'DRA', 'Health', 'ConfigMgr', 'Tanium',
        'WindowsUpdate', 'Packages', 'Tools', 'RSAT', 'Reports',
        'Maintenance'
    )

    if (-not $Configuration.Contains('schemaVersion') -or
        [string]$Configuration.schemaVersion -ne '1.0') {
        $errors.Add("schemaVersion must be '1.0'.")
    }

    foreach ($section in $requiredSections) {
        if (-not $Configuration.Contains($section)) {
            $errors.Add("Required configuration section '$section' is missing.")
        }
        elseif ($Configuration[$section] -isnot [System.Collections.IDictionary]) {
            $errors.Add("Configuration section '$section' must be an object.")
        }
    }

    if ($errors.Count -eq 0) {
        $rangeChecks = @(
            @('Logging.maximumFileSizeMB', $Configuration.Logging.maximumFileSizeMB, 1, 1024),
            @('Logging.retentionDays', $Configuration.Logging.retentionDays, 1, 3650),
            @('Operations.historyRetentionDays', $Configuration.Operations.historyRetentionDays, 1, 3650),
            @('Operations.checkpointBatchSize', $Configuration.Operations.checkpointBatchSize, 1, 1000),
            @('Targeting.maximumTargets', $Configuration.Targeting.maximumTargets, 1, 1000),
            @('Targeting.warningThreshold', $Configuration.Targeting.warningThreshold, 1, 1000),
            @('Remoting.defaultThrottleLimit', $Configuration.Remoting.defaultThrottleLimit, 1, 64),
            @('Remoting.maximumThrottleLimit', $Configuration.Remoting.maximumThrottleLimit, 1, 64),
            @('Remoting.defaultTimeoutSeconds', $Configuration.Remoting.defaultTimeoutSeconds, 1, 86400),
            @('Remoting.retryCount', $Configuration.Remoting.retryCount, 0, 5),
            @('ActiveDirectory.defaultResultLimit', $Configuration.ActiveDirectory.defaultResultLimit, 1, 500),
            @('ActiveDirectory.maximumResultLimit', $Configuration.ActiveDirectory.maximumResultLimit, 1, 500),
            @('ActiveDirectory.serverTimeLimitSeconds', $Configuration.ActiveDirectory.serverTimeLimitSeconds, 1, 300),
            @('ActiveDirectory.clientTimeoutSeconds', $Configuration.ActiveDirectory.clientTimeoutSeconds, 1, 300),
            @('DRA.restPort', $Configuration.DRA.restPort, 0, 65535),
            @('DRA.hostPort', $Configuration.DRA.hostPort, 0, 65535),
            @('DRA.timeoutSeconds', $Configuration.DRA.timeoutSeconds, 1, 300),
            @('Health.diskWarningFreePercent', $Configuration.Health.diskWarningFreePercent, 1, 99),
            @('Health.diskCriticalFreePercent', $Configuration.Health.diskCriticalFreePercent, 0, 98),
            @('Packages.deploymentThrottle', $Configuration.Packages.deploymentThrottle, 1, 64),
            @('Packages.batchSize', $Configuration.Packages.batchSize, 1, 1000),
            @('Packages.defaultTimeoutMinutes', $Configuration.Packages.defaultTimeoutMinutes, 1, 1440)
        )

        foreach ($check in $rangeChecks) {
            $value = 0
            if (-not [int]::TryParse([string]$check[1], [ref]$value) -or
                $value -lt [int]$check[2] -or $value -gt [int]$check[3]) {
                $errors.Add("$($check[0]) must be an integer from $($check[2]) through $($check[3]).")
            }
        }

        if ([int]$Configuration.Remoting.defaultThrottleLimit -gt [int]$Configuration.Remoting.maximumThrottleLimit) {
            $errors.Add('Remoting.defaultThrottleLimit cannot exceed Remoting.maximumThrottleLimit.')
        }
        if ([int]$Configuration.Targeting.warningThreshold -gt [int]$Configuration.Targeting.maximumTargets) {
            $errors.Add('Targeting.warningThreshold cannot exceed Targeting.maximumTargets.')
        }
        if ([int]$Configuration.ActiveDirectory.defaultResultLimit -gt [int]$Configuration.ActiveDirectory.maximumResultLimit) {
            $errors.Add('ActiveDirectory.defaultResultLimit cannot exceed ActiveDirectory.maximumResultLimit.')
        }
        if ([int]$Configuration.Health.diskCriticalFreePercent -ge [int]$Configuration.Health.diskWarningFreePercent) {
            $errors.Add('Health.diskCriticalFreePercent must be lower than Health.diskWarningFreePercent.')
        }

        $enumChecks = @(
            @('Paths.dataRootMode', [string]$Configuration.Paths.dataRootMode, @('DocumentsKnownFolder')),
            @('Identity.mappingMode', [string]$Configuration.Identity.mappingMode, @('NotConfigured')),
            @('ActiveDirectory.defaultProvider', [string]$Configuration.ActiveDirectory.defaultProvider, @('Auto', 'ActiveDirectoryModule', 'NativeLdap')),
            @('Logging.format', [string]$Configuration.Logging.format, @('JsonLines')),
            @('Inventory.defaultDetailLevel', [string]$Configuration.Inventory.defaultDetailLevel, @('Quick', 'Standard', 'Full')),
            @('Health.defaultCollectionLevel', [string]$Configuration.Health.defaultCollectionLevel, @('Quick', 'Standard', 'Diagnostic')),
            @('Packages.defaultCleanupPolicy', [string]$Configuration.Packages.defaultCleanupPolicy, @('RemoveAlways', 'RemoveOnSuccess', 'RetainOnFailure', 'RetainAlways', 'RetainForDays')),
            @('Reports.defaultFormat', [string]$Configuration.Reports.defaultFormat, @('Csv', 'Json', 'JsonLines', 'Text'))
        )
        foreach ($check in $enumChecks) {
            if ($check[2] -notcontains $check[1]) {
                $errors.Add("$($check[0]) has unsupported value '$($check[1])'.")
            }
        }

        $booleanChecks = @(
            @('Runtime.preferPowerShell7', $Configuration.Runtime.preferPowerShell7),
            @('Runtime.allowWindowsPowerShell51Fallback', $Configuration.Runtime.allowWindowsPowerShell51Fallback),
            @('Identity.allowDirectAdministrativeSession', $Configuration.Identity.allowDirectAdministrativeSession),
            @('Identity.requireVerifiedAssociationForPrivilegedActions', $Configuration.Identity.requireVerifiedAssociationForPrivilegedActions),
            @('Logging.diagnosticLogging', $Configuration.Logging.diagnosticLogging),
            @('Remoting.enableCimDcomFallback', $Configuration.Remoting.enableCimDcomFallback),
            @('Safety.confirmOncePerBatch', $Configuration.Safety.confirmOncePerBatch),
            @('Safety.requireTicket', $Configuration.Safety.requireTicket),
            @('Safety.requireReason', $Configuration.Safety.requireReason),
            @('Profiles.includeRoamingProfiles', $Configuration.Profiles.includeRoamingProfiles),
            @('Profiles.protectDisconnectedSessions', $Configuration.Profiles.protectDisconnectedSessions),
            @('DRA.enabled', $Configuration.DRA.enabled),
            @('DRA.allowInstallPrompt', $Configuration.DRA.allowInstallPrompt),
            @('DRA.allowGroupMove', $Configuration.DRA.allowGroupMove),
            @('ConfigMgr.enabled', $Configuration.ConfigMgr.enabled),
            @('Tanium.enabled', $Configuration.Tanium.enabled),
            @('Tanium.displayServerNames', $Configuration.Tanium.displayServerNames),
            @('Tools.allowLooseScripts', $Configuration.Tools.allowLooseScripts),
            @('Tools.followReparsePoints', $Configuration.Tools.followReparsePoints),
            @('Tools.cacheMetadata', $Configuration.Tools.cacheMetadata),
            @('RSAT.allowInstall', $Configuration.RSAT.allowInstall),
            @('Reports.includeTechnicalErrors', $Configuration.Reports.includeTechnicalErrors),
            @('Maintenance.removeExpiredDataAtStartup', $Configuration.Maintenance.removeExpiredDataAtStartup)
        )
        foreach ($check in $booleanChecks) {
            if ($check[1] -isnot [bool]) {
                $errors.Add("$($check[0]) must be a Boolean value.")
            }
        }

        $arrayChecks = @(
            @('Application.supportedWindowsReleases', $Configuration.Application.supportedWindowsReleases),
            @('Profiles.excludedFolderNames', $Configuration.Profiles.excludedFolderNames),
            @('Profiles.excludedSids', $Configuration.Profiles.excludedSids),
            @('Profiles.excludedAccounts', $Configuration.Profiles.excludedAccounts),
            @('Profiles.profileRoots', $Configuration.Profiles.profileRoots),
            @('ActiveDirectory.domainProfiles', $Configuration.ActiveDirectory.domainProfiles),
            @('DRA.requestTypes', $Configuration.DRA.requestTypes),
            @('Tools.repositories', $Configuration.Tools.repositories)
        )
        foreach ($check in $arrayChecks) {
            if ($null -eq $check[1] -or $check[1] -is [string] -or $check[1] -isnot [System.Collections.IEnumerable]) {
                $errors.Add("$($check[0]) must be an array.")
            }
        }

        $profileNames = @{}
        foreach ($profile in @($Configuration.ActiveDirectory.domainProfiles)) {
            if ($profile -isnot [System.Collections.IDictionary]) {
                $errors.Add('Each ActiveDirectory.domainProfiles entry must be an object.')
                continue
            }
            foreach ($requiredName in @('name', 'domain', 'searchBase', 'enabled')) {
                if (-not $profile.Contains($requiredName)) {
                    $errors.Add("Active Directory profile is missing required property '$requiredName'.")
                }
            }
            $profileName = [string]$profile.name
            if ([string]::IsNullOrWhiteSpace($profileName)) {
                $errors.Add('Active Directory profile name cannot be empty.')
            }
            elseif ($profileNames.ContainsKey($profileName.ToLowerInvariant())) {
                $errors.Add("Duplicate Active Directory profile name '$profileName'.")
            }
            else { $profileNames[$profileName.ToLowerInvariant()] = $true }
            if ([string]$profile.domain -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?$') {
                $errors.Add("Active Directory profile '$profileName' has an invalid domain name.")
            }
            if ([string]::IsNullOrWhiteSpace([string]$profile.searchBase) -or [string]$profile.searchBase -notmatch '(?i)(^|,)DC=') {
                $errors.Add("Active Directory profile '$profileName' must contain a distinguished-name search base.")
            }
            if ($profile.enabled -isnot [bool]) {
                $errors.Add("Active Directory profile '$profileName' enabled must be Boolean.")
            }
            if ($profile.Contains('preferredProvider') -and [string]$profile.preferredProvider -notin @('Auto','ActiveDirectoryModule','NativeLdap')) {
                $errors.Add("Active Directory profile '$profileName' has an unsupported preferredProvider.")
            }
        }
        $defaultProfile = [string]$Configuration.ActiveDirectory.defaultDomainProfile
        if (-not [string]::IsNullOrWhiteSpace($defaultProfile) -and -not $profileNames.ContainsKey($defaultProfile.ToLowerInvariant())) {
            $errors.Add("ActiveDirectory.defaultDomainProfile '$defaultProfile' does not match a configured profile.")
        }

        if (-not [string]::IsNullOrWhiteSpace([string]$Configuration.DRA.defaultDomain) -and
            [string]$Configuration.DRA.defaultDomain -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?$') {
            $errors.Add('DRA.defaultDomain must be empty or a valid DNS domain name.')
        }
        foreach ($draServerProperty in @('restServer', 'hostServer')) {
            $draServer = [string]$Configuration.DRA[$draServerProperty]
            if ($draServer.Length -gt 255 -or $draServer -match '[\/\s]') {
                $errors.Add("DRA.$draServerProperty must be empty or a host name or address without whitespace or path separators.")
            }
        }

        if ([string]::IsNullOrWhiteSpace([string]$Configuration.Identity.administrativeAccountSuffix)) {
            $errors.Add('Identity.administrativeAccountSuffix cannot be empty.')
        }
        if (-not [bool]$Configuration.Identity.requireVerifiedAssociationForPrivilegedActions) {
            $errors.Add('Identity.requireVerifiedAssociationForPrivilegedActions cannot be disabled.')
        }
        if ([string]::IsNullOrWhiteSpace([string]$Configuration.Paths.dataFolderName)) {
            $errors.Add('Paths.dataFolderName cannot be empty.')
        }
        if (@($Configuration.Application.supportedWindowsReleases).Count -eq 0) {
            $errors.Add('Application.supportedWindowsReleases must contain at least one release.')
        }
        if (@($Configuration.Profiles.profileRoots).Count -eq 0) {
            $errors.Add('Profiles.profileRoots must contain at least one absolute profile root.')
        }
        foreach ($profileRoot in @($Configuration.Profiles.profileRoots)) {
            if (-not [IO.Path]::IsPathRooted([string]$profileRoot)) {
                $errors.Add("Profiles.profileRoots contains a non-absolute path: $profileRoot")
            }
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        IsValid       = ($errors.Count -eq 0)
        Errors        = $errors.ToArray()
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ConfigurationValidation')
    return $result
}
