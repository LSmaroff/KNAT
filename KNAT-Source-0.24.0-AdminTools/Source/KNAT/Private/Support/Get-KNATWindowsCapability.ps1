function Get-KNATWindowsCapability {
    <#
    .SYNOPSIS
        Lists the Windows capabilities (Features on Demand) of this PC.
    .DESCRIPTION
        Wraps Get-WindowsCapability -Online, which needs an elevated session. Unit tests
        replace this function.
    #>
    [CmdletBinding()]
    param ()
    if ($null -eq (Get-Command -Name Get-WindowsCapability -ErrorAction SilentlyContinue)) {
        throw 'Get-WindowsCapability is not available here (the DISM module is missing).'
    }
    return @(Get-WindowsCapability -Online -ErrorAction Stop)
}
