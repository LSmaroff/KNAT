function Get-KNATEndpointActionDefinition {
    <#
    .SYNOPSIS
        Returns the catalog of endpoint actions.

    .DESCRIPTION
        One record for each action that Invoke-KNATEndpointAction accepts, in display order.
        The GUI builds its quick-fix tiles from this catalog, and Invoke-KNATEndpointAction
        reads it to decide which parameters an action needs and whether it is disruptive.
        A disruptive action checks for signed-in users first. Performs no network activity.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()][string]$Name
    )

    # Columns: Name, DisplayName, Group, Disruptive, RequiresName, RequiresSessionId,
    # RequiresProcessId, AcceptsName, AcceptsProcessId, NameKind, Description.
    $rows = @(
        , @('RestartComputer', 'Restart computer', 'Power', $true, $false, $false, $false, $false, $false, $null,
            'Restarts the computer at once and closes every program without saving.')
        , @('ShutDownComputer', 'Shut down computer', 'Power', $true, $false, $false, $false, $false, $false, $null,
            'Turns the computer off at once and closes every program without saving.')
        , @('LogOffSession', 'Sign out a user', 'Session', $true, $false, $true, $false, $false, $false, $null,
            'Signs out the user of one session; unsaved work in that session is lost.')
        , @('StartService', 'Start service', 'Service', $false, $true, $false, $false, $true, $false, 'Service',
            'Starts a Windows service.')
        , @('StopService', 'Stop service', 'Service', $false, $true, $false, $false, $true, $false, 'Service',
            'Stops a Windows service.')
        , @('RestartService', 'Restart service', 'Service', $false, $true, $false, $false, $true, $false, 'Service',
            'Stops a Windows service, waits until it has stopped, and starts it again.')
        , @('StopProcess', 'End process', 'Process', $true, $false, $false, $false, $true, $true, 'Process',
            'Ends one process by its process ID, or every process with the given image name; unsaved work in it is lost.')
        , @('ClearPrintQueue', 'Clear print queue', 'Print', $false, $false, $false, $false, $true, $false, 'Printer',
            'Removes every waiting print job by restarting the print spooler, or the jobs of one named printer.')
        , @('ClearDnsCache', 'Flush DNS cache', 'Network', $false, $false, $false, $false, $false, $false, $null,
            'Empties the DNS resolver cache of the computer.')
        , @('UpdateGroupPolicy', 'Update Group Policy', 'Policy', $false, $false, $false, $false, $false, $false, $null,
            'Starts a forced refresh of computer Group Policy; user policy refreshes at the next sign-in or background refresh.')
        , @('ConfigMgrMachinePolicy', 'Machine policy retrieval', 'ConfigMgr', $false, $false, $false, $false, $false, $false, $null,
            'Asks the Configuration Manager client to download and apply machine policy.')
        , @('ConfigMgrHardwareInventory', 'Hardware inventory', 'ConfigMgr', $false, $false, $false, $false, $false, $false, $null,
            'Asks the Configuration Manager client to run a hardware inventory cycle.')
        , @('ConfigMgrSoftwareInventory', 'Software inventory', 'ConfigMgr', $false, $false, $false, $false, $false, $false, $null,
            'Asks the Configuration Manager client to run a software inventory cycle.')
        , @('ConfigMgrSoftwareUpdateScan', 'Software update scan', 'ConfigMgr', $false, $false, $false, $false, $false, $false, $null,
            'Asks the Configuration Manager client to scan for software updates.')
        , @('ConfigMgrSoftwareUpdateEvaluation', 'Software update evaluation', 'ConfigMgr', $false, $false, $false, $false, $false, $false, $null,
            'Asks the Configuration Manager client to evaluate software update deployments.')
        , @('ConfigMgrApplicationEvaluation', 'Application evaluation', 'ConfigMgr', $false, $false, $false, $false, $false, $false, $null,
            'Asks the Configuration Manager client to evaluate application deployments.')
        , @('RestartTaniumClient', 'Restart Tanium client', 'Tanium', $false, $false, $false, $false, $false, $false, $null,
            'Restarts the Tanium Client service.')
    )

    $definitions = foreach ($row in $rows) {
        $definition = [pscustomobject]@{
            SchemaVersion     = '1.0'
            Name              = [string]$row[0]
            DisplayName       = [string]$row[1]
            Group             = [string]$row[2]
            Disruptive        = [bool]$row[3]
            RequiresName      = [bool]$row[4]
            RequiresSessionId = [bool]$row[5]
            RequiresProcessId = [bool]$row[6]
            AcceptsName       = [bool]$row[7]
            AcceptsProcessId  = [bool]$row[8]
            NameKind          = $row[9]
            Description       = [string]$row[10]
        }
        $definition.PSObject.TypeNames.Insert(0, 'KNAT.EndpointActionDefinition')
        $definition
    }

    if (-not [string]::IsNullOrWhiteSpace($Name)) {
        return @($definitions | Where-Object { [string]::Equals($_.Name, $Name, [StringComparison]::OrdinalIgnoreCase) })
    }
    return @($definitions)
}
