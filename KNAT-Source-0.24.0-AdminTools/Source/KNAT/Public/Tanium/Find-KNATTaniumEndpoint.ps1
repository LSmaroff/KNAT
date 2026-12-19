function Find-KNATTaniumEndpoint {
    <#
    .SYNOPSIS
        Finds computers in Tanium by serial number, user, address, another field, or any sensor.

    .DESCRIPTION
        Reads the endpoint data the Tanium Server already holds (TDS). Endpoints are not
        contacted and no question is asked. -By chooses what to search:

        - Name, SerialNumber, IPAddress, MacAddress, User (the last logged-in user),
          Manufacturer, Model, OperatingSystem, Domain: endpoint fields.
        - Sensor: the stored reading of the sensor named by -Sensor. Tanium stores readings
          only for the sensors its administrators registered for collection; any other sensor
          gives KNAT_TANIUM_SENSOR_NOT_REGISTERED (a live question can still ask it).

        -Match is Contains (default), Equals, StartsWith, or EndsWith. The value and the
        sensor name travel as GraphQL variables, never as query text. One read-only request
        per page of results; at most -MaximumResults computers are returned, with a warning
        when there are more.

        A search by User returns the primary and last logged-in user. Other searches return
        them only with -IncludePrimaryUser, because they are personal data. A search by Sensor
        adds SensorName and SensorValue (the stored reading).

        Nothing found is not an error: the command returns nothing and writes a warning.

    .PARAMETER By
        What to search.

    .PARAMETER Value
        The text to look for, 1 through 256 characters.

    .PARAMETER Match
        How the value must match: Contains, Equals, StartsWith, or EndsWith.

    .PARAMETER Sensor
        The sensor name, for -By Sensor. Get-KNATTaniumSensor lists the names.

    .PARAMETER IncludePrimaryUser
        Also returns the primary user's e-mail address and the last logged-in user.

    .PARAMETER MaximumResults
        The most computers to return. The default is Tanium.api.maximumResults.

    .EXAMPLE
        Find-KNATTaniumEndpoint -By SerialNumber -Value 7XK2Q93 -Match Equals

    .EXAMPLE
        Find-KNATTaniumEndpoint -By Sensor -Sensor 'Chassis Type' -Value Laptop
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet('Name', 'SerialNumber', 'IPAddress', 'MacAddress', 'User', 'Manufacturer', 'Model', 'OperatingSystem', 'Domain', 'Sensor')]
        [string]$By,

        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyString()]
        [string]$Value,

        [ValidateSet('Contains', 'Equals', 'StartsWith', 'EndsWith')]
        [string]$Match = 'Contains',

        [AllowNull()]
        [AllowEmptyString()]
        [string]$Sensor,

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

    # Local checks, before any token or network work.
    $searchValue = ([string]$Value).Trim()
    if ($searchValue.Length -lt 1 -or $searchValue.Length -gt 256 -or $searchValue -match '[\x00-\x1F\x7F]') {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SEARCH_VALUE_INVALID' -Category 'Validation' `
                -Message 'Enter the text to search for: 1 through 256 characters, without control characters.')
    }
    $sensorName = $null
    if ($By -eq 'Sensor') {
        $sensorName = ([string]$Sensor).Trim()
        if ($sensorName.Length -lt 1 -or $sensorName.Length -gt 128 -or $sensorName -match '[\x00-\x1F\x7F]') {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SENSOR_NAME_INVALID' -Category 'Validation' `
                    -Message 'Name the sensor to search (-Sensor): 1 through 128 characters, without control characters. Get-KNATTaniumSensor lists the names.')
        }
    }
    elseif (-not [string]::IsNullOrWhiteSpace($Sensor)) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SENSOR_NAME_INVALID' -Category 'Validation' `
                -Message '-Sensor is used only with -By Sensor.')
    }

    $paths = @{
        Name = 'name'; SerialNumber = 'serialNumber'; IPAddress = 'ipAddress'; MacAddress = 'macAddresses'; User = 'lastLoggedInUser'
        Manufacturer = 'manufacturer'; Model = 'model'; OperatingSystem = 'os.name'; Domain = 'domainName'
    }
    $labels = @{
        Name = 'name'; SerialNumber = 'serial number'; IPAddress = 'IP address'; MacAddress = 'MAC address'; User = 'last logged-in user'
        Manufacturer = 'manufacturer'; Model = 'model'; OperatingSystem = 'operating system'; Domain = 'domain'
    }
    $operators = @{ Contains = 'CONTAINS'; Equals = 'EQ'; StartsWith = 'STARTS_WITH'; EndsWith = 'ENDS_WITH' }
    $matchWords = @{ Contains = 'containing'; Equals = 'equal to'; StartsWith = 'starting with'; EndsWith = 'ending with' }
    $filter = if ($By -eq 'Sensor') {
        [ordered]@{ sensor = [ordered]@{ name = $sensorName }; op = $operators[$Match]; value = $searchValue }
    }
    else {
        [ordered]@{ path = $paths[$By]; op = $operators[$Match]; value = $searchValue }
    }
    $searchLabel = if ($By -eq 'Sensor') { "sensor '$sensorName'" } else { [string]$labels[$By] }
    $withUser = ($IncludePrimaryUser -or $By -eq 'User')

    $requestContext = New-KNATTaniumRequestContext -Settings $settings -ApiToken $ApiToken `
        -ClientCertificate $ClientCertificate -TimeoutSeconds $TimeoutSeconds -SecretRoot $SecretRoot
    $request = $requestContext.Request

    $target = if ($By -eq 'Sensor') { 'Sensor: {0}' -f $sensorName } else { $By }
    $context = New-KNATTaniumOperationContext -FunctionName 'Find-KNATTaniumEndpoint' -Category 'Tanium' -TargetCount 1 `
        -OperationRoot $OperationRoot -Message 'Tanium endpoint search started.'
    $warnings = New-Object System.Collections.Generic.List[string]
    $records = New-Object System.Collections.Generic.List[object]
    $pendingFailure = $null
    $unavailableFields = @()
    $truncated = $false
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $failure = $null
        $page = $null
        try {
            $queryName = if ($By -eq 'Sensor') {
                if ($withUser) { 'KnatEndpointSearchSensorWithUser' } else { 'KnatEndpointSearchSensor' }
            }
            elseif ($withUser) { 'KnatEndpointByNameWithUser' }
            else { 'KnatEndpointByName' }
            $variables = [ordered]@{ filter = $filter }
            if ($By -eq 'Sensor') { $variables['sensorName'] = $sensorName }
            try {
                $page = Invoke-KNATTaniumPagedQuery @request -QueryName $queryName -Variables $variables `
                    -ConnectionPath 'endpoints' -MaximumResults $MaximumResults
            }
            catch {
                # A user search needs the user fields, so it has no smaller field set to fall back to.
                if ([string]$_.FullyQualifiedErrorId -ne 'KNAT_TANIUM_FIELD_UNAVAILABLE' -or $By -eq 'User') {
                    throw
                }
                # A sensor behind some endpoint fields is not registered in TDS on this server:
                # read the minimal field set instead.
                $unavailableFields = @($_.Exception.Data['UnavailableFields'] | Where-Object { -not [string]::IsNullOrEmpty([string]$_) } | ForEach-Object { [string]$_ })
                $queryName = if ($By -eq 'Sensor') { 'KnatEndpointSearchSensorMinimal' } else { 'KnatEndpointByNameMinimal' }
                $withUser = $false
                $warnings.Add(("KNAT_TANIUM_FIELD_UNAVAILABLE: This Tanium server has no data for the endpoint field(s) {0}. KNAT returned the minimal field set (id, computer ID, name, first and last seen)." -f ($unavailableFields -join ', ')))
                $page = Invoke-KNATTaniumPagedQuery @request -QueryName $queryName -Variables $variables `
                    -ConnectionPath 'endpoints' -MaximumResults $MaximumResults
            }
            foreach ($warning in @($page.Warnings)) {
                $warnings.Add([string]$warning)
            }
            $truncated = [bool]$page.Truncated
            $retrievedAt = [datetimeoffset]::UtcNow
            foreach ($node in @($page.Items)) {
                $base = ConvertTo-KNATTaniumEndpointRecord -OperationId $context.OperationId -InputName $searchValue -Status 'Found' -Node $node `
                    -MatchType $Match -IncludePrimaryUser:$withUser -UnavailableFields $unavailableFields -ServerHost $settings.ServerHost -RetrievedAt $retrievedAt
                # The columns people look for come first; the rest keep the order of an endpoint record.
                $row = [ordered]@{ Name = $base.Name }
                if ($By -eq 'Sensor') {
                    $readings = New-Object System.Collections.Generic.List[string]
                    $columns = @(Get-KNATTaniumJsonValue -InputObject $node -Path 'sensorReadings.columns' | Where-Object { $null -ne $_ })
                    foreach ($column in $columns) {
                        $values = @(
                            foreach ($reading in @(Get-KNATTaniumJsonValue -InputObject $column -Path 'values')) {
                                if ($null -ne $reading -and -not [string]::IsNullOrWhiteSpace([string]$reading)) { [string]$reading }
                            }
                        )
                        if ($values.Count -eq 0) { continue }
                        $columnName = [string](Get-KNATTaniumJsonValue -InputObject $column -Path 'name')
                        $text = (@($values | Select-Object -Unique) -join '; ')
                        if ($columns.Count -gt 1 -and -not [string]::IsNullOrWhiteSpace($columnName)) { $text = '{0}: {1}' -f $columnName, $text }
                        $readings.Add($text)
                    }
                    $row['SensorValue'] = if ($readings.Count -gt 0) { Protect-KNATTaniumText -Text ($readings -join ' | ') -MaximumLength 2000 } else { $null }
                }
                foreach ($front in @('SerialNumber', 'IPAddress', 'LastLoggedInUser', 'PrimaryUserEmail', 'OperatingSystem', 'Manufacturer', 'Model', 'LastSeen')) {
                    if ($null -ne $base.PSObject.Properties[$front]) { $row[$front] = $base.$front }
                }
                foreach ($property in $base.PSObject.Properties) {
                    if (-not $row.Contains($property.Name) -and $property.Name -notin @('InputName', 'MatchType', 'ErrorCode', 'ErrorMessage')) {
                        $row[$property.Name] = $property.Value
                    }
                }
                $row['SearchField'] = $By
                $row['SearchMatch'] = $Match
                $row['SearchValue'] = $searchValue
                $row['SensorName'] = $sensorName
                $record = [pscustomobject]$row
                $record.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.EndpointSearchResult')
                $records.Add($record)
            }
            if ($truncated) {
                $warnings.Add(("KNAT_TANIUM_TRUNCATED: More computers match than MaximumResults ({0}) allows; the result is incomplete. Narrow the search." -f $MaximumResults))
            }
            if ($records.Count -eq 0) {
                $warnings.Add(("KNAT_TANIUM_ENDPOINT_NOT_FOUND: Tanium has no computer with {0} {1} '{2}'." -f $searchLabel, $matchWords[$Match], $searchValue))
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
            SearchField   = $By
            SearchMatch   = $Match
            SensorName    = $sensorName
            ReturnedCount = $records.Count
            Truncated     = [bool]$truncated
        }
        if ($null -ne $failure) {
            $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'Failed' -Outcome 'Failed' `
                -Data $summary -ErrorRecord $failure -DurationMs $stopwatch.ElapsedMilliseconds
            $pendingFailure = $failure
        }
        elseif ($records.Count -eq 0) {
            $notFound = New-KNATTaniumFailure -Code 'KNAT_TANIUM_ENDPOINT_NOT_FOUND' -Category 'NotFound' -Target $target `
                -Message ("Tanium has no computer with {0} {1} the value searched for." -f $searchLabel, $matchWords[$Match])
            $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'NotFound' -Outcome 'Failed' `
                -Data $summary -ErrorRecord $notFound -DurationMs $stopwatch.ElapsedMilliseconds
        }
        else {
            $targetStatus = if ($warnings.Count -gt 0) { 'SucceededWithWarnings' } else { 'Succeeded' }
            $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status $targetStatus -Outcome 'Succeeded' `
                -Data $summary -DurationMs $stopwatch.ElapsedMilliseconds
        }
        $finalStatus = if ($context.FailedCount -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
        Complete-KNATTaniumOperation -Context $context -Status $finalStatus -Message 'Tanium endpoint search completed.'
    }
    finally {
        $stopwatch.Stop()
        if (-not $context.Finalized) {
            Complete-KNATTaniumOperation -Context $context -Status Interrupted -BestEffort `
                -Message 'Tanium endpoint search was interrupted before completion.'
        }
    }

    foreach ($warning in $warnings) {
        Write-Warning $warning
    }
    if ($null -ne $pendingFailure) {
        throw $pendingFailure
    }
    return $records.ToArray()
}
