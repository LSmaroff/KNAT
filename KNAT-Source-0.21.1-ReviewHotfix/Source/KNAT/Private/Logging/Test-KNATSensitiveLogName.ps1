function Test-KNATSensitiveLogName {
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    # Long, distinctive terms match anywhere in the name, so compounds and plurals such as
    # adminpassword, clientsecret, apitoken, and Cookies stay redacted.
    $normalizedName = ($Name -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
    $sensitiveTerms = @(
        'password', 'passphrase', 'smartcardpin', 'pincode', 'token', 'secret',
        'credential', 'recoverykey', 'recoverypassword', 'privatekey',
        'apikey', 'accesskey', 'authorization', 'cookie'
    )
    foreach ($sensitiveTerm in $sensitiveTerms) {
        if ($normalizedName.IndexOf($sensitiveTerm, [StringComparison]::Ordinal) -ge 0) {
            return $true
        }
    }

    # 'pin' is too short to match anywhere (mapping, Ping, DesktopInteract, SleepInProgress,
    # Shipping), so it matches only as a whole word (PIN, PINs, Pin, Pins) or at the end of
    # the name (userpin, userpins).
    if ($normalizedName.EndsWith('pin', [StringComparison]::Ordinal) -or
        $normalizedName.EndsWith('pins', [StringComparison]::Ordinal)) {
        return $true
    }
    # Words: an all-caps plural (PINs), an all-caps run (PIN in PINSetting), a capitalized or
    # lowercase word, or digits.
    foreach ($match in [regex]::Matches($Name, '[A-Z]{2,}s(?![a-z])|[A-Z]+(?![a-z])|[A-Z]?[a-z]+|[0-9]+')) {
        $word = $match.Value.ToLowerInvariant()
        if ($word -eq 'pin' -or $word -eq 'pins') {
            return $true
        }
    }

    return $false
}
