function Resolve-KNATTaniumApiToken {
    <#
    .SYNOPSIS
        Chooses the Tanium API token for a request and checks its format.

    .DESCRIPTION
        1. -ApiToken given: it is used (TokenSource Parameter).
        2. Otherwise, when the token-persistence gate is open and a token is saved: the saved
           token is loaded (TokenSource Saved). A token saved for another server, or one that
           cannot be decrypted, throws.
        3. Otherwise KNAT_TANIUM_TOKEN_REQUIRED.
        A saved token is ignored, not deleted, while persistence is disabled. The chosen token is
        checked with Test-KNATTaniumApiTokenFormat before any network activity. Only a
        SecureString is returned (in the ApiToken property); there is no session state.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [AllowNull()]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    $tokenSource = 'Parameter'
    $resolved = $ApiToken
    if ($null -eq $resolved -and $Settings.TokenPersistenceAllowed) {
        $resolved = Read-KNATTaniumSavedApiToken -Settings $Settings -SecretRoot $SecretRoot
        $tokenSource = 'Saved'
    }
    if ($null -eq $resolved) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_TOKEN_REQUIRED' -Category 'Authentication' `
                -Message 'A Tanium API token is required. Pass -ApiToken (for example -ApiToken (Read-Host -AsSecureString)), or save a token with Save-KNATTaniumApiToken when Tanium.api.allowTokenPersistence is enabled.')
    }

    $null = Test-KNATTaniumApiTokenFormat -ApiToken $resolved

    $result = [pscustomobject]@{
        ApiToken    = $resolved
        TokenSource = $tokenSource
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ResolvedToken')
    return $result
}
