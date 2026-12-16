function Resolve-KNATRemoteOperationTarget {
    <#
    .SYNOPSIS
        Checks the session and one computer name for a remote session operation.
    .DESCRIPTION
        Requires an elevated session of an administrative account, resolves the computer
        through the KNAT target rules, and returns ComputerName (this computer's own name for
        '.'), IsLocal, and Target. The name must contain only letters, digits, hyphens, and
        dots.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [AllowNull()][object]$Configuration
    )
    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $null = Assert-KNATAdministrativeSession -Configuration $Configuration
    $target = @(Resolve-KNATTarget -InputObject @($ComputerName) -MaximumTargets 1)[0]
    if ($target.ValidationStatus -ne 'Valid' -or -not $target.EligibleForExecution) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name. {1}" -f $ComputerName, [string]$target.ValidationMessage).Trim())
    }
    $isLocal = Test-KNATEndpointIsLocalComputer -Target $target
    $resolvedName = if ($isLocal) { [string]$env:COMPUTERNAME } else { [string]$target.ComputerName }
    if ($resolvedName -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,252})$') {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name." -f $ComputerName))
    }
    return [pscustomobject]@{ ComputerName = $resolvedName; IsLocal = [bool]$isLocal; Target = $target }
}
