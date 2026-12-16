function Get-KNATRsatStatus {
    <#
    .SYNOPSIS
        Shows which Remote Server Administration Tools (RSAT) are installed on this PC.

    .DESCRIPTION
        Reads the RSAT Features on Demand (Windows capabilities named Rsat.*) of this PC with
        Get-WindowsCapability -Online, which needs an elevated session. Returns one record per
        tool: Name, DisplayName, State (Installed or NotPresent), and Recommended (the Active
        Directory, Group Policy, DNS, DHCP, and BitLocker recovery tools an admin uses most).
        Changes nothing.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ()
    $recommended = @(
        'Rsat.ActiveDirectory.DS-LDS.Tools', 'Rsat.GroupPolicy.Management.Tools', 'Rsat.Dns.Tools',
        'Rsat.DHCP.Tools', 'Rsat.BitLocker.Recovery.Tools'
    )
    $capabilities = @(Get-KNATWindowsCapability)
    $records = foreach ($capability in @($capabilities | Where-Object { [string]$_.Name -like 'Rsat.*' } | Sort-Object Name)) {
        $shortName = ([string]$capability.Name -split '~')[0]
        $record = [pscustomobject]@{
            Name        = [string]$capability.Name
            ShortName   = $shortName
            DisplayName = $(if ($null -ne $capability.PSObject.Properties['DisplayName']) { [string]$capability.DisplayName } else { $shortName })
            State       = [string]$capability.State
            Recommended = ($recommended -contains $shortName)
        }
        $record.PSObject.TypeNames.Insert(0, 'KNAT.RsatCapability')
        $record
    }
    return @($records)
}
