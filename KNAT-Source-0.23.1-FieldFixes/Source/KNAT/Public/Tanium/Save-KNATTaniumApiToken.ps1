function Save-KNATTaniumApiToken {
    <#
    .SYNOPSIS
        Saves a Tanium API token for the current Windows user, encrypted with DPAPI.

    .DESCRIPTION
        Requires the Tanium API gate, Tanium.api.allowTokenPersistence set to true (shipped
        false) and a configured Tanium.api.serverUrl. The token format is checked; Tanium is not
        contacted. The token is encrypted with Windows DPAPI for the current user and saved, bound
        to the configured server URL, in %LOCALAPPDATA%\KNAT\Secrets\tanium-api-token.json (or
        -SecretRoot); the file is readable by the current user only. An existing saved token is
        replaced. The token is never written to configuration, logs, operation records or support
        bundles.

        DPAPI protects the token against other Windows users and offline copies of the file, not
        against programs that run as the same user. Forget the token with
        Remove-KNATTaniumApiToken.
    .PARAMETER ApiToken
        The Tanium API token (token-...) as a SecureString.
    .PARAMETER Configuration
        A KNAT.Configuration object or an effective configuration dictionary. Defaults to
        Get-KNATConfiguration.
    .PARAMETER SecretRoot
        Folder for the saved token. Defaults to %LOCALAPPDATA%\KNAT\Secrets. Must be an absolute
        local path.
    .EXAMPLE
        Save-KNATTaniumApiToken -ApiToken (Read-Host -AsSecureString -Prompt 'Tanium API token')
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [object]$Configuration,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    if ($null -eq $Configuration) {
        $Configuration = Get-KNATConfiguration
    }
    $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
    Assert-KNATTaniumApiGate -Settings $settings -TokenPersistence
    $null = Test-KNATTaniumApiTokenFormat -ApiToken $ApiToken
    $secretPath = Get-KNATTaniumSecretPath -SecretRoot $SecretRoot

    if (-not $PSCmdlet.ShouldProcess($secretPath.Path, "Save the Tanium API token for $($settings.ServerHost), encrypted with Windows DPAPI for the current user")) {
        return
    }
    return Write-KNATTaniumSavedApiToken -Settings $settings -ApiToken $ApiToken -SecretRoot $SecretRoot
}
