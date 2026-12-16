function Invoke-KNATTaniumGraphQL {
    <#
    .SYNOPSIS
        Sends one of KNAT's constant GraphQL queries to Tanium Gateway and parses the answer.

    .DESCRIPTION
        1. Looks up the document by name and checks it with Assert-KNATTaniumQueryText.
        2. Builds the body {"query": ..., "variables": ...} with ConvertTo-Json -Depth 20 as UTF-8
           bytes without BOM. Values are only ever passed as variables; pass lists as [object[]].
        3. Calls Invoke-KNATTaniumHttpRequest. HTTP 503 is retried Tanium.api.busyRetryCount times
           after Tanium.api.busyRetryDelaySeconds; never with -NoBusyRetry (the request that issues
           a live question). There is no other retry.
        4. Maps transport errors and non-2xx statuses with ConvertTo-KNATTaniumError. A 400 whose
           body carries GraphQL errors is mapped from those errors.
        5. Parses the JSON; failure gives KNAT_TANIUM_INVALID_RESPONSE.
        6. Reads errors before data. When data or the document's root field is missing or null
           and there are errors, the first error is thrown. When the root field is present, the
           errors are returned as warnings (KNAT_TANIUM_PARTIAL).
        Returns KNAT.Tanium.GraphQLResponse: Data, Errors, Warnings, Partial, StatusCode,
        DurationMs (of the last attempt), Attempts and QueryName. Thrown failures are the
        ErrorRecords of New-KNATTaniumFailure.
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
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate,

        [ValidateRange(0, 300)]
        [int]$TimeoutSeconds = 0,

        # The API token came from the saved (DPAPI) file; only changes the 401 message.
        [switch]$SavedCredential,

        [switch]$NoBusyRetry
    )

    $document = Get-KNATTaniumQueryText -Name $QueryName
    Assert-KNATTaniumQueryText -Text $document.Text

    if ($TimeoutSeconds -le 0) {
        $TimeoutSeconds = [int]$Settings.RequestTimeoutSeconds
    }
    $variableObject = [ordered]@{}
    if ($null -ne $Variables) {
        foreach ($key in $Variables.Keys) {
            $variableObject[[string]$key] = $Variables[$key]
        }
    }
    $requestDocument = [ordered]@{
        query     = $document.Text
        variables = $variableObject
    }
    $json = ConvertTo-Json -InputObject $requestDocument -Depth 20 -Compress
    $bodyBytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($json)

    $seamParameters = @{
        Uri            = [uri]$Settings.GraphqlUri
        ApiToken       = $ApiToken
        Body           = $bodyBytes
        TimeoutSeconds = $TimeoutSeconds
    }
    if ($null -ne $ClientCertificate) {
        $seamParameters['ClientCertificate'] = $ClientCertificate
    }

    $maximumAttempts = if ($NoBusyRetry) { 1 } else { 1 + [int]$Settings.BusyRetryCount }
    $attempts = 0
    $waitedSeconds = 0
    $response = $null
    while ($true) {
        $attempts++
        $response = Invoke-KNATTaniumHttpRequest @seamParameters
        if ([int]$response.StatusCode -eq 503 -and $attempts -lt $maximumAttempts) {
            Start-Sleep -Seconds ([int]$Settings.BusyRetryDelaySeconds)
            $waitedSeconds += [int]$Settings.BusyRetryDelaySeconds
            continue
        }
        break
    }

    $mapping = @{ Settings = $Settings; SavedCredential = $SavedCredential; Attempts = $attempts; WaitedSeconds = $waitedSeconds }
    $status = [int]$response.StatusCode
    $parseBody = {
        param([string]$Text)
        if ([string]::IsNullOrWhiteSpace($Text)) {
            return $null
        }
        try {
            return (ConvertFrom-Json -InputObject $Text -ErrorAction Stop)
        }
        catch {
            return $null
        }
    }

    if ($status -lt 200 -or $status -ge 300 -or [bool]$response.BodyTooLarge) {
        if ($status -eq 400 -and -not [bool]$response.BodyTooLarge) {
            $badRequest = & $parseBody ([string]$response.Body)
            $badRequestErrors = @(ConvertFrom-KNATTaniumGraphQLError -InputObject (Get-KNATTaniumJsonValue -InputObject $badRequest -Path 'errors'))
            if ($badRequestErrors.Count -gt 0) {
                throw (ConvertTo-KNATTaniumError @mapping -GraphQLError $badRequestErrors)
            }
        }
        throw (ConvertTo-KNATTaniumError @mapping -HttpResponse $response)
    }

    $invalid = {
        param([string]$Reason)
        New-KNATTaniumFailure -Code 'KNAT_TANIUM_INVALID_RESPONSE' -Category 'InvalidResponse' -Target $Settings.ServerHost `
            -Message "Tanium Gateway returned a response that KNAT cannot read. $Reason"
    }
    $parsed = & $parseBody ([string]$response.Body)
    if ($null -eq $parsed -or $parsed -is [string] -or $parsed -is [System.ValueType] -or $parsed -is [System.Array]) {
        throw (& $invalid 'The body is not a JSON object.')
    }
    $hasData = $null -ne $parsed.PSObject.Properties['data']
    $errors = @(ConvertFrom-KNATTaniumGraphQLError -InputObject (Get-KNATTaniumJsonValue -InputObject $parsed -Path 'errors'))
    if (-not $hasData -and $errors.Count -eq 0) {
        throw (& $invalid 'It has neither data nor errors.')
    }

    $data = Get-KNATTaniumJsonValue -InputObject $parsed -Path 'data'
    $root = $null
    if ($null -ne $data) {
        $root = Get-KNATTaniumJsonValue -InputObject $data -Path $document.RootField
    }
    if ($errors.Count -gt 0 -and ($null -eq $data -or $null -eq $root)) {
        throw (ConvertTo-KNATTaniumError @mapping -GraphQLError $errors)
    }
    if ($null -eq $data) {
        throw (& $invalid 'The data value is null.')
    }

    $warnings = @(
        foreach ($graphQLError in $errors) {
            $codeText = if ($null -ne $graphQLError.Code) { " ($($graphQLError.Code))" } else { '' }
            "KNAT_TANIUM_PARTIAL: Tanium Gateway returned part of the result with an error{0}: {1}" -f $codeText, $graphQLError.Message
        }
    )

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        QueryName     = $QueryName
        Data          = $data
        Errors        = $errors
        Warnings      = $warnings
        Partial       = ($errors.Count -gt 0)
        StatusCode    = $status
        DurationMs    = [long]$response.DurationMs
        Attempts      = $attempts
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.GraphQLResponse')
    return $result
}
