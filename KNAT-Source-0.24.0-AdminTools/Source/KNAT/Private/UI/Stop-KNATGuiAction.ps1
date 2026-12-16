function Stop-KNATGuiAction {
    <#
    .SYNOPSIS
        Asks the running GUI action to stop without waiting for it.
    .DESCRIPTION
        Uses PowerShell.BeginStop so the window thread never blocks. The caller keeps polling
        AsyncResult.IsCompleted; if the pipeline does not stop (for example a blocked native
        call), the caller can abandon the worker with Close-KNATGuiActionWorker.
        This stops only the GUI's own background pipeline. It is not Stop-KNATOperation and
        does not change any stored operation record.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)][object]$Worker
    )

    if ($null -eq $Worker.PowerShell -or $null -eq $Worker.AsyncResult) {
        return $false
    }
    if ($null -eq $Worker.StopRequestedAt) {
        $Worker.StopRequestedAt = [datetimeoffset]::Now
        $null = $Worker.PowerShell.BeginStop($null, $null)
    }
    return $true
}
