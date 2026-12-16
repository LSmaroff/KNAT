function Find-KNATTaniumEndpointByName {
    <#
    .SYNOPSIS
        Finds Tanium endpoints (cached TDS data) by computer name: exact name, then short name.

    .DESCRIPTION
        1. The endpoints query with filter {path: "name", op: "EQ", value: <name>}, read page by
           page with Invoke-KNATTaniumPagedQuery up to -MaximumResults records.
        2. When nothing matched and the name has no dot, the same query with
           {path: "name", op: "STARTS_WITH", value: "<name>."}: Tanium endpoint names are often
           fully qualified. STARTS_WITH is not a regular expression, so no escaping is needed.
        The name is sent as typed, only as a GraphQL variable. Whether EQ and STARTS_WITH ignore
        case on a given Tanium server is not documented (verify on the real server).

        -QueryName is the document to use; its endpoints node decides what each item holds.
        -Variables adds variables the document needs besides first, after and filter.
        Failures are the thrown KNAT_TANIUM_* errors of the GraphQL layer.

        Returns Items (edge nodes), MatchType (Exact, ShortName, or $null when nothing matched),
        Truncated, TotalRecords, Warnings, Requests (pages read) and DurationMs.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [hashtable]$Request,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateSet(
            'KnatEndpointByName',
            'KnatEndpointByNameWithUser',
            'KnatEndpointByNameMinimal',
            'KnatInstalledApplications'
        )]
        [string]$QueryName,

        [Parameter(Mandatory)]
        [ValidateRange(1, 5000)]
        [int]$MaximumResults,

        [AllowNull()]
        [System.Collections.IDictionary]$Variables
    )

    $attempts = @(
        [pscustomobject]@{ MatchType = 'Exact'; Operator = 'EQ'; Value = $Name }
    )
    if ($Name.IndexOf('.') -lt 0) {
        $attempts += [pscustomobject]@{ MatchType = 'ShortName'; Operator = 'STARTS_WITH'; Value = ($Name + '.') }
    }

    $warnings = New-Object System.Collections.Generic.List[string]
    $requests = 0
    $durationMs = [long]0
    $page = $null
    $matchType = $null
    foreach ($attempt in $attempts) {
        $queryVariables = [ordered]@{}
        if ($null -ne $Variables) {
            foreach ($key in $Variables.Keys) {
                $queryVariables[[string]$key] = $Variables[$key]
            }
        }
        $queryVariables['filter'] = [ordered]@{ path = 'name'; op = $attempt.Operator; value = $attempt.Value }

        $page = Invoke-KNATTaniumPagedQuery @Request -QueryName $QueryName -Variables $queryVariables `
            -ConnectionPath 'endpoints' -MaximumResults $MaximumResults
        $requests += [int]$page.Pages
        $durationMs += [long]$page.DurationMs
        foreach ($warning in @($page.Warnings)) {
            $warnings.Add([string]$warning)
        }
        if (@($page.Items).Count -gt 0) {
            $matchType = $attempt.MatchType
            break
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        Name          = $Name
        Items         = @($page.Items)
        MatchType     = $matchType
        Truncated     = [bool]$page.Truncated
        TotalRecords  = $page.TotalRecords
        Warnings      = $warnings.ToArray()
        Requests      = $requests
        DurationMs    = $durationMs
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.EndpointMatch')
    return $result
}
