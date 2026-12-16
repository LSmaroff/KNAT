#Requires -Version 5.1
<#
.SYNOPSIS
    Operator-run live smoke test of the KNAT Tanium Gateway commands against a real Tanium Server.

.DESCRIPTION
    This script contacts the Tanium Server named by -ServerUrl. It is never run by the Pester
    suite or the self-tests. Run it only on an authorized workstation, with a token bound to a
    read-only persona, and only when you are allowed to query that server.

    It builds an in-memory configuration from KNAT's shipped defaults with the Tanium settings
    taken from its parameters. It never reads or writes knat.user.json. Operation records and the
    text report go to -OperationRoot, which must be a local folder outside Documents\KNAT and
    outside this source tree.

    Steps (each reports PASS, FAIL or INFO):
      1. Environment: PowerShell version, TLS settings, proxy for the server.
      2. Client certificate (SmartCard mode): eligible certificates and the one used.
      3. Test-KNATTaniumConnection: server time, user, persona.
      4. Schema checks (read-only introspection) for the fields and arguments KNAT relies on.
      5. Get-KNATTaniumEndpoint for the short name, the FQDN, upper case and lower case.
      6. Get-KNATTaniumInstalledApplication, unfiltered and with -NameFilter 'Tanium'.
      7. Get-KNATTaniumComputerGroup: list, exact lookup, missing group, membership.
      8. Only with -IncludeLiveQuestion and a typed YES: one live question for the test computer.

    Documentation\TANIUM-GATEWAY.md section 15 lists what each step confirms.

.EXAMPLE
    .\Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1 -ServerUrl https://tanium.example.mil -OperationRoot C:\Temp\KnatTaniumSmoke -AcknowledgeTaniumContact -ClientCertificateMode SmartCard
#>
[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [string]$ServerUrl,

    [Parameter(Mandatory)]
    [string]$OperationRoot,

    [Parameter(Mandatory)]
    [switch]$AcknowledgeTaniumContact,

    [ValidateSet('None', 'SmartCard')]
    [string]$ClientCertificateMode = 'None',

    [ValidatePattern('^[0-9A-Fa-f]{40}$')]
    [string]$ClientCertificateThumbprint,

    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$')]
    [string]$TestComputerName = $env:COMPUTERNAME,

    [switch]$IncludeLiveQuestion,

    [ValidateLength(1, 128)]
    [string]$LiveQuestionSensor = 'Computer Name',

    [System.Security.SecureString]$ApiToken
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $AcknowledgeTaniumContact) {
    throw 'Pass -AcknowledgeTaniumContact to confirm that this script may contact the Tanium Server.'
}

$packageRoot = [IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '..\..'))
$manifestPath = Join-Path -Path $packageRoot -ChildPath 'Source\KNAT\KNAT.psd1'

