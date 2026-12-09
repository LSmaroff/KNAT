function ConvertFrom-KNATGuiDRAParameters {
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param (
        [AllowNull()][AllowEmptyString()][string]$Json
    )

    if ([string]::IsNullOrWhiteSpace($Json)) {
        return $null
    }

    try {
        $parsed = ConvertFrom-Json -InputObject $Json -ErrorAction Stop
    }
    catch {
        throw "DRA parameters must be valid JSON. $($_.Exception.Message)"
    }

    # [pscustomobject] in an -is test matches any PSObject-wrapped value, including
    # scalars and (in Windows PowerShell 5.1) whole arrays, and ConvertFrom-Json may
    # unwrap a one-element array. Check the top-level JSON token and the unwrapped
    # base object so only a single JSON object of named values is accepted.
    $baseObject = if ($null -eq $parsed) { $null } else { $parsed.PSObject.BaseObject }
    $isObject = ($baseObject -is [System.Collections.IDictionary]) -or
        ($baseObject -is [System.Management.Automation.PSCustomObject])
    if (-not $Json.TrimStart().StartsWith('{', [System.StringComparison]::Ordinal) -or -not $isObject) {
        throw 'DRA parameters JSON must contain one top-level object of named values and start with {. Comments are not supported.'
    }

    $dictionary = ConvertTo-KNATDictionary -InputObject $parsed
    if ($dictionary -isnot [System.Collections.IDictionary]) {
        throw 'DRA parameters JSON could not be converted to a named-value object.'
    }
    return $dictionary
}
