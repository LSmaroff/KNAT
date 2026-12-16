function Invoke-KNATEndpointRemoteCommand {
    <#
    .SYNOPSIS
        Runs one fixed KNAT script block on a remote endpoint through PowerShell remoting.

    .DESCRIPTION
        The only function that calls Invoke-Command for an endpoint action. It is used where a
        CIM method call over WS-Management does not work: the ConfigMgr client's SMS_Client
        methods fail with WBEM_E_ILLEGAL_OPERATION (0x8004101E) when they are called through a
        remote CIM session, and work when they are called on the computer itself.

        The script block is a constant chosen by -Operation; its arguments are validated
        values from KNAT's own tables, never free text. The remote call uses the time left in
        the context's budget as its open and operation timeouts. Unit tests replace this
        function, so no test can change a computer.

        ConfigMgrTriggerSchedule: calls SMS_Client.TriggerSchedule with one schedule ID (a
        GUID in braces) and returns an object with ReturnValue (null when the method returned
        none, as SMS_Client methods usually do).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateSet('ConfigMgrTriggerSchedule')][string]$Operation,
        [Parameter(Mandatory)][ValidatePattern('^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$')][string]$ScheduleId
    )

    if ($Context.PSObject.TypeNames -notcontains 'KNAT.CimQueryContext' -or $Context.IsDisposed) {
        throw 'A live KNAT.CimQueryContext is required.'
    }
    $computer = [string]$Context.ComputerName
    if ([string]::IsNullOrWhiteSpace($computer)) { throw 'The context names no computer.' }

    $scriptBlock = {
        param([string]$Id)
        $ErrorActionPreference = 'Stop'
        $result = Invoke-CimMethod -Namespace 'root\ccm' -ClassName 'SMS_Client' -MethodName 'TriggerSchedule' `
            -Arguments @{ sScheduleID = $Id }
        $value = $null
        if ($null -ne $result -and $null -ne $result.PSObject.Properties['ReturnValue']) { $value = $result.ReturnValue }
        [pscustomobject]@{ ReturnValue = $value }
    }

    $parameters = @{
        ComputerName = $computer
        ScriptBlock  = $scriptBlock
        ArgumentList = @($ScheduleId)
        ErrorAction  = 'Stop'
    }
    $remaining = Get-KNATCimOperationTimeout -Context $Context
    if ($null -ne $remaining) {
        $milliseconds = [int][Math]::Min([double]$remaining * 1000, [double][int]::MaxValue)
        $parameters.SessionOption = New-PSSessionOption -OpenTimeout $milliseconds -OperationTimeout $milliseconds
    }

    $answer = @(Invoke-Command @parameters | Where-Object { $null -ne $_ }) | Select-Object -First 1
    $returnValue = $null
    if ($null -ne $answer -and $null -ne $answer.PSObject.Properties['ReturnValue']) { $returnValue = $answer.ReturnValue }
    return [pscustomobject]@{ ReturnValue = $returnValue }
}
