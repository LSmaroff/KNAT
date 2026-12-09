function Test-KNATSensitiveLogName {
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    $normalizedName = ($Name -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
    $sensitiveSuffixes = @(
        'password', 'passphrase', 'smartcardpin', 'pin', 'token', 'secret',
        'credential', 'recoverykey', 'recoverypassword', 'privatekey',
        'apikey', 'accesskey', 'authorization', 'cookie'
    )

    foreach ($sensitiveTerm in $sensitiveSuffixes) {
        if ($normalizedName.IndexOf($sensitiveTerm, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            return $true
        }
    }

    return $false
}
