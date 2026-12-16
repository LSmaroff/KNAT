function Add-KNATWindowsCapability {
    <#
    .SYNOPSIS
        Adds one Windows capability (Feature on Demand) to this PC.
    .DESCRIPTION
        Wraps Add-WindowsCapability -Online. With -Source, Windows takes the files from that
        folder only (-LimitAccess). Unit tests replace this function.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][ValidatePattern('^Rsat\.[A-Za-z0-9.~-]+$')][string]$Name,
        [AllowNull()][string]$Source
    )
    $parameters = @{ Online = $true; Name = $Name; ErrorAction = 'Stop' }
    if (-not [string]::IsNullOrWhiteSpace($Source)) {
        $parameters.Source = $Source
        $parameters.LimitAccess = $true
    }
    return Add-WindowsCapability @parameters
}
