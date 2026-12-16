function Get-KNATTaniumComputerGroup {
    <#
    .SYNOPSIS
        Lists Tanium computer groups, or shows which groups one computer is in.

    .DESCRIPTION
        List (default parameter set):
        - Without -Name: every computer group, page by page, up to -MaximumResults.
        - -Name with -NameMatch Exact: the group with that name (computerGroup(ref: {name})). When
          Tanium has no such group (a null answer or a validation_exists error) there is no
          output and a warning.
        - -Name with -NameMatch Contains: the group list read up to -MaximumResults and filtered on
          this computer (case-insensitive). KNAT does not use Gateway's experimental group name
          filter. If more groups existed than were read, a warning says the search is incomplete.
        KNAT never requests the group filter expression.

        Membership (-ComputerName): Gateway has no endpoint field that lists an endpoint's
        groups, so KNAT tests each group with the documented memberOf filter:
        1. The computer is matched as in Get-KNATTaniumEndpoint (exact name, then "<name>." for
           a name without a dot), asking for at most two endpoints. None throws
           KNAT_TANIUM_ENDPOINT_NOT_FOUND, two throw KNAT_TANIUM_AMBIGUOUS_NAME (after the
           operation is recorded).
        2. The groups to test are -GroupName, or else the first Tanium.api.maximumMembershipGroups
           groups of the group list (a warning says when there are more).
        3. One request per group, sequentially: endpoints(filter: {filters: [{path: "name",
           value: <Tanium name>}, {memberOf: {name: <group>}}]}). A returned endpoint means the
           computer is a member. With the default limit this is up to about 103 requests.
           Stop-KNATOperation is checked between requests.
        Whether memberOf evaluated on cached TDS data matches the membership the Tanium Console
        shows for every group type was not verified against a real Tanium server. On a Tanium
        error, the groups already tested are returned and a warning names the error.

        Records one read-only operation (Category Tanium): target ComputerGroups for a listing,
        the computer name for membership.
    .PARAMETER Name
        A group name to find (1-256 characters).
    .PARAMETER NameMatch
        Exact (default) or Contains.
    .PARAMETER MaximumResults
        Most groups returned or read; defaults to Tanium.api.maximumResults.
    .PARAMETER ComputerName
        The computer whose group membership is tested.
    .PARAMETER GroupName
        Test only these groups (at most Tanium.api.maximumMembershipGroups).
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
        Get-KNATTaniumComputerGroup -Name 'All Windows' -ApiToken $token
    .EXAMPLE
        Get-KNATTaniumComputerGroup -ComputerName 'PC1' -ApiToken $token
    #>
    [CmdletBinding(DefaultParameterSetName = 'List')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ParameterSetName = 'List', Position = 0)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Name,

        [Parameter(ParameterSetName = 'List')]
        [ValidateSet('Exact', 'Contains')]
        [string]$NameMatch = 'Exact',

        [Parameter(ParameterSetName = 'List')]
        [ValidateRange(1, 5000)]
        [int]$MaximumResults = 500,

        [Parameter(Mandatory, ParameterSetName = 'Membership')]
        [AllowEmptyString()]
        [string]$ComputerName,

        [Parameter(ParameterSetName = 'Membership')]
        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$GroupName,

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

    $membership = $PSCmdlet.ParameterSetName -eq 'Membership'
    $groupFilter = $null
    $computer = $null
    $groupsToTest = @()
    if ($membership) {
        $computer = @(ConvertTo-KNATTaniumNameList -Name @($ComputerName) -Kind Computer -Maximum 1 -LimitName 'one computer per call')[0]
        if ($PSBoundParameters.ContainsKey('GroupName') -and $null -ne $GroupName) {
            $groupsToTest = @(ConvertTo-KNATTaniumNameList -Name $GroupName -Kind Group -Maximum $settings.MaximumMembershipGroups `
                    -LimitName 'Tanium.api.maximumMembershipGroups')
        }
    }
    elseif ($PSBoundParameters.ContainsKey('Name') -and $null -ne $Name) {
        $groupFilter = @(ConvertTo-KNATTaniumNameList -Name @($Name) -Kind Group -Maximum 1 -LimitName 'one group name per call')[0]
    }
    $requestContext = New-KNATTaniumRequestContext -Settings $settings -ApiToken $ApiToken `
        -ClientCertificate $ClientCertificate -TimeoutSeconds $TimeoutSeconds -SecretRoot $SecretRoot
    $request = $requestContext.Request

    $target = if ($membership) { $computer } else { 'ComputerGroups' }
    $startMessage = if ($membership) { 'Tanium computer-group membership check started.' } else { 'Tanium computer-group listing started.' }
    $context = New-KNATTaniumOperationContext -FunctionName 'Get-KNATTaniumComputerGroup' -Category 'Tanium' -TargetCount 1 `
        -OperationRoot $OperationRoot -Message $startMessage
    $warnings = New-Object System.Collections.Generic.List[string]
    $records = New-Object System.Collections.Generic.List[object]
    $pendingFailure = $null
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    try {
        if (-not $membership) {
            $failure = $null
            $truncated = $false
            $notFound = $false
            try {
                if ($null -ne $groupFilter -and $NameMatch -eq 'Exact') {
                    $group = $null
                    try {
                        $response = Invoke-KNATTaniumGraphQL @request -QueryName 'KnatComputerGroupByName' -Variables ([ordered]@{ name = $groupFilter })
                        foreach ($warning in @($response.Warnings)) {
                            $warnings.Add([string]$warning)
                        }
                        $group = Get-KNATTaniumJsonValue -InputObject $response.Data -Path 'computerGroup'
                    }
                    catch {
                        # Tanium may answer a missing group with a validation_exists error instead
                        # of null; both mean "no such group".
                        if ([string]$_.Exception.Data['GraphQLCode'] -ne 'validation_exists') {
                            throw
                        }
                    }
                    if ($null -eq $group) {
                        $notFound = $true
                        $warnings.Add(("KNAT_TANIUM_GROUP_NOT_FOUND: Tanium has no computer group named '{0}'." -f $groupFilter))
                    }
                    else {
                        $records.Add((ConvertTo-KNATTaniumComputerGroupRecord -Node $group -OperationId $context.OperationId `
                                    -ServerHost $settings.ServerHost -RetrievedAt ([datetimeoffset]::UtcNow)))
                    }
                }
                else {
                    $page = Invoke-KNATTaniumPagedQuery @request -QueryName 'KnatComputerGroups' -ConnectionPath 'computerGroups' -MaximumResults $MaximumResults
                    foreach ($warning in @($page.Warnings)) {
                        $warnings.Add([string]$warning)
                    }
                    $truncated = [bool]$page.Truncated
                    $retrievedAt = [datetimeoffset]::UtcNow
                    foreach ($node in @($page.Items)) {
                        $record = ConvertTo-KNATTaniumComputerGroupRecord -Node $node -OperationId $context.OperationId -ServerHost $settings.ServerHost -RetrievedAt $retrievedAt
                        if ($null -eq $groupFilter -or ([string]$record.Name).IndexOf($groupFilter, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                            $records.Add($record)
                        }
                    }
                    if ($truncated -and $null -eq $groupFilter) {
                        $warnings.Add(("KNAT_TANIUM_TRUNCATED: Tanium has more computer groups than MaximumResults ({0}); the list is incomplete." -f $MaximumResults))
                    }
                    elseif ($truncated) {
                        $warnings.Add(("KNAT_TANIUM_TRUNCATED: Only the first {0} computer groups (MaximumResults) were searched for '{1}'; the search is incomplete." -f @($page.Items).Count, $groupFilter))
                    }
                    if ($null -ne $groupFilter -and $records.Count -eq 0) {
                        $notFound = $true
                        $warnings.Add(("KNAT_TANIUM_GROUP_NOT_FOUND: No computer group name contains '{0}'." -f $groupFilter))
                    }
                }
            }
            catch {
                $code = [string]$_.FullyQualifiedErrorId
                if ($code -notlike 'KNAT_TANIUM_*' -or $code -eq 'KNAT_TANIUM_QUERY_REFUSED') {
                    throw
                }
                $failure = $_
            }

            $summary = [pscustomobject]@{
                Name          = $groupFilter
                NameMatch     = if ($null -ne $groupFilter) { $NameMatch } else { $null }
                ReturnedCount = $records.Count
                Truncated     = [bool]$truncated
            }
            if ($null -ne $failure) {
                $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'Failed' -Outcome 'Failed' `
                    -Data $summary -ErrorRecord $failure -DurationMs $stopwatch.ElapsedMilliseconds
                $pendingFailure = $failure
            }
            elseif ($notFound) {
                $notFoundError = New-KNATTaniumFailure -Code 'KNAT_TANIUM_GROUP_NOT_FOUND' -Category 'NotFound' -Target $groupFilter `
                    -Message ("Tanium has no computer group matching '{0}'." -f $groupFilter)
                $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'NotFound' -Outcome 'Failed' `
                    -Data $summary -ErrorRecord $notFoundError -DurationMs $stopwatch.ElapsedMilliseconds
            }
            else {
                $targetStatus = if ($warnings.Count -gt 0) { 'SucceededWithWarnings' } else { 'Succeeded' }
                $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status $targetStatus -Outcome 'Succeeded' `
                    -Data $summary -DurationMs $stopwatch.ElapsedMilliseconds
            }
            $finalStatus = if ($context.FailedCount -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
            Complete-KNATTaniumOperation -Context $context -Status $finalStatus -Message 'Tanium computer-group listing completed.'
        }
        else {
            $failure = $null
            $taniumName = $null
            $resolved = $false
            $cancelled = $false
            $notTested = 0
            try {
                $match = Find-KNATTaniumEndpointByName -Request $request -Name $computer -QueryName 'KnatEndpointByNameMinimal' -MaximumResults 2
                foreach ($warning in @($match.Warnings)) {
                    $warnings.Add([string]$warning)
                }
                $items = @($match.Items)
                if ($items.Count -eq 0) {
                    $pendingFailure = New-KNATTaniumFailure -Code 'KNAT_TANIUM_ENDPOINT_NOT_FOUND' -Category 'NotFound' -Target $computer `
                        -Message ("Tanium has no endpoint named '{0}'{1}." -f $computer, $(if ($computer.IndexOf('.') -lt 0) { " or '$computer.*'" } else { '' }))
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $computer -Status 'NotFound' -Outcome 'Failed' `
                        -Data ([pscustomobject]@{ ComputerName = $computer }) -ErrorRecord $pendingFailure -DurationMs $stopwatch.ElapsedMilliseconds
                }
                elseif ($items.Count -gt 1) {
                    $candidateNames = @($items | ForEach-Object { [string](Get-KNATTaniumJsonValue -InputObject $_ -Path 'name') })
                    $pendingFailure = New-KNATTaniumFailure -Code 'KNAT_TANIUM_AMBIGUOUS_NAME' -Category 'Conflict' -Target $computer `
                        -Message ("'{0}' matches more than one Tanium endpoint: {1}, and possibly more. Use the fully qualified name." -f $computer, ($candidateNames -join ', '))
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $computer -Status 'Ambiguous' -Outcome 'Failed' `
                        -Data ([pscustomobject]@{ ComputerName = $computer; Candidates = $candidateNames }) -ErrorRecord $pendingFailure `
                        -DurationMs $stopwatch.ElapsedMilliseconds
                }
                else {
                    $resolved = $true
                    $taniumName = [string](Get-KNATTaniumJsonValue -InputObject $items[0] -Path 'name')
                    $groups = @()
                    if ($groupsToTest.Count -gt 0) {
                        $groups = @(foreach ($groupNameEntry in $groupsToTest) { [pscustomobject]@{ Name = $groupNameEntry; Id = $null; Type = $null } })
                    }
                    else {
                        $limit = [int]$settings.MaximumMembershipGroups
                        $page = Invoke-KNATTaniumPagedQuery @request -QueryName 'KnatComputerGroups' -ConnectionPath 'computerGroups' -MaximumResults ($limit + 1)
                        foreach ($warning in @($page.Warnings)) {
                            $warnings.Add([string]$warning)
                        }
                        $listed = @(
                            foreach ($node in @($page.Items)) {
                                $listedName = Get-KNATTaniumJsonValue -InputObject $node -Path 'name'
                                if (-not [string]::IsNullOrEmpty([string]$listedName)) {
                                    $groupId = Get-KNATTaniumJsonValue -InputObject $node -Path 'id'
                                    $groupType = Get-KNATTaniumJsonValue -InputObject $node -Path 'type'
                                    [pscustomobject]@{
                                        Name = [string]$listedName
                                        Id   = if ($null -eq $groupId) { $null } else { [string]$groupId }
                                        Type = if ($null -eq $groupType) { $null } else { [string]$groupType }
                                    }
                                }
                            }
                        )
                        if ($listed.Count -gt $limit -or $page.Truncated) {
                            $warnings.Add(("KNAT_TANIUM_TRUNCATED: Tanium has more than {0} computer groups; only the first {0} were tested (Tanium.api.maximumMembershipGroups). Pass -GroupName to test specific groups." -f $limit))
                        }
                        $groups = if ($listed.Count -gt $limit) { @($listed[0..($limit - 1)]) } else { $listed }
                    }

                    $index = 0
                    foreach ($group in $groups) {
                        if (Test-KNATCancellationRequested -OperationId $context.OperationId -OperationRoot $context.OperationRoot) {
                            $cancelled = $true
                            $notTested = $groups.Count - $index
                            $warnings.Add(("Stop-KNATOperation requested a stop; {0} group(s) were not tested." -f $notTested))
                            break
                        }
                        $index++
                        $variables = [ordered]@{ name = $taniumName; groupName = $group.Name }
                        try {
                            $response = Invoke-KNATTaniumGraphQL @request -QueryName 'KnatComputerGroupMembership' -Variables $variables
                        }
                        catch {
                            $notTested = $groups.Count - $index + 1
                            throw
                        }
                        foreach ($warning in @($response.Warnings)) {
                            $warnings.Add([string]$warning)
                        }
                        $isMember = $false
                        foreach ($edge in @(Get-KNATTaniumJsonValue -InputObject $response.Data -Path 'endpoints.edges')) {
                            if ($null -ne (Get-KNATTaniumJsonValue -InputObject $edge -Path 'node')) {
                                $isMember = $true
                            }
                        }
                        $row = [pscustomobject]@{
                            SchemaVersion = '1.0'
                            OperationId   = $context.OperationId
                            ComputerName  = $taniumName
                            GroupName     = $group.Name
                            GroupId       = $group.Id
                            GroupType     = $group.Type
                            IsMember      = $isMember
                            Server        = $settings.ServerHost
                            RetrievedAt   = [datetimeoffset]::UtcNow
                        }
                        $row.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ComputerGroupMembership')
                        $records.Add($row)
                    }
                }
            }
            catch {
                $code = [string]$_.FullyQualifiedErrorId
                if ($code -notlike 'KNAT_TANIUM_*' -or $code -eq 'KNAT_TANIUM_QUERY_REFUSED') {
                    throw
                }
                $failure = $_
            }

            if ($null -ne $failure -or $resolved) {
                $summary = [pscustomobject]@{
                    ComputerName = $computer
                    TaniumName   = $taniumName
                    TestedCount  = $records.Count
                    MemberOf     = @($records | Where-Object { $_.IsMember } | ForEach-Object { $_.GroupName })
                    NotTested    = $notTested
                    Memberships  = $records.ToArray()
                }
                if ($null -ne $failure) {
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $computer -Status 'Failed' -Outcome 'Failed' `
                        -Data $summary -ErrorRecord $failure -DurationMs $stopwatch.ElapsedMilliseconds
                    if ($resolved) {
                        # The groups already tested are returned; the error becomes a warning.
                        $warnings.Add(("{0}: {1} {2} group(s) were tested before the error; the remaining groups were not tested." -f $failure.FullyQualifiedErrorId, $failure.Exception.Message, $records.Count))
                    }
                    else {
                        $pendingFailure = $failure
                    }
                }
                elseif ($cancelled) {
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $computer -Status 'Cancelled' -Outcome 'Cancelled' `
                        -Data $summary -DurationMs $stopwatch.ElapsedMilliseconds -CancellationRequested
                }
                else {
                    $targetStatus = if ($warnings.Count -gt 0) { 'SucceededWithWarnings' } else { 'Succeeded' }
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $computer -Status $targetStatus -Outcome 'Succeeded' `
                        -Data $summary -DurationMs $stopwatch.ElapsedMilliseconds
                }
            }
            $finalStatus = if ($cancelled) { 'Cancelled' } elseif ($context.FailedCount -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
            $finalMessage = if ($cancelled) { 'Tanium computer-group membership check stopped after a cancellation request.' } else { 'Tanium computer-group membership check completed.' }
            Complete-KNATTaniumOperation -Context $context -Status $finalStatus -Message $finalMessage
        }
    }
    finally {
        $stopwatch.Stop()
        if (-not $context.Finalized) {
            Complete-KNATTaniumOperation -Context $context -Status Interrupted -BestEffort `
                -Message 'Tanium computer-group lookup was interrupted before completion.'
        }
    }

    foreach ($warning in $warnings) {
        Write-Warning $warning
    }
    if ($null -ne $pendingFailure) {
        # Not found and ambiguous computers, and Tanium errors that left nothing to return, are
        # thrown after the records are written.
        throw $pendingFailure
    }
    return $records.ToArray()
}
