function Get-KNATEndpointOverview {
    <#
    .SYNOPSIS
        Returns the overview of one endpoint: who is signed in, the operating system, and uptime.

    .DESCRIPTION
        Collects, for one computer, the operating system, version and build, the last restart
        and uptime, whether a restart is pending, the manufacturer, model, and serial number,
        and the signed-in users with their Active Directory names. It follows the inventory
        pattern: it returns one KNAT target result whose Data is a KNAT.EndpointOverview, and
        writes an operation record under -OperationRoot.

        Partial evidence is normal. A part that cannot be read becomes a warning and its
        properties stay $null (PendingRestart is $null when unknown); the result then has the
        status SucceededWithWarnings. The result fails only when the computer did not answer
        at all. The command is read-only.

    .PARAMETER InputObject
        One computer: a name, '.', or a KNAT target object.

    .PARAMETER SkipDirectoryLookup
        Does not search Active Directory for the names of the signed-in users.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Position = 0)][ValidateNotNull()][object]$InputObject = '.',
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [string]$OperationRoot,
        [AllowNull()][object]$Configuration,
        [switch]$SkipDirectoryLookup
    )

    $items = @($InputObject)
    if ($items.Count -ne 1) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_SINGLE_TARGET_REQUIRED' `
                -Category InvalidArgument -TargetObject $InputObject `
                -Message 'Get-KNATEndpointOverview takes exactly one computer.')
    }
    if ($null -eq $Configuration -and -not $SkipDirectoryLookup) {
        $Configuration = Get-KNATConfiguration
    }

    $collectorParameters = [ordered]@{
        Configuration       = $Configuration
        SkipDirectoryLookup = [bool]$SkipDirectoryLookup
    }
    return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATEndpointOverview' `
        -CollectorName 'Get-KNATEndpointOverviewTarget' -InputObjects $items `
        -CollectorParameters $collectorParameters -ThrottleLimit 1 -TimeoutSeconds $TimeoutSeconds `
        -MaximumTargets 1 -OperationRoot $OperationRoot
}
