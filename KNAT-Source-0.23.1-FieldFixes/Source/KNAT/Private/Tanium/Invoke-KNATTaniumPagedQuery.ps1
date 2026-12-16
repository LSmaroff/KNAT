function Invoke-KNATTaniumPagedQuery {
    <#
    .SYNOPSIS
        Reads a Relay connection page by page with first/after, sequentially.

    .DESCRIPTION
        Each request asks for first = min(page size, remaining) records; after is the previous
        endCursor and is left out of the variables on the first page (GraphQL then treats it as
        not provided). The loop ends when pageInfo.hasNextPage is false or MaximumResults records
        were collected. Returns Items (the non-null edge nodes), Truncated (more records existed
        than were returned), TotalRecords (when the connection reports it), Pages, Warnings and
        DurationMs.

        Cursors are valid only for the query that returned them, for about five minutes after
        their last use. An error that names a cursor on a later page ends the loop with
        Truncated and a warning; KNAT does not restart silently. Any other error is thrown.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$QueryName,

        [AllowNull()]
        [System.Collections.IDictionary]$Variables,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ConnectionPath,

        [Parameter(Mandatory)]
        [ValidateRange(1, 5000)]
        [int]$MaximumResults,

        [ValidateRange(0, 500)]
        [int]$PageSize = 0,

        [Parameter(Mandatory)]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate,

        [ValidateRange(0, 300)]
        [int]$TimeoutSeconds = 0,

        # The API token came from the saved (DPAPI) file; only changes the 401 message.
        [switch]$SavedCredential
    )

    if ($PageSize -le 0) {
        $PageSize = [int]$Settings.PageSize
    }

    $items = New-Object System.Collections.Generic.List[object]
    $warnings = New-Object System.Collections.Generic.List[string]
    $truncated = $false
    $totalRecords = $null
    $pages = 0
    $durationMs = [long]0
    $cursor = $null

    while ($items.Count -lt $MaximumResults) {
        $remaining = $MaximumResults - $items.Count
        $pageVariables = [ordered]@{}
        if ($null -ne $Variables) {
            foreach ($key in $Variables.Keys) {
                $pageVariables[[string]$key] = $Variables[$key]
            }
        }
        $pageVariables['first'] = [Math]::Min($PageSize, $remaining)
        if ($null -ne $cursor) {
            $pageVariables['after'] = $cursor
        }
        elseif ($pageVariables.Contains('after')) {
            $pageVariables.Remove('after')
        }

        $requestParameters = @{
            Settings        = $Settings
            QueryName       = $QueryName
            Variables       = $pageVariables
            ApiToken        = $ApiToken
            TimeoutSeconds  = $TimeoutSeconds
            SavedCredential = $SavedCredential
        }
        if ($null -ne $ClientCertificate) {
            $requestParameters['ClientCertificate'] = $ClientCertificate
        }
        try {
            $response = Invoke-KNATTaniumGraphQL @requestParameters
        }
        catch {
            $failure = $_
            $technical = ''
            if ($null -ne $failure.TargetObject -and $null -ne $failure.TargetObject.PSObject.Properties['TechnicalMessage']) {
                $technical = [string]$failure.TargetObject.TechnicalMessage
            }
            $isGraphQLFailure = ([string]$failure.FullyQualifiedErrorId) -in @('KNAT_TANIUM_GRAPHQL_ERROR', 'KNAT_TANIUM_SCHEMA_MISMATCH')
            if ($pages -gt 0 -and $isGraphQLFailure -and
                (([string]$failure.Exception.Message + ' ' + $technical) -match '(?i)cursor')) {
                $truncated = $true
                $warnings.Add(("KNAT_TANIUM_CURSOR_EXPIRED: Tanium Gateway refused the paging cursor after {0} record(s), so the result is incomplete. {1}" -f $items.Count, $failure.Exception.Message))
                break
            }
            throw
        }
        $pages++
        $durationMs += [long]$response.DurationMs
        foreach ($warning in @($response.Warnings)) {
            $warnings.Add([string]$warning)
        }

        $connection = Get-KNATTaniumJsonValue -InputObject $response.Data -Path $ConnectionPath
        if ($null -eq $totalRecords) {
            $reportedTotal = Get-KNATTaniumJsonValue -InputObject $connection -Path 'totalRecords'
            if ($null -ne $reportedTotal -and $reportedTotal -isnot [string]) {
                $totalRecords = [long]$reportedTotal
            }
        }
        foreach ($edge in @(Get-KNATTaniumJsonValue -InputObject $connection -Path 'edges')) {
            $node = Get-KNATTaniumJsonValue -InputObject $edge -Path 'node'
            if ($null -eq $node) {
                continue
            }
            if ($items.Count -ge $MaximumResults) {
                $truncated = $true
                break
            }
            $items.Add($node)
        }

        $hasNextPage = Get-KNATTaniumJsonValue -InputObject $connection -Path 'pageInfo.hasNextPage'
        if (-not ($hasNextPage -is [bool] -and $hasNextPage)) {
            break
        }
        if ($items.Count -ge $MaximumResults) {
            $truncated = $true
            break
        }
        $nextCursor = Get-KNATTaniumJsonValue -InputObject $connection -Path 'pageInfo.endCursor'
        if ([string]::IsNullOrEmpty([string]$nextCursor) -or [string]$nextCursor -eq [string]$cursor) {
            $truncated = $true
            $warnings.Add(("KNAT_TANIUM_CURSOR_EXPIRED: Tanium Gateway reported more records but no new paging cursor after {0} record(s), so the result is incomplete." -f $items.Count))
            break
        }
        $cursor = [string]$nextCursor
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        Items         = $items.ToArray()
        Truncated     = [bool]$truncated
        TotalRecords  = $totalRecords
        Pages         = $pages
        Warnings      = $warnings.ToArray()
        DurationMs    = $durationMs
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.PagedResult')
    return $result
}
