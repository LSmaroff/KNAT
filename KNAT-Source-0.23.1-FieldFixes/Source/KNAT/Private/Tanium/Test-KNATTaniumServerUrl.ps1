function Test-KNATTaniumServerUrl {
    <#
    .SYNOPSIS
        Checks a Tanium.api.serverUrl value and returns a problem message, or $null when it is
        usable.

    .DESCRIPTION
        An empty value (or $null) is allowed: it means "not configured". A non-empty value must be
        https:// followed by a host name and an optional port, with at most one trailing slash.
        User names, paths, queries, fragments, whitespace and IPv6 literals are refused, so the API
        token can only go to the host the operator configured. Used by the configuration
        validation and again by Get-KNATTaniumApiSettings for configuration objects that were
        changed in memory.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -isnot [string]) {
        return 'Tanium.api.serverUrl must be a text value.'
    }
    if ($Value.Length -eq 0) {
        return $null
    }
    if ($Value -match '\s') {
        return 'Tanium.api.serverUrl must not contain whitespace.'
    }
    if ($Value -notmatch '^https://') {
        return 'Tanium.api.serverUrl must start with https://.'
    }
    if ($Value.Length -gt 255) {
        return 'Tanium.api.serverUrl must be at most 255 characters.'
    }

    $authority = $Value.Substring(8)
    if ($authority.EndsWith('/')) {
        $authority = $authority.Substring(0, $authority.Length - 1)
    }
    if ($authority -match '[@/?#\\]') {
        return 'Tanium.api.serverUrl must not contain a user name, path, query or fragment.'
    }
    $match = [regex]::Match($authority, '^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,251}[A-Za-z0-9])?(?::(\d{1,5}))?$')
    if (-not $match.Success) {
        return 'Tanium.api.serverUrl must be https:// followed by a host name and an optional port, such as https://tanium.example.mil.'
    }
    if ($match.Groups[1].Success) {
        $port = [int]$match.Groups[1].Value
        if ($port -lt 1 -or $port -gt 65535) {
            return 'Tanium.api.serverUrl port must be 1 through 65535.'
        }
    }
    return $null
}
