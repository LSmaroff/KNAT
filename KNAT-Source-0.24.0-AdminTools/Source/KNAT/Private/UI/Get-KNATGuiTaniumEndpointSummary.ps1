function Get-KNATGuiTaniumEndpointSummary {
    <#
    .SYNOPSIS
        Turns the Tanium records of one computer into the two lines the Endpoint page shows.

    .DESCRIPTION
        For a computer that Connect could not reach. Takes the rows of Get-KNATTaniumEndpoint for
        one name and returns State (Found, NotFound, Failed or None), UserText (when Tanium last
        saw the computer and who used it last) and SystemText (name, IP address, operating
        system, model, serial number). With several matching computers the most recently seen
        one is described and the text says how many matched. Reads the rows only; nothing is
        sent anywhere.
    .PARAMETER Record
        The rows Get-KNATTaniumEndpoint returned for the name.
    .PARAMETER Now
        The current time, for "3 days ago".
    .PARAMETER Separator
        The text between the parts of SystemText.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Record,

        [datetimeoffset]$Now = [datetimeoffset]::Now,

        [string]$Separator = ' | '
    )

    $readValue = {
        param($Row, [string]$Name)
        $property = $Row.PSObject.Properties[$Name]
        if ($null -eq $property -or $null -eq $property.Value) { return '' }
        return ([string]$property.Value).Trim()
    }
    $readSeen = {
        param($Row)
        $property = $Row.PSObject.Properties['LastSeen']
        if ($null -eq $property) { return $null }
        if ($property.Value -is [datetimeoffset]) { return $property.Value }
        if ($property.Value -is [datetime]) { return [datetimeoffset]$property.Value }
        $parsed = [datetimeoffset]::MinValue
        if ($property.Value -is [string] -and [datetimeoffset]::TryParse($property.Value, [System.Globalization.CultureInfo]::InvariantCulture,
                [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$parsed)) {
            return $parsed
        }
        return $null
    }
    $newSummary = {
        param([string]$State, [string]$UserText, [string]$SystemText)
        [pscustomobject]@{ State = $State; UserText = $UserText; SystemText = $SystemText }
    }

    $rows = @($Record | Where-Object { $null -ne $_ -and $null -ne $_.PSObject.Properties['Status'] })
    $found = @($rows | Where-Object { [string]$_.Status -eq 'Found' })
    if ($found.Count -eq 0) {
        if (@($rows | Where-Object { [string]$_.Status -eq 'NotFound' }).Count -gt 0) {
            return & $newSummary 'NotFound' 'Tanium has no computer with this name either. Check the name.' ''
        }
        $failed = @($rows | Where-Object { [string]$_.Status -eq 'Failed' })
        if ($failed.Count -gt 0) {
            $code = & $readValue $failed[0] 'ErrorCode'
            $reason = & $readValue $failed[0] 'ErrorMessage'
            if ($reason.Length -gt 160) { $reason = $reason.Substring(0, 160) + '...' }
            $text = if ($code -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)$') {
                'The Tanium Server did not answer, so KNAT cannot say what Tanium last knew. Open the Tanium tab and select Test Connection.'
            }
            elseif ($code -eq 'KNAT_TANIUM_TOKEN_REJECTED') {
                'Tanium rejected the API key, so KNAT cannot say what Tanium last knew. Enter a new key on the Tanium tab.'
            }
            elseif ($reason.Length -gt 0) {
                'Tanium could not be asked about this computer: {0}' -f $reason
            }
            else {
                'Tanium could not be asked about this computer.'
            }
            return & $newSummary 'Failed' $text ''
        }
        return & $newSummary 'None' '' ''
    }

    # The most recently seen record; a record without a time comes last.
    $chosen = $found[0]
    $chosenSeen = & $readSeen $chosen
    foreach ($candidate in $found) {
        $candidateSeen = & $readSeen $candidate
        if ($null -ne $candidateSeen -and ($null -eq $chosenSeen -or $candidateSeen -gt $chosenSeen)) {
            $chosen = $candidate
            $chosenSeen = $candidateSeen
        }
    }

    $userParts = New-Object 'System.Collections.Generic.List[string]'
    if ($null -eq $chosenSeen) {
        $userParts.Add('Tanium knows this computer, but not when it last saw it.')
    }
    else {
        $age = $Now - $chosenSeen
        $ago = if ($age.TotalMinutes -lt 2) {
            'a moment ago'
        }
        elseif ($age.TotalHours -lt 1) {
            '{0} minutes ago' -f [int][math]::Floor($age.TotalMinutes)
        }
        elseif ($age.TotalHours -lt 2) {
            '1 hour ago'
        }
        elseif ($age.TotalDays -lt 1) {
            '{0} hours ago' -f [int][math]::Floor($age.TotalHours)
        }
        elseif ($age.TotalDays -lt 2) {
            '1 day ago'
        }
        else {
            '{0} days ago' -f [int][math]::Floor($age.TotalDays)
        }
        $userParts.Add(('Tanium last saw it {0} ({1}).' -f $ago, $chosenSeen.ToLocalTime().ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)))
    }
    $lastUser = & $readValue $chosen 'LastLoggedInUser'
    $primaryUser = & $readValue $chosen 'PrimaryUserEmail'
    if ($lastUser.Length -gt 0) {
        $userParts.Add(('Last user: {0}.' -f $lastUser))
    }
    elseif ($primaryUser.Length -gt 0) {
        $userParts.Add(('Primary user: {0}.' -f $primaryUser))
    }
    if ($found.Count -gt 1) {
        $userParts.Add(('{0} computers in Tanium match this name; the most recently seen is shown.' -f $found.Count))
    }

    $systemParts = New-Object 'System.Collections.Generic.List[string]'
    $name = & $readValue $chosen 'Name'
    if ($name.Length -gt 0) { $systemParts.Add($name) }
    $address = & $readValue $chosen 'IPAddress'
    if ($address.Length -gt 0) { $systemParts.Add(('IP {0}' -f $address)) }
    foreach ($field in @('OperatingSystem', 'Model')) {
        $value = & $readValue $chosen $field
        if ($value.Length -gt 0) { $systemParts.Add($value) }
    }
    $serial = & $readValue $chosen 'SerialNumber'
    if ($serial.Length -gt 0) { $systemParts.Add(('serial {0}' -f $serial)) }

    return & $newSummary 'Found' ($userParts.ToArray() -join ' ') ($systemParts.ToArray() -join $Separator)
}
