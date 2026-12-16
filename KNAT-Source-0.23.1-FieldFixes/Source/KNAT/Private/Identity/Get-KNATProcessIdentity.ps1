function Get-KNATProcessIdentity {
    <#
    .SYNOPSIS
        Returns the account name and elevation state of the current process.

    .DESCRIPTION
        The single place that reads the Windows identity of the KNAT process, so tests can
        replace it. Performs no network activity.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ()

    $onWindows = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)
    $name = [Environment]::UserName
    $isElevated = $false
    if ($onWindows) {
        try {
            $windowsIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
            $name = $windowsIdentity.Name
            $principal = New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList $windowsIdentity
            $isElevated = $principal.IsInRole(
                [Security.Principal.WindowsBuiltInRole]::Administrator
            )
        }
        catch {
            $isElevated = $false
        }
    }

    return [pscustomobject]@{
        Name       = [string]$name
        IsElevated = [bool]$isElevated
        IsWindows  = [bool]$onWindows
    }
}
