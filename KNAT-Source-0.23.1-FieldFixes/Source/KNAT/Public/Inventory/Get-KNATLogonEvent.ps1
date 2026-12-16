function Get-KNATLogonEvent {
    <#
    .SYNOPSIS
        Returns bounded Windows logon and logoff audit events.

    .DESCRIPTION
        Queries selected Security log event types and extracts common account,
        logon-type, workstation, address, and authentication fields. Security-log
        access depends on the current Windows token and local audit configuration.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [ValidateSet('SuccessfulLogon', 'FailedLogon', 'Logoff', 'UserInitiatedLogoff', 'ExplicitCredential', 'SessionDisconnected')]
        [string[]]$EventType,
        [datetime]$StartTime = ([datetime]::Now.AddDays(-7)),
        [datetime]$EndTime = [datetime]::Now,
        [ValidateRange(1, 5000)][int]$MaxEvents = 200,
        [switch]$InteractiveOnly,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 4,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        if ($EndTime -lt $StartTime) { throw 'EndTime cannot be earlier than StartTime.' }
        $collectorParameters = [ordered]@{
            EventType = if ($null -eq $EventType) { @() } else { @($EventType) }
            StartTime = $StartTime; EndTime = $EndTime; MaxEvents = $MaxEvents
            InteractiveOnly = [bool]$InteractiveOnly
        }
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATLogonEvent' -CollectorName 'Get-KNATLogonEventTarget' -InputObjects $items.ToArray() -CollectorParameters $collectorParameters -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
