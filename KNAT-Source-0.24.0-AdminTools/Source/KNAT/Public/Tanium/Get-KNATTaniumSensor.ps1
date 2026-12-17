function Get-KNATTaniumSensor {
    <#
    .SYNOPSIS
        Lists the sensors of the Tanium Server, for choosing one to search or ask.

    .DESCRIPTION
        Reads the sensor list page by page (read-only; endpoints are not contacted) and returns
        Name, Description, Category, Harvested (Tanium stores the readings, so
        Find-KNATTaniumEndpoint -By Sensor can search them) and Hidden. -Name keeps the sensors
        whose name contains the text; the filter runs on this computer. On a Gateway whose
        Sensor type has no category, harvested, or hidden field, KNAT asks again for names and
        descriptions only and says so in a warning; those three properties are then empty.

    .PARAMETER Name
        Text the sensor name must contain.

    .PARAMETER MaximumResults
        The most sensors to read from Tanium. The default is 2000.

    .EXAMPLE
        Get-KNATTaniumSensor -Name 'BIOS'
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Position = 0)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Name,

        [ValidateRange(1, 5000)]
        [int]$MaximumResults = 2000,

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
    $nameFilter = ([string]$Name).Trim()
    if ($nameFilter.Length -gt 128 -or $nameFilter -match '[\x00-\x1F\x7F]') {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SENSOR_NAME_INVALID' -Category 'Validation' `
                -Message 'The sensor name filter must be at most 128 characters, without control characters.')
    }

    $requestContext = New-KNATTaniumRequestContext -Settings $settings -ApiToken $ApiToken `
        -ClientCertificate $ClientCertificate -TimeoutSeconds $TimeoutSeconds -SecretRoot $SecretRoot
    $request = $requestContext.Request

    $context = New-KNATTaniumOperationContext -FunctionName 'Get-KNATTaniumSensor' -Category 'Tanium' -TargetCount 1 `
        -OperationRoot $OperationRoot -Message 'Tanium sensor listing started.'
    $warnings = New-Object System.Collections.Generic.List[string]
    $records = New-Object System.Collections.Generic.List[object]
    $pendingFailure = $null
    $truncated = $false
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $failure = $null
        try {
            $page = $null
            try {
                $page = Invoke-KNATTaniumPagedQuery @request -QueryName 'KnatSensors' -ConnectionPath 'sensors' -MaximumResults $MaximumResults
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -ne 'KNAT_TANIUM_SCHEMA_MISMATCH') {
                    throw
                }
                $warnings.Add('KNAT_TANIUM_FIELD_UNAVAILABLE: This Tanium Gateway does not describe sensors with category, harvested, or hidden. KNAT listed names and descriptions only.')
                $page = Invoke-KNATTaniumPagedQuery @request -QueryName 'KnatSensorsMinimal' -ConnectionPath 'sensors' -MaximumResults $MaximumResults
            }
            foreach ($warning in @($page.Warnings)) {
                $warnings.Add([string]$warning)
            }
            $truncated = [bool]$page.Truncated
            $retrievedAt = [datetimeoffset]::UtcNow
            foreach ($node in @($page.Items)) {
                $sensorName = [string](Get-KNATTaniumJsonValue -InputObject $node -Path 'name')
                if ([string]::IsNullOrWhiteSpace($sensorName)) { continue }
                if ($nameFilter.Length -gt 0 -and $sensorName.IndexOf($nameFilter, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                $description = Get-KNATTaniumJsonValue -InputObject $node -Path 'description'
                $category = Get-KNATTaniumJsonValue -InputObject $node -Path 'category'
                $harvested = Get-KNATTaniumJsonValue -InputObject $node -Path 'harvested'
                $hidden = Get-KNATTaniumJsonValue -InputObject $node -Path 'hidden'
                $record = [pscustomobject]@{
                    SchemaVersion = '1.0'
                    OperationId   = $context.OperationId
                    Name          = $sensorName
                    Description   = if ($null -eq $description) { $null } else { Protect-KNATTaniumText -Text ([string]$description) -MaximumLength 1000 }
                    Category      = if ($null -eq $category) { $null } else { [string]$category }
                    Harvested     = if ($harvested -is [bool]) { $harvested } else { $null }
                    Hidden        = if ($hidden -is [bool]) { $hidden } else { $null }
                    Server        = $settings.ServerHost
                    RetrievedAt   = $retrievedAt
                }
                $record.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.Sensor')
                $records.Add($record)
            }
            if ($truncated) {
                $warnings.Add(("KNAT_TANIUM_TRUNCATED: Tanium has more sensors than MaximumResults ({0}); the list is incomplete." -f $MaximumResults))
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
            NameFilter    = if ($nameFilter.Length -gt 0) { $nameFilter } else { $null }
            ReturnedCount = $records.Count
            Truncated     = [bool]$truncated
        }
        if ($null -ne $failure) {
            $null = Add-KNATTaniumTargetResult -Context $context -Target 'Sensors' -Status 'Failed' -Outcome 'Failed' `
                -Data $summary -ErrorRecord $failure -DurationMs $stopwatch.ElapsedMilliseconds
            $pendingFailure = $failure
        }
        else {
            $targetStatus = if ($warnings.Count -gt 0) { 'SucceededWithWarnings' } else { 'Succeeded' }
            $null = Add-KNATTaniumTargetResult -Context $context -Target 'Sensors' -Status $targetStatus -Outcome 'Succeeded' `
                -Data $summary -DurationMs $stopwatch.ElapsedMilliseconds
        }
        $finalStatus = if ($context.FailedCount -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
        Complete-KNATTaniumOperation -Context $context -Status $finalStatus -Message 'Tanium sensor listing completed.'
    }
    finally {
        $stopwatch.Stop()
        if (-not $context.Finalized) {
            Complete-KNATTaniumOperation -Context $context -Status Interrupted -BestEffort `
                -Message 'Tanium sensor listing was interrupted before completion.'
        }
    }

    foreach ($warning in $warnings) {
        Write-Warning $warning
    }
    if ($null -ne $pendingFailure) {
        throw $pendingFailure
    }
    return @($records.ToArray() | Sort-Object -Property Name)
}
