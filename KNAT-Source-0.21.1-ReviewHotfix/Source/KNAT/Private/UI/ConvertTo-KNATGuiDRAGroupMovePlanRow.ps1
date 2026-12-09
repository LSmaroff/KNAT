function ConvertTo-KNATGuiDRAGroupMovePlanRow {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ValueFromPipeline)][ValidateNotNull()][object]$Plan
    )

    process {
        foreach ($item in @($Plan.Items)) {
            # Online validation skips the DRA lookups when DRA, its read provider or the move
            # command is not ready. The reason is then only a plan-level error, so such rows are
            # NotResolved rather than OnlineValidated.
            $resolvedOnline = (
                $null -ne $item.PSObject.Properties['SourceResolved'] -and
                $null -ne $item.PSObject.Properties['TargetResolved'] -and
                [bool]$item.SourceResolved -and [bool]$item.TargetResolved
            )
            $status = if (-not [bool]$item.IsValid) {
                'Invalid'
            }
            elseif ([bool]$item.IsNoOp) {
                'NoOp'
            }
            elseif ([bool]$item.OnlineValidated -and [bool]$item.EligibleForExecution -and $resolvedOnline) {
                'OnlineValidated'
            }
            elseif ([bool]$item.OnlineValidated -and [bool]$item.EligibleForExecution) {
                'NotResolved'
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
