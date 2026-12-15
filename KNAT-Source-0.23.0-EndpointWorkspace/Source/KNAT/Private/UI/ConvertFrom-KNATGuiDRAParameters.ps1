function ConvertFrom-KNATGuiDRAParameters {
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param (
        [AllowNull()][AllowEmptyString()][string]$Json
    )

    if ([string]::IsNullOrWhiteSpace($Json)) {
        return $null
    }

    # PowerShell 7 turns ISO 8601 text into [datetime] values (an offset becomes local
    # time). -DateKind String (PowerShell 7.5 and later) keeps the text. Windows PowerShell
    # 5.1 has no -DateKind and keeps the text, so both hosts store what the operator typed.
    $convertParameters = @{
        InputObject = $Json
        ErrorAction = 'Stop'
    }
    if ((Get-Command -Name ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
        $convertParameters['DateKind'] = 'String'
    }
    try {
        $parsed = ConvertFrom-Json @convertParameters
    }
    catch {
        # Windows PowerShell 5.1 copies the parsed text into its message; keep only the reason.
        throw "DRA parameters must be valid JSON. $(ConvertTo-KNATSafeJsonErrorDetail -Message $_.Exception.Message -Content $Json)"
    }

    # [pscustomobject] in an -is test matches any PSObject-wrapped value, including
    # scalars and (in Windows PowerShell 5.1) whole arrays, and ConvertFrom-Json may
    # unwrap a one-element array. Check the top-level JSON token and the unwrapped
    # base object so only a single JSON object of named values is accepted.
    $baseObject = if ($null -eq $parsed) { $null } else { $parsed.PSObject.BaseObject }
    $isObject = ($baseObject -is [System.Collections.IDictionary]) -or
        ($baseObject -is [System.Management.Automation.PSCustomObject])
    if (-not $Json.TrimStart().StartsWith('{', [System.StringComparison]::Ordinal) -or -not $isObject) {
        throw 'DRA parameters JSON must contain one top-level object of named values and start with {. Comments before the opening { are not supported.'
    }

    $dictionary = ConvertTo-KNATDictionary -InputObject $parsed
    if ($dictionary -isnot [System.Collections.IDictionary]) {
        throw 'DRA parameters JSON could not be converted to a named-value object.'
    }
    return $dictionary
}
