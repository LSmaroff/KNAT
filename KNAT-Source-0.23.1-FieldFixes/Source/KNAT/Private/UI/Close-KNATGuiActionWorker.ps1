function Close-KNATGuiActionWorker {
    <#
    .SYNOPSIS
        Releases a GUI background worker without blocking the window thread.
    .DESCRIPTION
        An idle worker is closed and disposed. A busy worker (one that did not stop in time,
        or one still running when the window closes) is asked to stop and its runspace is
        closed asynchronously; the window does not wait for a blocked call to return.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        [AllowNull()][object]$Worker
    )

    if ($null -eq $Worker) {
        return
    }
    if ($null -ne $Worker.PowerShell) {
        try {
            if ($null -eq $Worker.StopRequestedAt) {
                $Worker.StopRequestedAt = [datetimeoffset]::Now
                $null = $Worker.PowerShell.BeginStop($null, $null)
            }
        }
        catch {
            Write-Verbose "The GUI worker stop request failed: $($_.Exception.Message)"
        }
        try {
            $Worker.Runspace.CloseAsync()
        }
        catch {
            Write-Verbose "The GUI worker runspace could not be closed asynchronously: $($_.Exception.Message)"
        }
        $Worker.PowerShell = $null
        $Worker.AsyncResult = $null
        return
    }
    try {
        $Worker.Runspace.Dispose()
    }
    catch {
        Write-Verbose "The GUI worker runspace could not be disposed: $($_.Exception.Message)"
    }
}
