function Test-KNATTaniumApiTokenFormat {
    <#
    .SYNOPSIS
        Checks that a SecureString looks like a Tanium API token, without making it a string.

    .DESCRIPTION
        The value must be 16 through 512 characters, start with token- and contain only
        A-Z, a-z, 0-9 and . _ ~ + / = -. The characters are read one at a time from a BSTR as
        16-bit codes; no managed string is created, and the BSTR is zeroed and freed in finally.
        The character rule also rules out CR, LF and spaces (header injection). The documented
        examples are token- followed by hexadecimal; the wider alphabet and the length bounds are
        a KNAT choice. A failure throws KNAT_TANIUM_TOKEN_FORMAT and never repeats the value.
        Returns $true when the format is acceptable.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)]
        [AllowNull()]
        [System.Security.SecureString]$ApiToken
    )

    $formatMessage = 'The value is not a Tanium API token. It must start with token-, be 16 through 512 characters long and contain only letters, digits and . _ ~ + / = -.'
    if ($null -eq $ApiToken -or $ApiToken.Length -lt 16 -or $ApiToken.Length -gt 512) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_TOKEN_FORMAT' -Category 'Validation' -Message $formatMessage)
    }

    # 't', 'o', 'k', 'e', 'n', '-'
    $prefix = @(116, 111, 107, 101, 110, 45)
    $valid = $true
    $pointer = [IntPtr]::Zero
    try {
        $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($ApiToken)
        for ($index = 0; $index -lt $ApiToken.Length; $index++) {
            $code = [int][Runtime.InteropServices.Marshal]::ReadInt16($pointer, 2 * $index)
            if ($index -lt $prefix.Count) {
                if ($code -ne $prefix[$index]) {
                    $valid = $false
                    break
                }
                continue
            }
            $allowed = ($code -ge 65 -and $code -le 90) -or
                ($code -ge 97 -and $code -le 122) -or
                ($code -ge 48 -and $code -le 57) -or
                $code -eq 46 -or $code -eq 95 -or $code -eq 126 -or
                $code -eq 43 -or $code -eq 47 -or $code -eq 61 -or $code -eq 45
            if (-not $allowed) {
                $valid = $false
                break
            }
        }
    }
    finally {
        if ($pointer -ne [IntPtr]::Zero) {
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
        }
        $code = 0
    }

    if (-not $valid) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_TOKEN_FORMAT' -Category 'Validation' -Message $formatMessage)
    }
    return $true
}
