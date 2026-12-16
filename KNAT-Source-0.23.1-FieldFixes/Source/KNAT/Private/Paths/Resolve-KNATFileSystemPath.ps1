function Resolve-KNATFileSystemPath {
    <#
    .SYNOPSIS
        Resolves a file-system path the way PowerShell does, for use with .NET file calls.

    .DESCRIPTION
        PowerShell resolves relative paths, '~', and PowerShell drive names against the current
        PowerShell location. .NET file calls resolve relative paths against the process working
        directory, which Set-Location does not change. This function returns one absolute path
        that both agree on, so a Test-Path check and the [IO.File] call that follows it use the
        same file. The file does not have to exist. A path that resolves to another provider,
        such as the registry, is rejected. A fully qualified drive-letter path whose drive
        PowerShell does not know (for example a disconnected mapped drive) is returned unchanged
        apart from normalization.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $provider = $null
    $drive = $null
    try {
        $providerPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path, [ref]$provider, [ref]$drive)
    }
    catch [System.Management.Automation.DriveNotFoundException] {
        if ($Path -match '^[A-Za-z]:[\\/]') {
            return [IO.Path]::GetFullPath($Path)
        }
        throw
    }

    if ($null -eq $provider -or $provider.Name -ne 'FileSystem') {
        throw "The path must be a file-system path: $Path"
    }
    return [IO.Path]::GetFullPath($providerPath)
}
