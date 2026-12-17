function Set-KNATTaniumServerUrl {
    <#
    .SYNOPSIS
        Saves the address of the Tanium Server in the user's KNAT settings.

    .DESCRIPTION
        Writes Tanium.api.serverUrl to knat.user.json (Documents\KNAT\Config) and leaves every
        other setting in that file as it is. A host name alone is accepted and saved as
        https://<host>; http:// is refused, and so is an address with a path, a user name, or
        spaces. An empty value removes the address. The file is changed only when the result
        is a valid KNAT configuration; a settings file that cannot be read is never
        overwritten. Nothing is sent to Tanium.

    .PARAMETER ServerUrl
        The Tanium Server, such as tanium.example.mil or https://tanium.example.mil.

    .PARAMETER UserConfigurationPath
        The settings file to change. The default is Documents\KNAT\Config\knat.user.json.

    .EXAMPLE
        Set-KNATTaniumServerUrl -ServerUrl tanium.example.mil
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyString()]
        [string]$ServerUrl,

        [string]$UserConfigurationPath
    )

    $value = $ServerUrl.Trim()
    if ($value.Length -gt 0) {
        if ($value -match '^[A-Za-z][A-Za-z0-9+.-]*://') {
            if ($value -notmatch '^https://') {
                throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SERVER_URL_INVALID' -Category 'Validation' `
                        -Message 'The Tanium Server address must use https://.')
            }
            $value = 'https://' + $value.Substring(8)
        }
        else {
            $value = 'https://' + $value
        }
        $value = $value.TrimEnd('/')
        $problem = Test-KNATTaniumServerUrl -Value $value
        if ($null -ne $problem) {
            throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SERVER_URL_INVALID' -Category 'Validation' `
                    -Message ('Enter the Tanium Server as a host name, such as tanium.example.mil. {0}' -f $problem))
        }
    }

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
                    -Message ('The KNAT settings file could not be read, so the Tanium Server address was not saved. Correct or remove {0}.' -f $UserConfigurationPath) `
                    -TechnicalMessage ([string]$_.Exception.Message))
        }
    }
    if ($override['Tanium'] -isnot [System.Collections.IDictionary]) { $override['Tanium'] = [ordered]@{} }
    if ($override['Tanium']['api'] -isnot [System.Collections.IDictionary]) { $override['Tanium']['api'] = [ordered]@{} }
    $override['Tanium']['api']['serverUrl'] = $value

    $defaults = Read-KNATJsonFile -Path (Join-Path -Path $script:KNATModuleRoot -ChildPath 'Config\default.settings.json')
    $merged = Merge-KNATConfigurationData -DefaultConfiguration $defaults -OverrideConfiguration $override
    $validation = Test-KNATConfigurationData -Configuration $merged
    if (-not $validation.IsValid) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SETTINGS_INVALID' -Category 'Configuration' `
                -Message ('The Tanium Server address was not saved, because the KNAT settings file would not be valid: {0}' -f ($validation.Errors -join ' ')))
    }

    $target = if ($value.Length -eq 0) { 'Remove the Tanium Server address' } else { "Set the Tanium Server address to $value" }
    if (-not $PSCmdlet.ShouldProcess($UserConfigurationPath, $target)) {
        return
    }
    Write-KNATJsonFile -Path $UserConfigurationPath -InputObject $override

    $result = [pscustomobject]@{
        SchemaVersion         = '1.0'
        ServerUrl             = $value
        UserConfigurationPath = $UserConfigurationPath
        Saved                 = $true
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ServerUrlChange')
    return $result
}
