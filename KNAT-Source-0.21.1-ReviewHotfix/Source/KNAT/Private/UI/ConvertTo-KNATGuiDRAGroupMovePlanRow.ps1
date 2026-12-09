function ConvertTo-KNATGuiDRAGroupMovePlanRow {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ValueFromPipeline)][ValidateNotNull()][object]$Plan
    )

    process {
        foreach ($item in @($Plan.Items)) {
            $status = if (-not [bool]$item.IsValid) {
                'Invalid'
            }
            elseif ([bool]$item.IsNoOp) {
                'NoOp'
            }
            elseif ([bool]$item.OnlineValidated -and [bool]$item.EligibleForExecution) {
                'OnlineValidated'
            }
            elseif ([bool]$item.EligibleForExecution) {
                'OfflineValid'
            }
            else {
                'NotEligible'
            }
            [pscustomobject][ordered]@{
                PlanId                    = [guid]$Plan.PlanId
                RowNumber                 = [int]$item.RowNumber
                Status                    = $status
                DistinguishedName         = [string]$item.DistinguishedName
                TargetContainer           = [string]$item.TargetContainer
                Domain                    = [string]$item.Domain
                ExpectedDistinguishedName = [string]$item.ExpectedDistinguishedName
                Ticket                    = [string]$item.Ticket
                Reason                    = [string]$item.Reason
                ValidationErrors          = @($item.ValidationErrors) -join '; '
                ValidationWarnings        = @($item.ValidationWarnings) -join '; '
            }
        }
    }
}
