function Remove-KNATTaniumApiToken {
    <#
    .SYNOPSIS
        Forgets the saved Tanium API token.

    .DESCRIPTION
        Deletes tanium-api-token.json (and a leftover tanium-api-token.json.tmp) from
        %LOCALAPPDATA%\KNAT\Secrets or -SecretRoot. The folder is kept. Works whatever the Tanium
        gates say, because forgetting a token must always be possible, and reports Removed =
        $false when no token was saved. Tanium is not contacted; the token itself stays valid on
        the Tanium Server until it expires or is revoked in the Tanium Console.
    .PARAMETER SecretRoot
        Folder of the saved token. Defaults to %LOCALAPPDATA%\KNAT\Secrets. Must be an absolute
        local path.
    .EXAMPLE
        Remove-KNATTaniumApiToken
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    $secretPath = Get-KNATTaniumSecretPath -SecretRoot $SecretRoot
    $removed = $false
    $hasToken = [IO.File]::Exists($secretPath.Path)
    $hasTemporary = [IO.File]::Exists($secretPath.TemporaryPath)
    $hasExpiry = [IO.File]::Exists($secretPath.ExpiryPath)
    if ($hasToken -or $hasTemporary -or $hasExpiry) {
        if (-not $PSCmdlet.ShouldProcess($secretPath.Path, 'Delete the saved Tanium API token')) {
            return
        }
        if ($hasToken) {
            [IO.File]::Delete($secretPath.Path)
            $removed = $true
        }
        if ($hasTemporary) {
            [IO.File]::Delete($secretPath.TemporaryPath)
        }
        if ($hasExpiry) {
            # The recorded expiry date belongs to the token that is being forgotten.
            [IO.File]::Delete($secretPath.ExpiryPath)
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        Path          = $secretPath.Path
        Removed       = [bool]$removed
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.SavedTokenRemoval')
    return $result
}
