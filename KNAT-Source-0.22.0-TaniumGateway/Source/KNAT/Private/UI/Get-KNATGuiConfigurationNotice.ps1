function Get-KNATGuiConfigurationNotice {
    <#
    .SYNOPSIS
        Returns the configuration warnings the GUI shows once at startup, or $null.

    .DESCRIPTION
        Reads the Warnings and IsFallback properties of a KNAT.Configuration result (for
        example a user configuration that was not applied, or DRA gates that kept the
        shipped values). A configuration object without those properties, such as a bare
        effective configuration, has no notice.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][object]$Configuration
    )

    if ($null -eq $Configuration -or $Configuration -is [System.Collections.IDictionary]) {
        return $null
    }

    $notices = New-Object 'System.Collections.Generic.List[string]'
    $warningsProperty = $Configuration.PSObject.Properties['Warnings']
    if ($null -ne $warningsProperty) {
        foreach ($warning in @($warningsProperty.Value)) {
            $warningText = [string]$warning
            if (-not [string]::IsNullOrWhiteSpace($warningText)) {
                $notices.Add($warningText.Trim())
            }
        }
    }
    $fallbackProperty = $Configuration.PSObject.Properties['IsFallback']
    if ($notices.Count -eq 0 -and $null -ne $fallbackProperty -and $fallbackProperty.Value -is [bool] -and $fallbackProperty.Value) {
        $notices.Add('The user configuration was not applied; KNAT is using a fallback configuration.')
    }

    if ($notices.Count -eq 0) {
        return $null
    }
    return [string](@($notices | Select-Object -Unique) -join ' ')
}
