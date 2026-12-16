function New-KNATEndpointActionResult {
    <#
    .SYNOPSIS
        Builds the target result that Invoke-KNATEndpointAction returns.

    .DESCRIPTION
        Returns a state-changing KNAT.TargetResult whose Data is a KNAT.EndpointActionResult.
        Changed is true only when the endpoint accepted a change.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][guid]$OperationId,
        [Parameter(Mandatory)][object]$Target,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Action,
        [AllowNull()][string]$ActionTarget,
        [Parameter(Mandatory)][ValidateSet('Succeeded', 'Failed', 'Cancelled', 'WhatIf')][string]$Status,
        [bool]$Succeeded = $false,
        [bool]$Changed = $false,
        [AllowNull()][object]$ReturnCode,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Message,
        [AllowNull()][AllowEmptyCollection()][object[]]$SignedInUsers,
        [ValidateSet('NotRequired', 'SkippedByForce', 'NotChecked', 'NobodySignedIn', 'UsersSignedIn', 'Unknown')]
        [string]$SignedInCheck = 'NotRequired',
        [bool]$Disruptive = $false,
        [bool]$Forced = $false,
        [AllowNull()][AllowEmptyCollection()][object[]]$Steps,
        [ValidateRange(0, [long]::MaxValue)][long]$DurationMs = 0,
        [AllowNull()][string]$Transport,
        [AllowNull()][object]$ErrorRecord
    )

    $data = [pscustomobject]@{
        SchemaVersion = '1.0'
        Action        = $Action
        ComputerName  = [string]$Target.ComputerName
        Target        = if ([string]::IsNullOrWhiteSpace($ActionTarget)) { [string]$Target.ComputerName } else { $ActionTarget }
        Succeeded     = $Succeeded
        Changed       = $Changed
        ReturnCode    = if ($null -eq $ReturnCode) { $null } else { [long]$ReturnCode }
        Message       = $Message
        SignedInUsers = if ($null -eq $SignedInUsers) { [object[]]@() } else { [object[]]@($SignedInUsers) }
        SignedInCheck = $SignedInCheck
        Disruptive    = $Disruptive
        Forced        = $Forced
        Steps         = if ($null -eq $Steps) { [object[]]@() } else { [object[]]@($Steps) }
        CompletedAt   = [datetimeoffset]::Now
    }
    $data.PSObject.TypeNames.Insert(0, 'KNAT.EndpointActionResult')

    $targetType = [string]$Target.TargetType
    if ($targetType -notin @('LocalComputer', 'HostName', 'FullyQualifiedDomainName', 'IPAddress', 'Invalid', 'Unknown')) { $targetType = 'Unknown' }
    return New-KNATTargetResult -OperationId $OperationId -FunctionName 'Invoke-KNATEndpointAction' `
        -Target ([string]$Target.ComputerName) -OriginalTarget ([string]$Target.InputValue) -TargetType $targetType `
        -StateChanging -Succeeded $Succeeded -Changed $Changed -Status $Status -DurationMs $DurationMs `
        -Transport $Transport -Provider 'KNAT.EndpointAction' -Data $data -Error $ErrorRecord
}
