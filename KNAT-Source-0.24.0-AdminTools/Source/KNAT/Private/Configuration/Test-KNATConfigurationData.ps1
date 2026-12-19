function Test-KNATConfigurationData {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Configuration
    )

    $errors = New-Object System.Collections.Generic.List[string]
    # Warnings do not make the configuration invalid; they point out settings that are ignored.
    $warnings = New-Object System.Collections.Generic.List[string]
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
        # Tanium Gateway API (0.22.0). The two nested sections are checked first; when either is
        # not an object, every other Tanium.api check is skipped, so no check reads a key of a
        # missing or non-object value.
        $taniumApi = $Configuration['Tanium']['api']
        $taniumLiveQuestion = $null
        $taniumApiChecked = $false
        if ($taniumApi -isnot [System.Collections.IDictionary]) {
            $errors.Add("Configuration section 'Tanium.api' must be an object.")
        }
        else {
            $taniumLiveQuestion = $taniumApi['liveQuestion']
            if ($taniumLiveQuestion -isnot [System.Collections.IDictionary]) {
                $errors.Add("Configuration section 'Tanium.api.liveQuestion' must be an object.")
            }
            else {
                $taniumApiChecked = $true
            }
        }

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
        if ($taniumApiChecked) {
            # liveQuestion.maximumTargets cannot be raised above 25 by configuration.
            $rangeChecks += @(
                @('Tanium.api.requestTimeoutSeconds', $taniumApi['requestTimeoutSeconds'], 5, 300),
                @('Tanium.api.pageSize', $taniumApi['pageSize'], 1, 500),
                @('Tanium.api.maximumResults', $taniumApi['maximumResults'], 1, 5000),
                @('Tanium.api.maximumLookupNames', $taniumApi['maximumLookupNames'], 1, 100),
                @('Tanium.api.maximumMembershipGroups', $taniumApi['maximumMembershipGroups'], 1, 500),
                @('Tanium.api.busyRetryCount', $taniumApi['busyRetryCount'], 0, 2),
                @('Tanium.api.busyRetryDelaySeconds', $taniumApi['busyRetryDelaySeconds'], 10, 120),
                @('Tanium.api.tokenExpiryWarningDays', $taniumApi['tokenExpiryWarningDays'], 0, 30),
                @('Tanium.api.liveQuestion.maximumTargets', $taniumLiveQuestion['maximumTargets'], 1, 25),
                @('Tanium.api.liveQuestion.stableWaitSeconds', $taniumLiveQuestion['stableWaitSeconds'], 1, 120),
                @('Tanium.api.liveQuestion.maximumWaitSeconds', $taniumLiveQuestion['maximumWaitSeconds'], 10, 600),
                @('Tanium.api.liveQuestion.pollIntervalSeconds', $taniumLiveQuestion['pollIntervalSeconds'], 2, 60)
            )
        }

        # Each value is parsed once. Only values that passed are compared with each other below,
        # so a bad value gives its own message instead of a conversion exception. An array or an
        # object is never an integer, even when it holds one number.
        $integers = @{}
        foreach ($check in $rangeChecks) {
            $rawValue = $check[1]
            $isScalar = ($null -ne $rawValue) -and
                (($rawValue -is [string]) -or ($rawValue -isnot [System.Collections.IEnumerable]))
            $value = 0
            if ($isScalar -and [int]::TryParse([string]$rawValue, [ref]$value) -and
                $value -ge [int]$check[2] -and $value -le [int]$check[3]) {
                $integers[$check[0]] = $value
            }
            else {
                $errors.Add("$($check[0]) must be an integer from $($check[2]) through $($check[3]).")
            }
        }

        $comparisonChecks = @(
            @('Remoting.defaultThrottleLimit', 'Remoting.maximumThrottleLimit', $false, 'Remoting.defaultThrottleLimit cannot exceed Remoting.maximumThrottleLimit.'),
            @('Targeting.warningThreshold', 'Targeting.maximumTargets', $false, 'Targeting.warningThreshold cannot exceed Targeting.maximumTargets.'),
            @('ActiveDirectory.defaultResultLimit', 'ActiveDirectory.maximumResultLimit', $false, 'ActiveDirectory.defaultResultLimit cannot exceed ActiveDirectory.maximumResultLimit.'),
            @('Health.diskCriticalFreePercent', 'Health.diskWarningFreePercent', $true, 'Health.diskCriticalFreePercent must be lower than Health.diskWarningFreePercent.'),
            @('Tanium.api.pageSize', 'Tanium.api.maximumResults', $false, 'Tanium.api.pageSize cannot exceed Tanium.api.maximumResults.'),
            @('Tanium.api.liveQuestion.stableWaitSeconds', 'Tanium.api.liveQuestion.maximumWaitSeconds', $true, 'Tanium.api.liveQuestion.stableWaitSeconds must be lower than Tanium.api.liveQuestion.maximumWaitSeconds.'),
            @('Tanium.api.liveQuestion.pollIntervalSeconds', 'Tanium.api.liveQuestion.maximumWaitSeconds', $true, 'Tanium.api.liveQuestion.pollIntervalSeconds must be lower than Tanium.api.liveQuestion.maximumWaitSeconds.')
        )
        foreach ($comparison in $comparisonChecks) {
            if (-not $integers.ContainsKey($comparison[0]) -or -not $integers.ContainsKey($comparison[1])) {
                continue
            }
            $lowerValue = $integers[$comparison[0]]
            $upperValue = $integers[$comparison[1]]
            if ($lowerValue -gt $upperValue -or ($comparison[2] -and $lowerValue -eq $upperValue)) {
                $errors.Add($comparison[3])
            }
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
        if ($taniumApiChecked) {
            $enumChecks += ,@('Tanium.api.clientCertificateMode', [string]$taniumApi['clientCertificateMode'], @('None', 'SmartCard'))
        }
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
        if ($taniumApiChecked) {
            $booleanChecks += @(
                @('Tanium.api.enabled', $taniumApi['enabled']),
                @('Tanium.api.allowTokenPersistence', $taniumApi['allowTokenPersistence']),
                @('Tanium.api.allowLiveQuestions', $taniumApi['allowLiveQuestions'])
            )
        }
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
            # A string or an object is enumerable but is not a list. One profile object given for
            # domainProfiles is still accepted, as before, and is checked below as a one-entry list.
            $isList = $check[1] -is [System.Collections.IList]
            if ($check[0] -eq 'ActiveDirectory.domainProfiles' -and $check[1] -is [System.Collections.IDictionary]) {
                $isList = $true
            }
            if (-not $isList) {
                $errors.Add("$($check[0]) must be an array.")
            }
        }

        # 'server' and 'preferredProvider' are optional: an empty or missing server means the
        # domain, and an empty or missing preferredProvider means ActiveDirectory.defaultProvider.
        # Keys are read with the indexer, which returns $null for a missing key, because dot
        # access throws under strict mode. Unknown keys are reported as warnings only, so profile
        # files that were accepted before stay valid.
        $knownProfileKeys = @('name', 'domain', 'server', 'searchBase', 'enabled', 'preferredProvider')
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
            $profileName = [string]$profile['name']
            if ($profile.Contains('name')) {
                if ([string]::IsNullOrWhiteSpace($profileName)) {
                    $errors.Add('Active Directory profile name cannot be empty.')
                }
                elseif ($profileNames.ContainsKey($profileName.ToLowerInvariant())) {
                    $errors.Add("Duplicate Active Directory profile name '$profileName'.")
                }
                else { $profileNames[$profileName.ToLowerInvariant()] = $true }
            }
            if ($profile.Contains('domain') -and
                [string]$profile['domain'] -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?$') {
                $errors.Add("Active Directory profile '$profileName' has an invalid domain name.")
            }
            if ($profile.Contains('searchBase') -and
                ([string]::IsNullOrWhiteSpace([string]$profile['searchBase']) -or [string]$profile['searchBase'] -notmatch '(?i)(^|,)DC=')) {
                $errors.Add("Active Directory profile '$profileName' must contain a distinguished-name search base.")
            }
            if ($profile.Contains('enabled') -and $profile['enabled'] -isnot [bool]) {
                $errors.Add("Active Directory profile '$profileName' enabled must be Boolean.")
            }
            $preferredProvider = [string]$profile['preferredProvider']
            if (-not [string]::IsNullOrWhiteSpace($preferredProvider) -and
                $preferredProvider -notin @('Auto', 'ActiveDirectoryModule', 'NativeLdap')) {
                $errors.Add("Active Directory profile '$profileName' has an unsupported preferredProvider.")
            }
            $profileServer = [string]$profile['server']
            if ($profileServer.Length -gt 255 -or $profileServer -match '[\\/\s]') {
                $warnings.Add("Active Directory profile '$profileName' server should be empty or a host name or address without whitespace or path separators.")
            }
            foreach ($profileKey in @($profile.Keys)) {
                if ($knownProfileKeys -notcontains [string]$profileKey) {
                    $warnings.Add("Active Directory profile '$profileName' has unknown property '$profileKey', which is ignored. Check its spelling.")
                }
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

        if ($taniumApiChecked) {
            # An empty serverUrl is valid configuration; the Tanium commands then report
            # KNAT_TANIUM_NOT_CONFIGURED, as the DRA commands allow an empty restServer.
            $serverUrlProblem = Test-KNATTaniumServerUrl -Value $taniumApi['serverUrl']
            if ($null -ne $serverUrlProblem) {
                $errors.Add($serverUrlProblem)
            }

            $thumbprint = $taniumApi['clientCertificateThumbprint']
            if ($null -ne $thumbprint -and $thumbprint -isnot [string]) {
                $errors.Add('Tanium.api.clientCertificateThumbprint must be a text value.')
            }
            elseif (-not [string]::IsNullOrEmpty([string]$thumbprint) -and [string]$thumbprint -notmatch '^[0-9A-Fa-f]{40}$') {
                $errors.Add('Tanium.api.clientCertificateThumbprint must be empty or a certificate thumbprint. Paste the 40 hexadecimal characters without spaces.')
            }
            elseif (-not [string]::IsNullOrEmpty([string]$thumbprint) -and [string]$taniumApi['clientCertificateMode'] -eq 'None') {
                $warnings.Add('Tanium.api.clientCertificateThumbprint is ignored because Tanium.api.clientCertificateMode is None.')
            }

            $sensorAllowList = $taniumLiveQuestion['sensorAllowList']
            if ($sensorAllowList -isnot [System.Collections.IList]) {
                $errors.Add('Tanium.api.liveQuestion.sensorAllowList must be an array.')
            }
            else {
                if ($sensorAllowList.Count -gt 50) {
                    $errors.Add('Tanium.api.liveQuestion.sensorAllowList can contain at most 50 sensor names.')
                }
                $sensorNames = @{}
                foreach ($sensorName in $sensorAllowList) {
                    if ($sensorName -isnot [string] -or $sensorName.Length -lt 1 -or $sensorName.Length -gt 128 -or
                        $sensorName -match '[\x00-\x1F\x7F]') {
                        $errors.Add('Each Tanium.api.liveQuestion.sensorAllowList entry must be a sensor name of 1 through 128 characters without control characters.')
                        continue
                    }
                    $sensorKey = $sensorName.ToLowerInvariant()
                    if ($sensorNames.ContainsKey($sensorKey)) {
                        $errors.Add("Tanium.api.liveQuestion.sensorAllowList contains '$sensorName' more than once.")
                    }
                    else {
                        $sensorNames[$sensorKey] = $true
                    }
                }
                $allowLiveQuestions = $taniumApi['allowLiveQuestions']
                if ($allowLiveQuestions -is [bool] -and $allowLiveQuestions -and $sensorAllowList.Count -eq 0) {
                    $warnings.Add('Tanium.api.allowLiveQuestions is true, but Tanium.api.liveQuestion.sensorAllowList is empty, so no live question can be asked.')
                }
            }
        }

        # A list, an object, or a number here would be read as text, and a list becomes one
        # space-separated string.
        foreach ($textCheck in @(
                @('Identity.administrativeAccountSuffix', $Configuration.Identity.administrativeAccountSuffix),
                @('Paths.dataFolderName', $Configuration.Paths.dataFolderName)
            )) {
            if ($null -ne $textCheck[1] -and $textCheck[1] -isnot [string]) {
                $errors.Add("$($textCheck[0]) must be a text value.")
            }
            elseif ([string]::IsNullOrWhiteSpace([string]$textCheck[1])) {
                $errors.Add("$($textCheck[0]) cannot be empty.")
            }
        }
        # Administrative account suffixes (0.23.0). A hand-built configuration may omit the list;
        # a configuration loaded from files always has it, because the shipped defaults do.
        if ($Configuration.Identity.Contains('administrativeAccountSuffixes')) {
            $suffixList = $Configuration.Identity['administrativeAccountSuffixes']
            if ($suffixList -is [string] -or $suffixList -isnot [System.Collections.IList]) {
                $errors.Add('Identity.administrativeAccountSuffixes must be an array.')
            }
            else {
                if ($suffixList.Count -lt 1 -or $suffixList.Count -gt 8) {
                    $errors.Add('Identity.administrativeAccountSuffixes must contain 1 through 8 suffixes.')
                }
                $suffixNames = @{}
                foreach ($suffixEntry in $suffixList) {
                    if ($suffixEntry -isnot [string] -or $suffixEntry.Length -lt 2 -or $suffixEntry.Length -gt 32 -or
                        -not $suffixEntry.StartsWith('.', [StringComparison]::Ordinal) -or $suffixEntry -match '\s') {
                        $errors.Add('Each Identity.administrativeAccountSuffixes entry must be text of 2 through 32 characters that starts with a dot and contains no whitespace.')
                        continue
                    }
                    $suffixKey = $suffixEntry.ToLowerInvariant()
                    if ($suffixNames.ContainsKey($suffixKey)) {
                        $errors.Add("Identity.administrativeAccountSuffixes contains '$suffixEntry' more than once.")
                    }
                    else {
                        $suffixNames[$suffixKey] = $true
                    }
                }
            }
        }
        if (-not [bool]$Configuration.Identity.requireVerifiedAssociationForPrivilegedActions) {
            $errors.Add('Identity.requireVerifiedAssociationForPrivilegedActions cannot be disabled.')
        }
        if (@($Configuration.Application.supportedWindowsReleases).Count -eq 0) {
            $errors.Add('Application.supportedWindowsReleases must contain at least one release.')
        }
        if (@($Configuration.Profiles.profileRoots).Count -eq 0) {
            $errors.Add('Profiles.profileRoots must contain at least one absolute profile root.')
        }
        foreach ($profileRoot in @($Configuration.Profiles.profileRoots)) {
            $profileRootText = [string]$profileRoot
            # No Windows path can contain these characters. Windows PowerShell 5.1 (.NET Framework)
            # throws on them in IsPathRooted and PowerShell 7 does not, so both reject them here.
            if ($profileRootText -match '["<>|\x00-\x1F]') {
                $errors.Add("Profiles.profileRoots contains a path with characters that are not allowed in a Windows path: $profileRootText")
                continue
            }
            $isRooted = $false
            try {
                $isRooted = [IO.Path]::IsPathRooted($profileRootText)
            }
            catch {
                $isRooted = $false
            }
            if (-not $isRooted) {
                $errors.Add("Profiles.profileRoots contains a non-absolute path: $profileRoot")
            }
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        IsValid       = ($errors.Count -eq 0)
        Errors        = $errors.ToArray()
        Warnings      = $warnings.ToArray()
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ConfigurationValidation')
    return $result
}
