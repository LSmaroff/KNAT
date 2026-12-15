function Read-KNATTaniumSavedApiToken {
    <#
    .SYNOPSIS
        Loads the saved Tanium API token as a SecureString (Windows DPAPI, current user).

    .DESCRIPTION
        Returns $null when no token is saved. The token is refused, not deleted, when it was saved
        for another Tanium.api.serverUrl (KNAT_TANIUM_SAVED_TOKEN_SERVER_MISMATCH), so a
        configuration change never sends a token to another host. A damaged envelope, or one
        that DPAPI cannot decrypt (another user or another computer), gives
        KNAT_TANIUM_SAVED_TOKEN_UNREADABLE. Both messages suggest Remove-KNATTaniumApiToken.
        The caller checks the token-persistence gate first.
    #>
    [CmdletBinding()]
    [OutputType([System.Security.SecureString])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    $secretPath = Get-KNATTaniumSecretPath -SecretRoot $SecretRoot
    if (-not [IO.File]::Exists($secretPath.Path)) {
        return $null
    }

    $unreadableMessage = 'The saved Tanium API token cannot be read. It may have been saved by another Windows account or on another computer, or the file is damaged. Forget it with Remove-KNATTaniumApiToken and save the token again.'
    $envelope = $null
    try {
        $envelope = Read-KNATJsonFile -Path $secretPath.Path -RequireObject
    }
    catch {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SAVED_TOKEN_UNREADABLE' -Category 'Authentication' -Message $unreadableMessage)
    }
    if ([string]$envelope['SchemaVersion'] -ne '1.0' -or
        [string]$envelope['Protection'] -ne 'DPAPI-CurrentUser' -or
        $envelope['ServerUrl'] -isnot [string] -or
        $envelope['EncryptedToken'] -isnot [string] -or
        [string]::IsNullOrWhiteSpace([string]$envelope['EncryptedToken'])) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SAVED_TOKEN_UNREADABLE' -Category 'Authentication' -Message $unreadableMessage)
    }

    if (-not [string]::Equals([string]$envelope['ServerUrl'], [string]$Settings.ServerUrl, [StringComparison]::OrdinalIgnoreCase)) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SAVED_TOKEN_SERVER_MISMATCH' -Category 'Configuration' `
                -Message 'The saved Tanium API token was saved for another Tanium server, so KNAT does not send it to the configured server. Forget it with Remove-KNATTaniumApiToken and save the token for this server.')
    }

    try {
        # Without -Key, ConvertTo-SecureString decrypts with DPAPI for the current user.
        $secure = ConvertTo-SecureString -String ([string]$envelope['EncryptedToken']) -ErrorAction Stop
    }
    catch {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SAVED_TOKEN_UNREADABLE' -Category 'Authentication' -Message $unreadableMessage)
    }
    $secure.MakeReadOnly()
    return $secure
}
