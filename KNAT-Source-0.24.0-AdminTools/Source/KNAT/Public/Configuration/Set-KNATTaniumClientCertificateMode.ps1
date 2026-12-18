function Set-KNATTaniumClientCertificateMode {
    <#
    .SYNOPSIS
        Saves whether KNAT presents a CAC/PIV certificate to the Tanium Server.

    .DESCRIPTION
        Writes Tanium.api.clientCertificateMode to knat.user.json (Documents\KNAT\Config) and
        leaves every other setting in that file as it is. SmartCard: KNAT presents a client
        certificate from Cert:\CurrentUser\My with each Tanium request, and Windows asks for the
        smart-card PIN. None: no certificate is presented. The file is changed only when the
        result is a valid KNAT configuration; a settings file that cannot be read is never
        overwritten. Nothing is sent to Tanium, and no certificate or private key is touched.

    .PARAMETER Mode
        None or SmartCard.

    .PARAMETER UserConfigurationPath
        The settings file to change. The default is Documents\KNAT\Config\knat.user.json.

    .EXAMPLE
        Set-KNATTaniumClientCertificateMode -Mode SmartCard
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet('None', 'SmartCard')]
        [string]$Mode,

        [string]$UserConfigurationPath
    )

    # ValidateSet accepts any casing; the settings file keeps the documented spelling.
    $value = if ($Mode -eq 'SmartCard') { 'SmartCard' } else { 'None' }

    if ([string]::IsNullOrWhiteSpace($UserConfigurationPath)) {
        $UserConfigurationPath = Join-Path -Path (Join-Path -Path (Get-KNATDataRoot) -ChildPath 'Config') -ChildPath 'knat.user.json'
    }
    else {
        $UserConfigurationPath = Resolve-KNATFileSystemPath -Path $UserConfigurationPath
    }

    $override = [ordered]@{}
    if (Test-Path -LiteralPath $UserConfigurationPath -PathType Leaf) {
        try {
            $override = Read-KNATJsonFile -Path $UserConfigurationPath -RequireObject
        }
        catch {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SETTINGS_UNREADABLE' -Category 'Configuration' `
                    -Message ('The KNAT settings file could not be read, so the certificate setting was not saved. Correct or remove {0}.' -f $UserConfigurationPath) `
                    -TechnicalMessage ([string]$_.Exception.Message))
        }
    }
    if ($override['Tanium'] -isnot [System.Collections.IDictionary]) { $override['Tanium'] = [ordered]@{} }
    if ($override['Tanium']['api'] -isnot [System.Collections.IDictionary]) { $override['Tanium']['api'] = [ordered]@{} }
    $override['Tanium']['api']['clientCertificateMode'] = $value

    $defaults = Read-KNATJsonFile -Path (Join-Path -Path $script:KNATModuleRoot -ChildPath 'Config\default.settings.json')
    $merged = Merge-KNATConfigurationData -DefaultConfiguration $defaults -OverrideConfiguration $override
    $validation = Test-KNATConfigurationData -Configuration $merged
    if (-not $validation.IsValid) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SETTINGS_INVALID' -Category 'Configuration' `
                -Message ('The certificate setting was not saved, because the KNAT settings file would not be valid: {0}' -f ($validation.Errors -join ' ')))
    }

    $target = if ($value -eq 'SmartCard') { 'Present a CAC/PIV certificate to the Tanium Server' } else { 'Present no client certificate to the Tanium Server' }
    if (-not $PSCmdlet.ShouldProcess($UserConfigurationPath, $target)) {
        return
    }
    Write-KNATJsonFile -Path $UserConfigurationPath -InputObject $override

    $result = [pscustomobject]@{
        SchemaVersion         = '1.0'
        ClientCertificateMode = $value
        UserConfigurationPath = $UserConfigurationPath
        Saved                 = $true
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ClientCertificateModeChange')
    return $result
}