# The operation root must be absolute, local, and outside Documents\KNAT and the source tree.
if (-not [IO.Path]::IsPathRooted($OperationRoot) -or $OperationRoot.StartsWith('\\')) {
    throw '-OperationRoot must be an absolute path on a local drive.'
}
$operationRootFull = [IO.Path]::GetFullPath($OperationRoot).TrimEnd('\')
$isInside = {
    param([string]$Path, [string]$Parent)
    $parentFull = [IO.Path]::GetFullPath($Parent).TrimEnd('\')
    return ([string]::Equals($Path, $parentFull, [StringComparison]::OrdinalIgnoreCase) -or
        $Path.StartsWith($parentFull + '\', [StringComparison]::OrdinalIgnoreCase))
}
$knatDataRoot = Join-Path -Path ([Environment]::GetFolderPath('MyDocuments')) -ChildPath 'KNAT'
if ((& $isInside $operationRootFull $knatDataRoot) -or (& $isInside $operationRootFull $packageRoot)) {
    throw "-OperationRoot must be outside $knatDataRoot and outside the KNAT source tree."
}
$null = New-Item -Path $operationRootFull -ItemType Directory -Force

# Reuse KNAT when this tree's copy is already loaded (TaniumSmokeScript.Tests.ps1 runs this script
# with the HTTP seam mocked); otherwise load this tree's copy.
$module = Get-Module -Name KNAT
$moduleRoot = [IO.Path]::GetFullPath((Join-Path -Path $packageRoot -ChildPath 'Source\KNAT')).TrimEnd('\')
if ($null -eq $module -or -not [string]::Equals([IO.Path]::GetFullPath($module.ModuleBase).TrimEnd('\'), $moduleRoot, [StringComparison]::OrdinalIgnoreCase)) {
    Import-Module -Name $manifestPath -Force
    $module = Get-Module -Name KNAT
}

$report = New-Object System.Collections.Generic.List[string]
$counts = @{ PASS = 0; FAIL = 0; INFO = 0 }
$write = {
    param([string]$Result, [string]$Step, [string]$Text)
    $line = '[{0}] {1}: {2}' -f $Result, $Step, $Text
    $counts[$Result]++
    $report.Add($line)
    Write-Host $line
}
$describeError = {
    param($ErrorRecord)
    $id = [string]$ErrorRecord.FullyQualifiedErrorId
    $message = [string]$ErrorRecord.Exception.Message
    return ('{0} {1}' -f ($id -split ',')[0], $message).Trim()
}

# Asks for the Tanium API token, hidden. Pasting works (Ctrl+V or a right-click in the console
# window), but some consoles do not paste into a hidden prompt, so an empty answer offers the
# token on the clipboard: one token-... value is used and the clipboard is then cleared. The
# token is never shown or written; only the number of characters received is shown.
$readTaniumToken = {
    $prompt = 'Tanium API token (paste with Ctrl+V or a right-click; it stays hidden. Press Enter on an empty line to use the token on the clipboard)'
    $typed = Read-Host -Prompt $prompt -AsSecureString
    if ($null -ne $typed -and $typed.Length -gt 0) {
        Write-Host ('Received {0} characters.' -f $typed.Length)
        return $typed
    }
    $clipboardText = $null
    try { $clipboardText = [string](Get-Clipboard -Raw -ErrorAction Stop) } catch { $clipboardText = $null }
    $candidate = if ($null -ne $clipboardText) { $clipboardText.Trim() } else { '' }
    $clipboardText = $null
    if ($candidate -notmatch '^token-\S+$') {
        $candidate = $null
        throw 'No Tanium API token was entered, and the clipboard does not hold one (copy the token-... value and try again).'
    }
    $fromClipboard = New-Object System.Security.SecureString
    foreach ($character in $candidate.ToCharArray()) { $fromClipboard.AppendChar($character) }
    $fromClipboard.MakeReadOnly()
    $candidate = $null
    try { Set-Clipboard -Value $null -ErrorAction Stop; $cleared = 'the clipboard was cleared' } catch { $cleared = 'clear the clipboard yourself' }
    Write-Host ('Used the token on the clipboard ({0} characters); {1}.' -f $fromClipboard.Length, $cleared)
    return $fromClipboard
}

if ($null -eq $ApiToken) {
    $ApiToken = & $readTaniumToken
}

# In-memory configuration: shipped defaults plus this run's Tanium settings. The user and
# last-valid paths point into the operation root and are never written.
$unusedConfigRoot = Join-Path -Path $operationRootFull -ChildPath 'config-not-used'
$configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $unusedConfigRoot 'knat.user.json') `
    -LastValidConfigurationPath (Join-Path $unusedConfigRoot 'knat.last-valid.json') -DoNotUpdateLastValid
$taniumSection = $configuration.EffectiveConfiguration['Tanium']
$taniumSection['enabled'] = $true
$apiSection = $taniumSection['api']
$apiSection['enabled'] = $true
$apiSection['serverUrl'] = $ServerUrl
$apiSection['clientCertificateMode'] = $ClientCertificateMode
$apiSection['clientCertificateThumbprint'] = if ($ClientCertificateThumbprint) { $ClientCertificateThumbprint.ToUpperInvariant() } else { '' }
$apiSection['allowTokenPersistence'] = $false
$apiSection['allowLiveQuestions'] = $false

$common = @{
    Configuration = $configuration
    ApiToken      = $ApiToken
    SecretRoot    = (Join-Path -Path $operationRootFull -ChildPath 'no-saved-token')
}
$recorded = @{ OperationRoot = $operationRootFull }
$started = Get-Date

# 1. Environment
$protocolBefore = [Net.ServicePointManager]::SecurityProtocol
& $write 'INFO' '1 Environment' ('PowerShell {0} {1}; SecurityProtocol before the first request: {2}' -f $PSVersionTable.PSEdition, $PSVersionTable.PSVersion, $protocolBefore)
try {
    $serverUri = [Uri]$ServerUrl
    $proxy = [Net.WebRequest]::GetSystemWebProxy().GetProxy($serverUri)
    # Windows PowerShell returns the server URI itself and PowerShell 7 returns null when there is no proxy.
    $proxyText = if ($null -eq $proxy -or $proxy -eq $serverUri) { 'none (direct connection)' } else { [string]$proxy }
    & $write 'INFO' '1 Environment' "Proxy for $($serverUri.Host): $proxyText"
}
catch {
    & $write 'FAIL' '1 Environment' ("The server URL could not be read: {0}" -f (& $describeError $_))
}

# 2. Client certificate
$certificate = $null
if ($ClientCertificateMode -eq 'SmartCard') {
    try {
        $candidates = @(Get-KNATTaniumClientCertificate -Configuration $configuration)
        & $write 'INFO' '2 Certificate' ("{0} eligible certificate(s): {1}" -f $candidates.Count, (($candidates | ForEach-Object { '{0} ({1})' -f $_.Subject, $_.Thumbprint }) -join '; '))
        $certificate = & $module {
            param($Configuration)
            $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
            Resolve-KNATTaniumClientCertificate -Settings $settings
        } $configuration
        if ($null -ne $certificate) {
            & $write 'PASS' '2 Certificate' ("Using {0} ({1}), valid until {2:yyyy-MM-dd}" -f $certificate.Subject, $certificate.Thumbprint, $certificate.NotAfter)
            $common['ClientCertificate'] = $certificate
        }
        else {
            & $write 'FAIL' '2 Certificate' 'No certificate was chosen.'
        }
    }
    catch {
        & $write 'FAIL' '2 Certificate' (& $describeError $_)
    }
    & $write 'INFO' '2 Certificate' 'Note by hand whether a PIN prompt appeared, where, and how many times during this run.'
}
else {
    & $write 'INFO' '2 Certificate' 'ClientCertificateMode None: no client certificate is presented.'
}

# 3. Connection
$connected = $false
try {
    $connection = Test-KNATTaniumConnection @common
    $text = 'State={0}; Server={1}; ServerTime={2}; User={3}; Persona={4}; DefaultPersona={5}; LatencyMs={6}' -f `
        $connection.State, $connection.Server, $connection.ServerTime, $connection.UserName, $connection.PersonaName, $connection.DefaultPersona, $connection.LatencyMs
    if ($connection.Succeeded) {
        $connected = $true
        & $write 'PASS' '3 Connection' $text
    }
    else {
        & $write 'FAIL' '3 Connection' ('{0}; {1} {2}' -f $text, $connection.ErrorCode, $connection.ErrorMessage)
    }
    foreach ($warning in @($connection.Warnings)) {
        & $write 'INFO' '3 Connection' $warning
    }
}
catch {
    & $write 'FAIL' '3 Connection' (& $describeError $_)
}
& $write 'INFO' '1 Environment' ('SecurityProtocol after the first request: {0}' -f [Net.ServicePointManager]::SecurityProtocol)

if (-not $connected) {
    & $write 'INFO' 'Stop' 'The connection test failed, so the remaining steps were not run.'
}
else {
    # 4. Schema checks
    $schemaQuery = {
        param([string]$QueryName, [System.Collections.IDictionary]$Variables)
        & $module {
            param($Configuration, $QueryName, $Variables, $Token, $Certificate)
            $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
            $parameters = @{ Settings = $settings; QueryName = $QueryName; ApiToken = $Token }
            if ($null -ne $Variables) { $parameters['Variables'] = $Variables }
            if ($null -ne $Certificate) { $parameters['ClientCertificate'] = $Certificate }
            (Invoke-KNATTaniumGraphQL @parameters).Data
        } $configuration $QueryName $Variables $ApiToken $certificate
    }
    $typeInfo = {
        param([string]$TypeName)
        $data = & $schemaQuery 'KnatSchemaType' @{ typeName = $TypeName }
        return $data.schemaType
    }
    $namedType = {
        param($TypeReference)
        $current = $TypeReference
        while ($null -ne $current -and [string]::IsNullOrEmpty([string]$current.name) -and $null -ne $current.PSObject.Properties['ofType']) {
            $current = $current.ofType
        }
        if ($null -eq $current) { return $null }
        return [string]$current.name
    }
    try {
        $endpointType = & $typeInfo 'Endpoint'
        $endpointFields = @($endpointType.fields | ForEach-Object { [string]$_.name })
        $wanted = @('id', 'computerID', 'name', 'domainName', 'serialNumber', 'manufacturer', 'model', 'chassisType',
            'isVirtual', 'isEncrypted', 'ipAddress', 'macAddresses', 'eidFirstSeen', 'eidLastSeen', 'os',
            'primaryUser', 'lastLoggedInUser', 'installedApplications', 'sensorReadings')
        $missing = @($wanted | Where-Object { $endpointFields -notcontains $_ })
        if ($missing.Count -eq 0) {
            & $write 'PASS' '4 Schema' 'Endpoint has every field KNAT requests.'
        }
        else {
            & $write 'FAIL' '4 Schema' ('Endpoint lacks: {0}' -f ($missing -join ', '))
        }

        $filterType = & $typeInfo 'EndpointFieldFilter'
        $filterFields = @($filterType.inputFields | ForEach-Object { [string]$_.name })
        & $write 'INFO' '4 Schema' ('EndpointFieldFilter input fields: {0}. any={1}; or={2}; memberOf={3}' -f ($filterFields -join ', '),
            ($filterFields -contains 'any'), ($filterFields -contains 'or'), ($filterFields -contains 'memberOf'))

        $cursorType = & $typeInfo 'Cursor'
        if ($null -ne $cursorType) { & $write 'PASS' '4 Schema' 'The Cursor type exists.' }
        else { & $write 'FAIL' '4 Schema' 'The Cursor type does not exist.' }

        $queryFields = @((& $schemaQuery 'KnatSchemaQueryArguments' $null).schemaType.fields)
        $endpointsField = @($queryFields | Where-Object { $_.name -eq 'endpoints' })[0]
        $argumentText = @($endpointsField.args | ForEach-Object { '{0}:{1}' -f $_.name, (& $namedType $_.type) }) -join ', '
        & $write 'INFO' '4 Schema' "endpoints arguments: $argumentText"
        $sourceArgument = @($endpointsField.args | Where-Object { $_.name -eq 'source' })[0]
        if ($null -ne $sourceArgument) {
            $sourceType = & $typeInfo (& $namedType $sourceArgument.type)
            $tsField = @($sourceType.inputFields | Where-Object { $_.name -eq 'ts' })[0]
            if ($null -ne $tsField) {
                $tsType = & $typeInfo (& $namedType $tsField.type)
                $tsFields = @($tsType.inputFields | ForEach-Object { [string]$_.name })
                & $write 'INFO' '4 Schema' ('source.ts input fields: {0}. expectedCount={1}; stableWaitTime={2}; maxWaitTime={3}; maxAge={4}' -f ($tsFields -join ', '),
                    ($tsFields -contains 'expectedCount'), ($tsFields -contains 'stableWaitTime'), ($tsFields -contains 'maxWaitTime'), ($tsFields -contains 'maxAge'))
            }
            else {
                & $write 'FAIL' '4 Schema' 'The endpoints source argument has no ts field.'
            }
        }
        else {
            & $write 'FAIL' '4 Schema' 'The endpoints query has no source argument.'
        }

        $groupType = & $typeInfo 'ComputerGroup'
        & $write 'INFO' '4 Schema' ('ComputerGroup fields: {0}' -f (@($groupType.fields | ForEach-Object { [string]$_.name }) -join ', '))
    }
    catch {
        & $write 'INFO' '4 Schema' ("Introspection failed ({0}). Check the same types in the Console's Gateway Documentation Explorer." -f (& $describeError $_))
    }

    # 5. Endpoint lookup with different spellings of the name
    $fqdn = $null
    $shortName = ($TestComputerName -split '\.')[0]
    foreach ($label in @('short name', 'FQDN', 'upper case', 'lower case')) {
        $name = switch ($label) {
            'short name' { $shortName }
            'FQDN' { if ($fqdn) { $fqdn } elseif ($env:USERDNSDOMAIN) { "$shortName.$($env:USERDNSDOMAIN)".ToLowerInvariant() } else { $null } }
            'upper case' { $shortName.ToUpperInvariant() }
            'lower case' { $shortName.ToLowerInvariant() }
        }
        if (-not $name) {
            & $write 'INFO' '5 Endpoint' "Skipped the $label lookup: no DNS domain is known."
            continue
        }
        try {
            $rows = @(Get-KNATTaniumEndpoint -ComputerName $name @common @recorded -WarningVariable endpointWarnings -WarningAction SilentlyContinue)
            foreach ($row in $rows) {
                $text = "$label '$name': Status=$($row.Status); MatchType=$($row.MatchType); TaniumName=$($row.Name); LastSeen=$($row.LastSeen)"
                if (@($row.UnavailableFields).Count -gt 0) { $text += '; UnavailableFields=' + (@($row.UnavailableFields) -join ',') }
                if ($row.Status -eq 'Found') {
                    if (-not $fqdn -and ([string]$row.Name).Contains('.')) { $fqdn = [string]$row.Name }
                    & $write 'PASS' '5 Endpoint' $text
                }
                else {
                    & $write 'INFO' '5 Endpoint' ("{0}; {1} {2}" -f $text, $row.ErrorCode, $row.ErrorMessage)
                }
            }
            foreach ($warning in @($endpointWarnings)) { & $write 'INFO' '5 Endpoint' ([string]$warning) }
        }
        catch {
            & $write 'FAIL' '5 Endpoint' ("$label '$name': {0}" -f (& $describeError $_))
        }
    }
    & $write 'INFO' '5 Endpoint' 'Compare the results above: they show whether Tanium stores short names or FQDNs and whether matching is case-sensitive.'

    # 6. Installed applications
    try {
        $applications = @(Get-KNATTaniumInstalledApplication -ComputerName $shortName -MaximumResults 10 @common @recorded -WarningAction SilentlyContinue)
        & $write 'PASS' '6 Applications' ('{0} row(s), first: {1}' -f $applications.Count, (@($applications | Select-Object -First 3 | ForEach-Object { "$($_.Name) $($_.Version)" }) -join '; '))
    }
    catch {
        & $write 'FAIL' '6 Applications' (& $describeError $_)
    }
    try {
        $filtered = @(Get-KNATTaniumInstalledApplication -ComputerName $shortName -NameFilter 'Tanium' -MaximumResults 10 @common @recorded -WarningVariable applicationWarnings -WarningAction SilentlyContinue)
        $clientSide = @($applicationWarnings | Where-Object { ([string]$_) -match 'KNAT_TANIUM_CLIENT_FILTER' }).Count -gt 0
        & $write 'PASS' '6 Applications' ("NameFilter 'Tanium': {0} row(s); server-side filter accepted: {1}" -f $filtered.Count, (-not $clientSide))
    }
    catch {
        & $write 'FAIL' '6 Applications' ("NameFilter 'Tanium': {0}" -f (& $describeError $_))
    }

    # 7. Computer groups
    $groupNames = @()
    try {
        $groups = @(Get-KNATTaniumComputerGroup -MaximumResults 10 @common @recorded -WarningAction SilentlyContinue)
        $groupNames = @($groups | ForEach-Object { [string]$_.Name })
        & $write 'PASS' '7 Groups' ('{0} group(s): {1}' -f $groups.Count, ($groupNames -join '; '))
    }
    catch {
        & $write 'FAIL' '7 Groups' (& $describeError $_)
    }
    if ($groupNames.Count -gt 0) {
        try {
            $exact = @(Get-KNATTaniumComputerGroup -Name $groupNames[0] @common @recorded -WarningAction SilentlyContinue)
            $result = if ($exact.Count -eq 1) { 'PASS' } else { 'FAIL' }
            & $write $result '7 Groups' ("Exact lookup of '{0}' returned {1} row(s)." -f $groupNames[0], $exact.Count)
        }
        catch {
            & $write 'FAIL' '7 Groups' ("Exact lookup: {0}" -f (& $describeError $_))
        }
    }
    $missingGroup = 'KNAT-Smoke-No-Such-Group-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    try {
        $none = @(Get-KNATTaniumComputerGroup -Name $missingGroup @common @recorded -WarningVariable groupWarnings -WarningAction SilentlyContinue)
        & $write 'INFO' '7 Groups' ("Lookup of a missing group returned {0} row(s); warnings: {1}" -f $none.Count, (@($groupWarnings | ForEach-Object { [string]$_ }) -join ' | '))
    }
    catch {
        & $write 'INFO' '7 Groups' ("Lookup of a missing group raised: {0}" -f (& $describeError $_))
    }
    if ($groupNames.Count -gt 0) {
        try {
            $membership = @(Get-KNATTaniumComputerGroup -ComputerName $shortName -GroupName $groupNames @common @recorded -WarningAction SilentlyContinue)
            & $write 'PASS' '7 Groups' ('Membership of {0}: {1}' -f $shortName, (@($membership | ForEach-Object { '{0}={1}' -f $_.GroupName, $_.IsMember }) -join '; '))
            & $write 'INFO' '7 Groups' 'Compare this membership with the Tanium Console.'
        }
        catch {
            & $write 'FAIL' '7 Groups' ("Membership: {0}" -f (& $describeError $_))
        }
    }

    # 8. Live question (optional, confirmed)
    if ($IncludeLiveQuestion) {
        $answer = Read-Host -Prompt "Ask '$LiveQuestionSensor' of $shortName as a live Tanium question? The endpoint runs the sensor. Type YES to continue"
        if ($answer -ceq 'YES') {
            $apiSection['allowLiveQuestions'] = $true
            $apiSection['liveQuestion']['sensorAllowList'] = @($LiveQuestionSensor)
            $questionStarted = Get-Date
            try {
                $answers = @(Invoke-KNATTaniumQuestion -ComputerName $shortName -Sensor $LiveQuestionSensor -Confirm:$false @common @recorded -WarningVariable questionWarnings -WarningAction SilentlyContinue)
                $elapsed = [int]((Get-Date) - $questionStarted).TotalSeconds
                foreach ($row in $answers) {
                    $text = 'Status={0}; Value={1}; Complete={2}; TimedOut={3}; Responded={4}/{5} ({6}%); {7}s' -f $row.Status, $row.ValueText,
                        $row.CollectionComplete, $row.TimedOut, $row.RespondedTotal, $row.ExpectedTotal, $row.RespondedPercentage, $elapsed
                    $result = if ($row.Status -eq 'Responded') { 'PASS' } else { 'INFO' }
                    & $write $result '8 Live question' $text
                }
                foreach ($warning in @($questionWarnings)) { & $write 'INFO' '8 Live question' ([string]$warning) }
            }
            catch {
                & $write 'FAIL' '8 Live question' (& $describeError $_)
            }
            finally {
                $apiSection['allowLiveQuestions'] = $false
            }
            & $write 'INFO' '8 Live question' "The question now appears in the Tanium Console's question history; check that only one was issued."
        }
        else {
            & $write 'INFO' '8 Live question' 'Not confirmed; no question was asked.'
        }
    }
    else {
        & $write 'INFO' '8 Live question' 'Not requested (-IncludeLiveQuestion).'
    }
}

& $write 'INFO' 'Not tested' 'Redirect (3xx) refusal, busy (503) retry, token expiry, and PowerShell module-logging content are covered only by the unit tests.'
$summary = 'Finished in {0}s: {1} PASS, {2} FAIL, {3} INFO. Operation records: {4}' -f [int]((Get-Date) - $started).TotalSeconds,
    $counts.PASS, $counts.FAIL, $counts.INFO, $operationRootFull
$report.Add($summary)
Write-Host $summary

# The report must never hold a token. Tanium API tokens start with 'token-'.
$reportText = $report -join [Environment]::NewLine
if ($reportText -match 'token-[A-Za-z0-9]{6,}') {
    Write-Warning 'The report contained text shaped like a Tanium API token, so it was not written to disk.'
}
else {
    $reportPath = Join-Path -Path $operationRootFull -ChildPath ('tanium-smoke-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
    [IO.File]::WriteAllText($reportPath, $reportText + [Environment]::NewLine, (New-Object Text.UTF8Encoding($false)))
    Write-Host "Report: $reportPath"
}
