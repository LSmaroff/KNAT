function Get-KNATGuiDRAGroupMoveConfirmationText {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateNotNull()][object]$Plan
    )

    $eligibleCount = @($Plan.Items | Where-Object EligibleForExecution).Count
    if ($eligibleCount -lt 1) { return $null }
    $planId = [guid]$Plan.PlanId
    if ($planId -eq [guid]::Empty) { throw 'The DRA group-move plan identifier is empty.' }
    $shortPlanId = $planId.ToString('N').Substring(0, 8).ToUpperInvariant()
    return "MOVE $eligibleCount GROUPS $shortPlanId"
}
