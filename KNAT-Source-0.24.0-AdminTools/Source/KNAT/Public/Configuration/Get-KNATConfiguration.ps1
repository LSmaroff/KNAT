function Get-KNATConfiguration {
    <#
    .SYNOPSIS
        Loads the effective KNAT configuration.

    .DESCRIPTION
        Loads shipped defaults and applies a partial user override when present.
        If the user override is invalid, the last valid override is used when
        available; otherwise shipped defaults are returned. Invalid files are
        preserved for troubleshooting.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [string]$UserConfigurationPath,
        [string]$LastValidConfigurationPath,
        [switch]$DoNotUpdateLastValid
    )

    return Import-KNATConfiguration `
        -UserConfigurationPath $UserConfigurationPath `
        -LastValidConfigurationPath $LastValidConfigurationPath `
        -DoNotUpdateLastValid:$DoNotUpdateLastValid
}
