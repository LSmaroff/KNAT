function New-KNATEndpointTerminatingError {
    <#
    .SYNOPSIS
        Builds the error record that an endpoint command throws for a refused request.

    .DESCRIPTION
        Returns a System.Management.Automation.ErrorRecord whose FullyQualifiedErrorId is the
        given KNAT error ID, so callers such as the GUI can tell refusals apart. The caller
        throws the record.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.ErrorRecord])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ErrorId,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Message,
        [System.Management.Automation.ErrorCategory]$Category = [System.Management.Automation.ErrorCategory]::InvalidOperation,
        [AllowNull()][object]$TargetObject
    )

    $exception = New-Object System.InvalidOperationException -ArgumentList $Message
    return (New-Object System.Management.Automation.ErrorRecord -ArgumentList @(
            $exception, $ErrorId, $Category, $TargetObject))
}
