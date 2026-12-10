function Get-KNATVersion {
    <#
    .SYNOPSIS
        Returns information about the loaded KNAT module version.

    .DESCRIPTION
        Returns structured version information for the currently loaded KNAT
        module. This command performs no network or administrative operations.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ()

    $module = $MyInvocation.MyCommand.Module
    if ($null -eq $module) {
        throw 'Get-KNATVersion must be invoked from the imported KNAT module.'
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        DisplayName   = 'Kirtland NIPR Admin Tool'
        ShortName     = 'KNAT'
        ModuleName    = $module.Name
        Version       = $module.Version
        ModuleBase    = $module.ModuleBase
    }

    $result.PSObject.TypeNames.Insert(0, 'KNAT.ApplicationVersion')
    return $result
}
