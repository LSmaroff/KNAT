function New-KNATEndpointActionOutcome {
    <#
    .SYNOPSIS
        Builds the internal outcome of one endpoint action.

    .DESCRIPTION
        Invoke-KNATEndpointActionCore and its helpers return this record.
        Invoke-KNATEndpointAction turns it into the KNAT.EndpointActionResult data of the
        target result. Changed is true only when the endpoint accepted a change.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][bool]$Succeeded,
        [bool]$Changed = $false,
        [AllowNull()][object]$ReturnCode,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Message,
        [AllowNull()][string]$Target,
        [AllowNull()][string]$ErrorCode,
        [ValidateSet('Validation', 'Authorization', 'NotFound', 'PreconditionFailed', 'Timeout', 'OperationFailed', 'ProviderUnavailable', 'TargetUnavailable')]
        [string]$ErrorCategory = 'OperationFailed',
        [AllowEmptyCollection()][object[]]$Steps = @()
    )

    $outcome = [pscustomobject]@{
        Succeeded     = $Succeeded
        Changed       = $Changed
        ReturnCode    = if ($null -eq $ReturnCode) { $null } else { [long]$ReturnCode }
        Message       = $Message
        Target        = $Target
        ErrorCode     = if ($Succeeded) { $null } elseif ([string]::IsNullOrWhiteSpace($ErrorCode)) { 'KNAT_ENDPOINT_ACTION_FAILED' } else { $ErrorCode }
        ErrorCategory = if ($Succeeded) { $null } else { $ErrorCategory }
        Steps         = @($Steps)
    }
    $outcome.PSObject.TypeNames.Insert(0, 'KNAT.EndpointActionOutcome')
    return $outcome
}
