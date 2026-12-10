function Receive-KNATGuiAction {
    <#
    .SYNOPSIS
        Collects the outcome of a completed GUI action and frees the worker for the next one.
    .DESCRIPTION
        Returns one KNAT.GuiActionOutcome. Status is Completed or Failed as reported by the
        action, Cancelled when the pipeline was stopped, or Failed when the worker itself
        failed (for example, the module could not be imported). Call only after
        AsyncResult.IsCompleted is true.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Worker
    )

    $powerShell = $Worker.PowerShell
    if ($null -eq $powerShell -or $null -eq $Worker.AsyncResult) {
        throw 'The GUI worker has no action to receive.'
    }
    if (-not $Worker.AsyncResult.IsCompleted) {
        throw "The GUI action '$($Worker.ActionName)' has not completed."
    }

    $actionName = [string]$Worker.ActionName
    $output = @()
    $failureMessage = $null
    try {
        $output = @($powerShell.EndInvoke($Worker.AsyncResult))
    }
    catch {
        $failureMessage = $_.Exception.Message
        if ($null -ne $_.Exception.InnerException) {
            $failureMessage = $_.Exception.InnerException.Message
        }
    }

    $state = $powerShell.InvocationStateInfo.State
    $outcome = $null
    if ($state -eq [System.Management.Automation.PSInvocationState]::Stopped -or
        ($null -ne $Worker.StopRequestedAt -and $state -ne [System.Management.Automation.PSInvocationState]::Completed)) {
        $outcome = [pscustomobject]@{ ActionName = $actionName; Status = 'Cancelled'; ErrorMessage = 'The action was cancelled.' }
    }
    elseif ($output.Count -eq 1 -and $null -ne $output[0] -and $output[0].PSObject.TypeNames -contains 'KNAT.GuiActionOutcome') {
        $outcome = $output[0]
    }
    else {
        if ([string]::IsNullOrWhiteSpace($failureMessage)) {
            $errors = @($powerShell.Streams.Error | ForEach-Object { $_.Exception.Message })
            $failureMessage = if ($errors.Count -gt 0) { $errors -join ' ' } elseif ($null -ne $powerShell.InvocationStateInfo.Reason) { $powerShell.InvocationStateInfo.Reason.Message } else { 'The GUI worker returned no result.' }
        }
        $outcome = [pscustomobject]@{ ActionName = $actionName; Status = 'Failed'; ErrorMessage = "The background worker failed: $failureMessage" }
    }
    if ($outcome.PSObject.TypeNames[0] -ne 'KNAT.GuiActionOutcome') {
        $outcome.PSObject.TypeNames.Insert(0, 'KNAT.GuiActionOutcome')
    }

    $powerShell.Dispose()
    $Worker.PowerShell = $null
    $Worker.AsyncResult = $null
    $Worker.ActionName = $null
    $Worker.StopRequestedAt = $null
    return $outcome
}
