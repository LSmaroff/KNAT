function Invoke-KNATNativeLdapSearch {
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary[]])]
    param (
        [Parameter(Mandatory)][object]$DomainProfile,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$LdapFilter,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$Properties,
        [ValidateRange(1, 501)][int]$SizeLimit
    )

    Add-Type -AssemblyName System.DirectoryServices.Protocols -ErrorAction Stop

    $connection = $null
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $clientTimeout = [timespan]::FromSeconds($DomainProfile.ClientTimeoutSeconds)
    $serverTimeout = [timespan]::FromSeconds($DomainProfile.ServerTimeLimitSeconds)
    $rows = New-Object 'System.Collections.Generic.List[System.Collections.IDictionary]'
    # LdapConnection stores every search-result value as byte[], and enumerating a
    # DirectoryAttribute returns those raw bytes. Binary attributes are read with
    # GetValues([byte[]]). Every other value is read through the indexer, which decodes
    # UTF-8 text and leaves a value that is not valid UTF-8 as byte[].
    $binaryAttributeNames = @(
        'objectGUID', 'objectSid', 'sIDHistory', 'tokenGroups', 'tokenGroupsGlobalAndUniversal',
        'msExchMailboxGuid', 'msExchArchiveGUID', 'msExchMasterAccountSid', 'msExchMailboxSecurityDescriptor',
        'mS-DS-ConsistencyGuid', 'msDS-GenerationId', 'msDS-AllowedToActOnBehalfOfOtherIdentity',
        'thumbnailPhoto', 'jpegPhoto', 'userCertificate', 'userSMIMECertificate', 'logonHours',
        'nTSecurityDescriptor'
    )

    try {
        # LdapConnection applies its Timeout to the bind. SendRequest also receives
        # the remaining wall-clock budget explicitly, so an LDAP search cannot wait
        # indefinitely inside the legacy synchronous search call.
        $identifier = New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier `
            -ArgumentList @($DomainProfile.Server, $false, $false)
        $connection = New-Object System.DirectoryServices.Protocols.LdapConnection `
            -ArgumentList $identifier
        $connection.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
        $connection.AutoBind = $false
        $connection.SessionOptions.ProtocolVersion = 3
        $connection.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
        $connection.Timeout = $clientTimeout
        $connection.Bind()

        $remaining = $clientTimeout - $stopwatch.Elapsed
        if ($remaining -le [timespan]::Zero) {
            throw "Native LDAP bind exceeded the configured client timeout of $($DomainProfile.ClientTimeoutSeconds) seconds."
        }

        $request = New-Object System.DirectoryServices.Protocols.SearchRequest
        $request.DistinguishedName = $DomainProfile.SearchBase
        $request.Filter = $LdapFilter
        $request.Scope = [System.DirectoryServices.Protocols.SearchScope]::Subtree
        $request.TimeLimit = if ($serverTimeout -lt $remaining) { $serverTimeout } else { $remaining }
        foreach ($property in $Properties) {
            $null = $request.Attributes.Add($property)
        }

        # KNAT requests at most 501 records. One bounded LDAP page supplies enough
        # rows to detect truncation without following a server page cookie.
        # DirectoryControlCollection.Add returns an index; it must not become a row.
        $pageControl = New-Object System.DirectoryServices.Protocols.PageResultRequestControl `
            -ArgumentList $SizeLimit
        $null = $request.Controls.Add($pageControl)

        try {
            $response = [System.DirectoryServices.Protocols.SearchResponse]$connection.SendRequest($request, $remaining)
        }
        catch [System.DirectoryServices.Protocols.LdapException] {
            if ($_.Exception.ErrorCode -eq 85 -or $stopwatch.Elapsed -ge $clientTimeout) {
                throw "Native LDAP search exceeded the configured client timeout of $($DomainProfile.ClientTimeoutSeconds) seconds."
            }
            throw
        }

        foreach ($entry in $response.Entries) {
            $row = [ordered]@{}
            $returnedNames = @($entry.Attributes.AttributeNames | ForEach-Object { [string]$_ })
            $partialNames = New-Object System.Collections.Generic.List[string]
            foreach ($property in $Properties) {
                $values = New-Object System.Collections.Generic.List[object]
                $attribute = $entry.Attributes[$property]
                if ($null -eq $attribute) {
                    # When an attribute has more values than the server's MaxValRange, AD
                    # returns only the first values, named '<name>;range=0-<n>'. Use them
                    # and record the attribute as partial. A range ending in '-*' is complete.
                    $rangePrefix = $property + ';range='
                    foreach ($returnedName in $returnedNames) {
                        if ($returnedName.StartsWith($rangePrefix, [StringComparison]::OrdinalIgnoreCase)) {
                            $attribute = $entry.Attributes[$returnedName]
                            if (-not $returnedName.EndsWith('-*')) { $partialNames.Add($property) }
                            break
                        }
                    }
                }
                if ($null -ne $attribute) {
                    if ($binaryAttributeNames -contains $property) {
                        foreach ($item in $attribute.GetValues([byte[]])) {
                            $values.Add($item)
                        }
                    }
                    else {
                        for ($index = 0; $index -lt $attribute.Count; $index++) {
                            $values.Add($attribute[$index])
                        }
                    }
                }
                $row[$property] = $values.ToArray()
            }
            # LDAP attribute names cannot contain '.', so this key never collides with one.
            # Converters read only the attributes they request and do not see it.
            if ($partialNames.Count -gt 0) {
                $row['KNAT.PartialAttributes'] = $partialNames.ToArray()
            }
            $rows.Add($row)
        }
        return $rows.ToArray()
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $connection) {
            $connection.Dispose()
        }
    }
}
