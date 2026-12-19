function Get-KNATTaniumApiTokenExpiration {
    <#
    .SYNOPSIS
        Reports when the Tanium API token expires, from the date recorded on this computer.

    .DESCRIPTION
        Tanium does not tell a token caller when its token expires, so KNAT keeps the date the
        operator entered (Set-KNATTaniumApiTokenExpiration) in a small file beside the saved
        token, under %LOCALAPPDATA%\KNAT\Secrets. The file holds the server address and the
        date, never the token. A date recorded for another Tanium.api.serverUrl is ignored.

        State is Unknown, Valid, ExpiringSoon (Tanium.api.tokenExpiryWarningDays days or fewer
        are left) or Expired. Nothing is sent to Tanium, and the token is not read.

    .PARAMETER Configuration
        A KNAT configuration. The default is the effective configuration.

    .PARAMETER SecretRoot
        Replaces the secrets folder, mainly for tests.

    .PARAMETER Now
        The time to compare with, mainly for tests.

    .EXAMPLE
        Get-KNATTaniumApiTokenExpiration
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [object]$Configuration,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$SecretRoot,

        [datetime]$Now = [datetime]::Now
    )

    if ($null -eq $Configuration) {
        $Configuration = Get-KNATConfiguration
    }
    $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
    $secretPath = Get-KNATTaniumSecretPath -SecretRoot $SecretRoot

    $expiresOn = $null
    $recordedAt = $null
    $recordedServerUrl = $null
    if ([IO.File]::Exists($secretPath.ExpiryPath)) {
        $record = $null
        try {
            $record = Read-KNATJsonFile -Path $secretPath.ExpiryPath -RequireObject
        }
        catch {
            $record = $null
        }
        if ($record -is [System.Collections.IDictionary] -and [string]$record['SchemaVersion'] -eq '1.0' -and $record['ExpiresOn'] -is [string]) {
            $recordedServerUrl = [string]$record['ServerUrl']
            $parsed = [datetime]::MinValue
            $isDate = [datetime]::TryParseExact([string]$record['ExpiresOn'], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture,
                [Globalization.DateTimeStyles]::None, [ref]$parsed)
            if ($isDate -and [string]::Equals($recordedServerUrl, [string]$settings.ServerUrl, [StringComparison]::OrdinalIgnoreCase)) {
                $expiresOn = $parsed.Date
                $recordedAt = ConvertTo-KNATTaniumDateTime -Value $record['RecordedAt']
            }
        }
    }

    $expiry = Get-KNATTaniumTokenExpiryState -ExpiresOn $expiresOn -Now $Now -WarningDays $settings.TokenExpiryWarningDays
    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        State         = $expiry.State
        ExpiresOn     = $expiry.ExpiresOn
        DaysRemaining = $expiry.DaysRemaining
        WarningDays   = $expiry.WarningDays
        Message       = $expiry.Message
        ServerUrl     = [string]$settings.ServerUrl
        RecordedAt    = $recordedAt
        Path          = $secretPath.ExpiryPath
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.TokenExpiration')
    return $result
}
