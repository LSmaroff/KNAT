function Get-KNATApplicationRoot {
    <#
    .SYNOPSIS
        Returns the root directory of the loaded KNAT application module.

    .DESCRIPTION
        Resolves the directory that contains the loaded KNAT module. The
        function does not create, modify, or search other application paths.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param ()

    if ([string]::IsNullOrWhiteSpace([string]$script:KNATModuleRoot)) {
        throw 'The KNAT module root has not been initialized.'
    }

    if (-not (Test-Path -LiteralPath $script:KNATModuleRoot -PathType Container)) {
        throw "The KNAT module root does not exist: $script:KNATModuleRoot"
    }

    return (Resolve-Path -LiteralPath $script:KNATModuleRoot -ErrorAction Stop).ProviderPath
}
