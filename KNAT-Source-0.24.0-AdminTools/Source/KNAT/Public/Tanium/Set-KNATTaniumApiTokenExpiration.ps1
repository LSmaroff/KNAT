function Set-KNATTaniumApiTokenExpiration {
    <#
    .SYNOPSIS
        Records when the Tanium API token expires, so KNAT can warn before it stops working.

    .DESCRIPTION
        Writes the date to a small file beside the saved token, under
        %LOCALAPPDATA%\KNAT\Secrets. The file holds the configured server address and the date,
        never the token. Give the date (-ExpiresOn), the number of days the token lasts from
        today (-InDays, as typed in the Tanium Console when the token was created), or -Clear
        to remove the record. Nothing is sent to Tanium.

    .PARAMETER ExpiresOn
        The day the token expires. The time of day is ignored.

    .PARAMETER InDays
        The number of days from today until the token expires, 1 through 3650.

    .PARAMETER Clear
        Removes the recorded date.

    .PARAMETER Configuration
        A KNAT configuration. The default is the effective configuration.

    .PARAMETER SecretRoot
        Replaces the secrets folder, mainly for tests.

    .EXAMPLE
        Set-KNATTaniumApiTokenExpiration -InDays 7

    .EXAMPLE
        Set-KNATTaniumApiTokenExpiration -ExpiresOn 2026-12-23
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low', DefaultParameterSetName = 'Date')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ParameterSetName = 'Date')]
        [datetime]$ExpiresOn,

        [Parameter(Mandatory, ParameterSetName = 'Days')]
        [ValidateRange(1, 3650)]
        [int]$InDays,

        [Parameter(Mandatory, ParameterSetName = 'Clear')]
        [switch]$Clear,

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
    Assert-KNATTaniumApiGate -Settings $settings
    $secretPath = Get-KNATTaniumSecretPath -SecretRoot $SecretRoot

    if ($PSCmdlet.ParameterSetName -eq 'Clear') {
        if ([IO.File]::Exists($secretPath.ExpiryPath) -and $PSCmdlet.ShouldProcess($secretPath.ExpiryPath, 'Remove the recorded Tanium API token expiry date')) {
            [IO.File]::Delete($secretPath.ExpiryPath)
        }
        return Get-KNATTaniumApiTokenExpiration -Configuration $Configuration -SecretRoot $SecretRoot
    }

    $expiryDate = if ($PSCmdlet.ParameterSetName -eq 'Days') { [datetime]::Now.Date.AddDays($InDays) } else { $ExpiresOn.Date }
    if ($expiryDate -gt [datetime]::Now.Date.AddDays(3650)) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_EXPIRY_INVALID' -Category 'Validation' `
                -Message 'That date is more than ten years away. Check the year.')
    }
    $dateText = $expiryDate.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    if (-not $PSCmdlet.ShouldProcess($secretPath.ExpiryPath, "Record that the Tanium API token for $($settings.ServerHost) expires on $dateText")) {
        return
    }
    $record = [ordered]@{
        SchemaVersion = '1.0'
        ServerUrl     = [string]$settings.ServerUrl
        ExpiresOn     = $dateText
        RecordedAt    = [datetimeoffset]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
    }
    Write-KNATJsonFile -Path $secretPath.ExpiryPath -InputObject $record
    return Get-KNATTaniumApiTokenExpiration -Configuration $Configuration -SecretRoot $SecretRoot
}
