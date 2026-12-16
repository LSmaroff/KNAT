function Request-KNATEndpointActionConfirmation {
    <#
    .SYNOPSIS
        Asks the operator to confirm a disruptive endpoint action.

    .DESCRIPTION
        Calls ShouldContinue on the calling cmdlet and returns its answer. It is a separate
        function so unit tests can answer the question without a console.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)][System.Management.Automation.PSCmdlet]$Cmdlet,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Message,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Caption
    )

    return [bool]$Cmdlet.ShouldContinue($Message, $Caption)
}
