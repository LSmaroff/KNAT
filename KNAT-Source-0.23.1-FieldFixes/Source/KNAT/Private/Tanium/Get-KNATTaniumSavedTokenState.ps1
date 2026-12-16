function Get-KNATTaniumSavedTokenState {
    <#
    .SYNOPSIS
        Reports whether a saved Tanium API token exists and could be used, without decrypting it.

    .DESCRIPTION
        Reads only the envelope metadata (SchemaVersion, Protection, ServerUrl, SavedAt). The
        encrypted token is never decrypted here. State:
        - None: no saved token.
        - IgnoredPersistenceDisabled: a token is saved, but the token-persistence gate is closed,
          so it is not used (it is not deleted either).
        - Unreadable: the envelope is damaged or is not a KNAT DPAPI envelope.
        - OtherServer: the token was saved for another Tanium.api.serverUrl and is refused.
        - Available: the token would be used.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot
    )

    $secretPath = Get-KNATTaniumSecretPath -SecretRoot $SecretRoot
    $state = 'None'
    $savedServerUrl = $null
    $savedAt = $null
    $exists = [IO.File]::Exists($secretPath.Path)

    if ($exists) {
        $envelope = $null
        try {
            $envelope = Read-KNATJsonFile -Path $secretPath.Path -RequireObject
        }
        catch {
            $envelope = $null
        }
        $isEnvelope = $envelope -is [System.Collections.IDictionary] -and
            [string]$envelope['SchemaVersion'] -eq '1.0' -and
            [string]$envelope['Protection'] -eq 'DPAPI-CurrentUser' -and
            $envelope['ServerUrl'] -is [string] -and
            $envelope['EncryptedToken'] -is [string] -and
            -not [string]::IsNullOrWhiteSpace([string]$envelope['EncryptedToken'])
        if ($isEnvelope) {
            $savedServerUrl = [string]$envelope['ServerUrl']
            $savedAt = ConvertTo-KNATTaniumDateTime -Value $envelope['SavedAt']
        }

        if (-not $Settings.TokenPersistenceAllowed) {
            $state = 'IgnoredPersistenceDisabled'
        }
        elseif (-not $isEnvelope) {
            $state = 'Unreadable'
        }
        elseif (-not [string]::Equals($savedServerUrl, [string]$Settings.ServerUrl, [StringComparison]::OrdinalIgnoreCase)) {
            $state = 'OtherServer'
        }
        else {
            $state = 'Available'
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion  = '1.0'
        State          = $state
        Exists         = [bool]$exists
        Path           = $secretPath.Path
        SavedServerUrl = $savedServerUrl
        SavedAt        = $savedAt
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.SavedTokenState')
    return $result
}
