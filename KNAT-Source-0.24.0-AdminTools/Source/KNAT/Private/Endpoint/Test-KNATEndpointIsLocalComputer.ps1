function Test-KNATEndpointIsLocalComputer {
    <#
    .SYNOPSIS
        Tests whether a target is the computer that KNAT runs on.

    .DESCRIPTION
        True for a target that target resolution marked as local, and for the local short name
        or fully qualified name. Performs no network activity.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)][object]$Target
    )

    if ($Target.IsLocal -is [bool] -and $Target.IsLocal) { return $true }
    $name = ([string]$Target.ComputerName).Trim().TrimEnd('.')
    if ([string]::IsNullOrWhiteSpace($name)) { return $false }

    $localNames = New-Object System.Collections.Generic.List[string]
    $localNames.Add([Environment]::MachineName)
    try { $localNames.Add([Net.Dns]::GetHostName()) } catch { $null = $_ }
    try {
        $properties = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
        if (-not [string]::IsNullOrWhiteSpace($properties.HostName)) {
            $localNames.Add($properties.HostName)
            if (-not [string]::IsNullOrWhiteSpace($properties.DomainName)) {
                $localNames.Add(('{0}.{1}' -f $properties.HostName, $properties.DomainName))
                $localNames.Add(('{0}.{1}' -f [Environment]::MachineName, $properties.DomainName))
            }
        }
    }
    catch { $null = $_ }

    foreach ($localName in $localNames) {
        if ([string]::Equals($name, [string]$localName, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}
