function Get-KNATTaniumEndpoint {
    <#
    .SYNOPSIS
        Looks up endpoints by computer name in cached Tanium data (Tanium Data Service).

    .DESCRIPTION
        Reads the endpoint record that Tanium Data Service (TDS) already holds. Endpoints are
        not asked anything, so the lookup adds no endpoint load.

        Matching, one name at a time and never in parallel:
        1. Exact name: filter {path: "name", op: "EQ", value: <name>}.
        2. Only when nothing matched and the name has no dot: short name, filter
           {path: "name", op: "STARTS_WITH", value: "<name>."}, because Tanium endpoint names
           are often fully qualified. MatchType says which rule matched.
        Names are sent as typed, only as GraphQL variables. Whether the server compares names
        case-insensitively is not documented and was not verified against a real Tanium server.

        Output: one KNAT.Tanium.Endpoint per matched record, plus one row per name that matched
        nothing (NotFound), failed (Failed), was not queried after a failure or after
        -MaximumResults records (NotQueried), or was stopped with Stop-KNATOperation
        (Cancelled). IP and MAC addresses are included. The primary user's e-mail address and
        the last logged-in user are included only with -IncludePrimaryUser.

        If the server has no data for some endpoint fields (a sensor not registered in TDS),
        KNAT repeats the request once with a minimal field set and lists the missing fields in
        UnavailableFields; that choice is kept for the rest of the call.

        A Tanium error for one name (for example a rejected token) records that name as Failed
        and every later name as NotQueried, writes one warning and stops; the command does not
        throw for it. Checks that run before any network activity throw: the Tanium API gate
        (KNAT_TANIUM_DISABLED), Tanium.api.serverUrl (KNAT_TANIUM_NOT_CONFIGURED), the names
        (KNAT_TANIUM_INVALID_NAME, KNAT_TANIUM_TOO_MANY_NAMES over Tanium.api.maximumLookupNames),
        the token and the client certificate.

        Records one read-only operation (Category Tanium) with one target result per name.
    .PARAMETER ComputerName
        One or more computer names (host name or FQDN). Blank entries and duplicates are ignored.
    .PARAMETER IncludePrimaryUser
        Adds PrimaryUserEmail and LastLoggedInUser. Off by default.
    .PARAMETER MaximumResults
        Most endpoint records returned for the whole call; defaults to Tanium.api.maximumResults.
    .PARAMETER ApiToken
        The Tanium API token (token-...) as a SecureString. When omitted, a token saved with
        Save-KNATTaniumApiToken is used if Tanium.api.allowTokenPersistence is true.
    .PARAMETER ClientCertificate
        The client certificate to present (SmartCard mode only). See Get-KNATTaniumClientCertificate.
    .PARAMETER TimeoutSeconds
        Timeout of each request; defaults to Tanium.api.requestTimeoutSeconds.
    .PARAMETER SecretRoot
        Folder of the saved token. Defaults to %LOCALAPPDATA%\KNAT\Secrets.
    .PARAMETER OperationRoot
        Folder of the operation records. Defaults to the KNAT Operations folder.
    .EXAMPLE
        $token = Read-Host -AsSecureString -Prompt 'Tanium API token'
        Get-KNATTaniumEndpoint -ComputerName 'PC1', 'PC2' -ApiToken $token
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Name')]
        [AllowEmptyString()]
        [string[]]$ComputerName,

        [switch]$IncludePrimaryUser,

        [ValidateRange(1, 5000)]
        [int]$MaximumResults = 500,

        [AllowNull()]
        [object]$Configuration,

        [AllowNull()]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate,

        [ValidateRange(5, 300)]
        [int]$TimeoutSeconds = 60,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$OperationRoot
    )

    begin {
        $collectedNames = New-Object System.Collections.Generic.List[string]
    }

    process {
        foreach ($entry in @($ComputerName)) {
            $collectedNames.Add([string]$entry)
        }
    }

    end {
        if ($null -eq $Configuration) {
            $Configuration = Get-KNATConfiguration
        }
        $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
        Assert-KNATTaniumApiGate -Settings $settings
        if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) {
            $TimeoutSeconds = [int]$settings.RequestTimeoutSeconds
        }
        if (-not $PSBoundParameters.ContainsKey('MaximumResults')) {
            $MaximumResults = [int]$settings.MaximumResults
        }
        $names = @(ConvertTo-KNATTaniumNameList -Name $collectedNames.ToArray() -Kind Computer `
                -Maximum $settings.MaximumLookupNames -LimitName 'Tanium.api.maximumLookupNames')
        $requestContext = New-KNATTaniumRequestContext -Settings $settings -ApiToken $ApiToken `
            -ClientCertificate $ClientCertificate -TimeoutSeconds $TimeoutSeconds -SecretRoot $SecretRoot
        $request = $requestContext.Request

        $functionName = 'Get-KNATTaniumEndpoint'
        $context = New-KNATTaniumOperationContext -FunctionName $functionName -Category 'Tanium' -TargetCount $names.Count `
            -OperationRoot $OperationRoot -Message 'Tanium endpoint lookup started.'
        $records = New-Object System.Collections.Generic.List[object]
        $warnings = New-Object System.Collections.Generic.List[string]
        $queryName = if ($IncludePrimaryUser) { 'KnatEndpointByNameWithUser' } else { 'KnatEndpointByName' }
        $unavailableFields = @()
        $remaining = $MaximumResults
        # Set once: 'NotQueried' after a Tanium error or when MaximumResults is reached, 'Cancelled'
        # after a Stop-KNATOperation request. Later names are recorded and never sent.
        $haltStatus = $null
        $haltReason = $null
        $newRow = @{
            OperationId        = $context.OperationId
            IncludePrimaryUser = $IncludePrimaryUser
            ServerHost         = $settings.ServerHost
        }
        try {
            foreach ($name in $names) {
                if ($null -eq $haltStatus -and (Test-KNATCancellationRequested -OperationId $context.OperationId -OperationRoot $context.OperationRoot)) {
                    $haltStatus = 'Cancelled'
                    $haltReason = 'Stop-KNATOperation requested a stop before this name was queried.'
                }
                if ($null -eq $haltStatus -and $remaining -le 0) {
                    $haltStatus = 'NotQueried'
                    $haltReason = "Not queried because MaximumResults ($MaximumResults) records were already returned."
                    $warnings.Add(("KNAT_TANIUM_TRUNCATED: MaximumResults ({0}) was reached; later names were not queried." -f $MaximumResults))
                }
                if ($null -ne $haltStatus) {
                    $row = ConvertTo-KNATTaniumEndpointRecord @newRow -InputName $name -Status $haltStatus -RetrievedAt ([datetimeoffset]::UtcNow) -ErrorMessage $haltReason
                    $records.Add($row)
                    $outcome = if ($haltStatus -eq 'Cancelled') { 'Cancelled' } else { 'Skipped' }
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $name -Status $haltStatus -Outcome $outcome `
                        -Data ([pscustomobject]@{ InputName = $name; Reason = $haltReason }) -CancellationRequested:($haltStatus -eq 'Cancelled')
                    continue
                }

                $stopwatch = [Diagnostics.Stopwatch]::StartNew()
                $match = $null
                $failure = $null
                try {
                    try {
                        $match = Find-KNATTaniumEndpointByName -Request $request -Name $name -QueryName $queryName -MaximumResults $remaining
                    }
                    catch {
                        if ([string]$_.FullyQualifiedErrorId -ne 'KNAT_TANIUM_FIELD_UNAVAILABLE' -or $queryName -eq 'KnatEndpointByNameMinimal') {
                            throw
                        }
                        # A sensor behind some endpoint fields is not registered in TDS on this
                        # server: use the minimal field set for this name and every later one.
                        $unavailableFields = @($_.Exception.Data['UnavailableFields'] | Where-Object { -not [string]::IsNullOrEmpty([string]$_) } | ForEach-Object { [string]$_ })
                        $queryName = 'KnatEndpointByNameMinimal'
                        $warnings.Add(("KNAT_TANIUM_FIELD_UNAVAILABLE: This Tanium server has no data for the endpoint field(s) {0}. KNAT returned the minimal field set (id, computer ID, name, first and last seen)." -f ($unavailableFields -join ', ')))
                        $match = Find-KNATTaniumEndpointByName -Request $request -Name $name -QueryName $queryName -MaximumResults $remaining
                    }
                }
                catch {
                    $code = [string]$_.FullyQualifiedErrorId
                    if ($code -notlike 'KNAT_TANIUM_*' -or $code -eq 'KNAT_TANIUM_QUERY_REFUSED') {
                        throw
                    }
                    $failure = $_
                }
                finally {
                    $stopwatch.Stop()
                }
                $retrievedAt = [datetimeoffset]::UtcNow

                if ($null -ne $failure) {
                    $message = [string]$failure.Exception.Message
                    $row = ConvertTo-KNATTaniumEndpointRecord @newRow -InputName $name -Status 'Failed' -RetrievedAt $retrievedAt `
                        -ErrorCode ([string]$failure.FullyQualifiedErrorId) -ErrorMessage $message
                    $records.Add($row)
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $name -Status 'Failed' -Outcome 'Failed' `
                        -Data $row -ErrorRecord $failure -DurationMs $stopwatch.ElapsedMilliseconds
                    $warnings.Add(("{0}: {1} Later names were not queried." -f $failure.FullyQualifiedErrorId, $message))
                    $haltStatus = 'NotQueried'
                    $haltReason = "Not queried because an earlier name failed with $($failure.FullyQualifiedErrorId)."
                    continue
                }

                foreach ($warning in @($match.Warnings)) {
                    $warnings.Add([string]$warning)
                }
                $items = @($match.Items)
                if ($items.Count -eq 0) {
                    $notFound = New-KNATTaniumFailure -Code 'KNAT_TANIUM_ENDPOINT_NOT_FOUND' -Category 'NotFound' -Target $name `
                        -Message ("Tanium has no endpoint named '{0}'{1}." -f $name, $(if ($name.IndexOf('.') -lt 0) { " or '$name.*'" } else { '' }))
                    $row = ConvertTo-KNATTaniumEndpointRecord @newRow -InputName $name -Status 'NotFound' -RetrievedAt $retrievedAt -UnavailableFields $unavailableFields
                    $records.Add($row)
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $name -Status 'NotFound' -Outcome 'Failed' `
                        -Data $row -ErrorRecord $notFound -DurationMs $stopwatch.ElapsedMilliseconds
                    continue
                }

                $found = @(
                    foreach ($node in $items) {
                        ConvertTo-KNATTaniumEndpointRecord @newRow -InputName $name -Status 'Found' -Node $node -MatchType $match.MatchType `
                            -UnavailableFields $unavailableFields -RetrievedAt $retrievedAt
                    }
                )
                foreach ($row in $found) {
                    $records.Add($row)
                }
                $remaining -= $found.Count
                if ($match.Truncated) {
                    $warnings.Add(("KNAT_TANIUM_TRUNCATED: '{0}' matched more endpoints than MaximumResults ({1}) allows; the result is incomplete." -f $name, $MaximumResults))
                }
                $targetStatus = if (@($match.Warnings).Count -gt 0 -or $match.Truncated -or $unavailableFields.Count -gt 0) { 'SucceededWithWarnings' } else { 'Succeeded' }
                $null = Add-KNATTaniumTargetResult -Context $context -Target $name -Status $targetStatus -Outcome 'Succeeded' `
                    -Data ([pscustomobject]@{ InputName = $name; MatchType = $match.MatchType; Truncated = [bool]$match.Truncated; Requests = $match.Requests; Endpoints = $found }) `
                    -DurationMs $stopwatch.ElapsedMilliseconds
            }

            $finalStatus = if ($haltStatus -eq 'Cancelled') { 'Cancelled' } elseif ($context.FailedCount -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
            $finalMessage = if ($finalStatus -eq 'Cancelled') { 'Tanium endpoint lookup stopped after a cancellation request.' } else { 'Tanium endpoint lookup completed.' }
            Complete-KNATTaniumOperation -Context $context -Status $finalStatus -Message $finalMessage
        }
        finally {
            if (-not $context.Finalized) {
                # Ctrl+C, a GUI Cancel or an unexpected error ended the lookup early.
                Complete-KNATTaniumOperation -Context $context -Status Interrupted -BestEffort `
                    -Message 'Tanium endpoint lookup was interrupted before completion.'
            }
        }

        $seenWarnings = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
        foreach ($warning in $warnings) {
            if ($seenWarnings.Add($warning)) {
                Write-Warning $warning
            }
        }
        return $records.ToArray()
    }
}
