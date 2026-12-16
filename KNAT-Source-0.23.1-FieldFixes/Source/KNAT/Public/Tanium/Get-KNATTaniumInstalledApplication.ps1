function Get-KNATTaniumInstalledApplication {
    <#
    .SYNOPSIS
        Lists the installed applications of one computer from cached Tanium data (TDS).

    .DESCRIPTION
        Reads the Installed Applications data that Tanium Data Service already holds for one
        endpoint. Endpoints are not asked anything. KNAT never requests silent uninstall strings.

        The computer is matched as in Get-KNATTaniumEndpoint (exact name, then "<name>." for a
        name without a dot), asking for at most two endpoints:
        - none: the operation is recorded and KNAT_TANIUM_ENDPOINT_NOT_FOUND is thrown;
        - two: the operation is recorded and KNAT_TANIUM_AMBIGUOUS_NAME is thrown, naming both
          endpoints (there may be more). Use the fully qualified name.

        -NameFilter asks Tanium to return only applications whose name contains the text
        (installedApplications field filter with op CONTAINS). A Tanium field filter also removes
        endpoints that have no matching application, so with -NameFilter KNAT first finds the
        endpoint with a minimal query and then asks for its applications by its exact Tanium
        name; no endpoint in that answer means no matching application. If this Gateway refuses
        the field filter, KNAT asks for every application of the endpoint, filters by name on
        this computer (case-insensitive) and writes a warning. Whether Gateway accepts CONTAINS
        in this field filter was not verified against a real Tanium server.

        The list is sorted by Name, then Version, and cut to -MaximumResults rows with a warning.
        Records one read-only operation (Category Tanium) with the computer as its target.
    .PARAMETER ComputerName
        The computer name (host name or FQDN).
    .PARAMETER NameFilter
        Only applications whose name contains this text (1-128 characters).
    .PARAMETER MaximumResults
        Most applications returned; defaults to Tanium.api.maximumResults.
    .PARAMETER ApiToken
        The Tanium API token (token-...) as a SecureString. When omitted, a token saved with
        Save-KNATTaniumApiToken is used if Tanium.api.allowTokenPersistence is true.
    .PARAMETER ClientCertificate
        The client certificate to present (SmartCard mode only).
    .PARAMETER TimeoutSeconds
        Timeout of each request; defaults to Tanium.api.requestTimeoutSeconds.
    .PARAMETER SecretRoot
        Folder of the saved token. Defaults to %LOCALAPPDATA%\KNAT\Secrets.
    .PARAMETER OperationRoot
        Folder of the operation records. Defaults to the KNAT Operations folder.
    .EXAMPLE
        Get-KNATTaniumInstalledApplication -ComputerName 'PC1' -NameFilter 'Adobe' -ApiToken $token
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('Name')]
        [AllowEmptyString()]
        [string]$ComputerName,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$NameFilter,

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
    $name = @(ConvertTo-KNATTaniumNameList -Name @($ComputerName) -Kind Computer -Maximum 1 -LimitName 'one computer per call')[0]
    $filterText = $null
    if ($PSBoundParameters.ContainsKey('NameFilter') -and $null -ne $NameFilter) {
        $filterText = $NameFilter.Trim()
        if ($filterText.Length -lt 1 -or $filterText.Length -gt 128 -or $filterText -match '\p{Cc}') {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_INVALID_NAME' -Category 'Validation' `
                    -Message 'NameFilter must be 1 to 128 characters without control characters.')
        }
    }
    $requestContext = New-KNATTaniumRequestContext -Settings $settings -ApiToken $ApiToken `
        -ClientCertificate $ClientCertificate -TimeoutSeconds $TimeoutSeconds -SecretRoot $SecretRoot
    $request = $requestContext.Request

    $context = New-KNATTaniumOperationContext -FunctionName 'Get-KNATTaniumInstalledApplication' -Category 'Tanium' -TargetCount 1 `
        -OperationRoot $OperationRoot -Message 'Tanium installed-application lookup started.'
    $warnings = New-Object System.Collections.Generic.List[string]
    $records = @()
    $pendingFailure = $null
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $failure = $null
        try {
            # Without a filter one request finds the endpoint and returns its applications. With
            # a filter the endpoint is found first, because a field filter also drops endpoints
            # that have no matching application.
            $resolveQuery = if ($null -eq $filterText) { 'KnatInstalledApplications' } else { 'KnatEndpointByNameMinimal' }
            $match = Find-KNATTaniumEndpointByName -Request $request -Name $name -QueryName $resolveQuery -MaximumResults 2
            foreach ($warning in @($match.Warnings)) {
                $warnings.Add([string]$warning)
            }
            $items = @($match.Items)
            if ($items.Count -eq 0) {
                $pendingFailure = New-KNATTaniumFailure -Code 'KNAT_TANIUM_ENDPOINT_NOT_FOUND' -Category 'NotFound' -Target $name `
                    -Message ("Tanium has no endpoint named '{0}'{1}." -f $name, $(if ($name.IndexOf('.') -lt 0) { " or '$name.*'" } else { '' }))
                $null = Add-KNATTaniumTargetResult -Context $context -Target $name -Status 'NotFound' -Outcome 'Failed' `
                    -Data ([pscustomobject]@{ ComputerName = $name; NameFilter = $filterText }) -ErrorRecord $pendingFailure -DurationMs $stopwatch.ElapsedMilliseconds
            }
            elseif ($items.Count -gt 1) {
                $candidateNames = @($items | ForEach-Object { [string](Get-KNATTaniumJsonValue -InputObject $_ -Path 'name') })
                $pendingFailure = New-KNATTaniumFailure -Code 'KNAT_TANIUM_AMBIGUOUS_NAME' -Category 'Conflict' -Target $name `
                    -Message ("'{0}' matches more than one Tanium endpoint: {1}, and possibly more. Use the fully qualified name." -f $name, ($candidateNames -join ', '))
                $null = Add-KNATTaniumTargetResult -Context $context -Target $name -Status 'Ambiguous' -Outcome 'Failed' `
                    -Data ([pscustomobject]@{ ComputerName = $name; NameFilter = $filterText; Candidates = $candidateNames }) `
                    -ErrorRecord $pendingFailure -DurationMs $stopwatch.ElapsedMilliseconds
            }
            else {
                $endpoint = $items[0]
                $taniumName = [string](Get-KNATTaniumJsonValue -InputObject $endpoint -Path 'name')
                $taniumId = Get-KNATTaniumJsonValue -InputObject $endpoint -Path 'id'
                $taniumId = if ($null -eq $taniumId) { $null } else { [string]$taniumId }
                $serverSideFilter = $null
                $applications = @()
                if ($null -eq $filterText) {
                    $applications = @(Get-KNATTaniumJsonValue -InputObject $endpoint -Path 'installedApplications')
                }
                else {
                    $exactFilter = [ordered]@{ path = 'name'; op = 'EQ'; value = $taniumName }
                    try {
                        $response = Invoke-KNATTaniumGraphQL @request -QueryName 'KnatInstalledApplicationsFiltered' `
                            -Variables ([ordered]@{ first = 2; filter = $exactFilter; applicationName = $filterText })
                        $serverSideFilter = $true
                    }
                    catch {
                        $graphQLCode = [string]$_.Exception.Data['GraphQLCode']
                        $refused = ([string]$_.FullyQualifiedErrorId -eq 'KNAT_TANIUM_SCHEMA_MISMATCH') -or
                            ($graphQLCode -in @('validation_invalid_field_filter', 'validation_invalid_use'))
                        if (-not $refused) {
                            throw
                        }
                        $warnings.Add(("KNAT_TANIUM_CLIENT_FILTER: This Tanium Gateway refused the application name filter ({0}). KNAT read every application of the endpoint and filtered by name on this computer." -f $_.Exception.Message))
                        $response = Invoke-KNATTaniumGraphQL @request -QueryName 'KnatInstalledApplications' `
                            -Variables ([ordered]@{ first = 2; filter = $exactFilter })
                        $serverSideFilter = $false
                    }
                    foreach ($warning in @($response.Warnings)) {
                        $warnings.Add([string]$warning)
                    }
                    # No endpoint in the filtered answer means no application matched.
                    $node = $null
                    foreach ($edge in @(Get-KNATTaniumJsonValue -InputObject $response.Data -Path 'endpoints.edges')) {
                        $candidate = Get-KNATTaniumJsonValue -InputObject $edge -Path 'node'
                        if ($null -ne $candidate) {
                            $node = $candidate
                            break
                        }
                    }
                    $applications = @(Get-KNATTaniumJsonValue -InputObject $node -Path 'installedApplications')
                    if (-not $serverSideFilter) {
                        $applications = @(
                            foreach ($application in $applications) {
                                $applicationName = Get-KNATTaniumJsonValue -InputObject $application -Path 'name'
                                if ($null -ne $applicationName -and ([string]$applicationName).IndexOf($filterText, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                                    $application
                                }
                            }
                        )
                    }
                }

                $retrievedAt = [datetimeoffset]::UtcNow
                $all = @(ConvertTo-KNATTaniumInstalledApplicationRecord -Application $applications -OperationId $context.OperationId `
                        -ComputerName $taniumName -TaniumId $taniumId -ServerHost $settings.ServerHost -RetrievedAt $retrievedAt |
                        Sort-Object -Property @{ Expression = { [string]$_.Name } }, @{ Expression = { [string]$_.Version } })
                $truncated = $all.Count -gt $MaximumResults
                $records = if ($truncated) { @($all[0..($MaximumResults - 1)]) } else { $all }
                if ($truncated) {
                    $warnings.Add(("KNAT_TANIUM_TRUNCATED: '{0}' has {1} matching applications; KNAT returned the first {2} (MaximumResults)." -f $taniumName, $all.Count, $MaximumResults))
                }
                $targetStatus = if ($warnings.Count -gt 0) { 'SucceededWithWarnings' } else { 'Succeeded' }
                $null = Add-KNATTaniumTargetResult -Context $context -Target $name -Status $targetStatus -Outcome 'Succeeded' `
                    -DurationMs $stopwatch.ElapsedMilliseconds -Data ([pscustomobject]@{
                        ComputerName     = $taniumName
                        TaniumId         = $taniumId
                        MatchType        = $match.MatchType
                        NameFilter       = $filterText
                        ServerSideFilter = $serverSideFilter
                        ApplicationCount = $all.Count
                        ReturnedCount    = @($records).Count
                        Truncated        = [bool]$truncated
                        Applications     = @($records)
                    })
            }
        }
        catch {
            $code = [string]$_.FullyQualifiedErrorId
            if ($code -notlike 'KNAT_TANIUM_*' -or $code -eq 'KNAT_TANIUM_QUERY_REFUSED') {
                throw
            }
            $failure = $_
        }

        if ($null -ne $failure) {
            $null = Add-KNATTaniumTargetResult -Context $context -Target $name -Status 'Failed' -Outcome 'Failed' `
                -Data ([pscustomobject]@{ ComputerName = $name; NameFilter = $filterText }) -ErrorRecord $failure -DurationMs $stopwatch.ElapsedMilliseconds
            $pendingFailure = $failure
        }
        $finalStatus = if ($context.FailedCount -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
        Complete-KNATTaniumOperation -Context $context -Status $finalStatus -Message 'Tanium installed-application lookup completed.'
    }
    finally {
        $stopwatch.Stop()
        if (-not $context.Finalized) {
            Complete-KNATTaniumOperation -Context $context -Status Interrupted -BestEffort `
                -Message 'Tanium installed-application lookup was interrupted before completion.'
        }
    }

    foreach ($warning in $warnings) {
        Write-Warning $warning
    }
    if ($null -ne $pendingFailure) {
        # Not found, ambiguous and Tanium errors are thrown after the records are written.
        throw $pendingFailure
    }
    return $records
}
