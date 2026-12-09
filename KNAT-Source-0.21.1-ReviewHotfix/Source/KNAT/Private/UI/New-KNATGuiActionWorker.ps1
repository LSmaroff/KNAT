function New-KNATGuiActionWorker {
    <#
    .SYNOPSIS
        Creates the background runspace that runs GUI actions off the window thread.
    .DESCRIPTION
        One long-lived runspace runs every action, each on its own single-threaded apartment
        (STA) thread (UseNewThread), matching the apartment the window thread used for actions
        before 0.20.0. The thread ends with its action, so a busy worker released with
        CloseAsync leaves no thread that keeps the PowerShell process alive. The KNAT module
        is imported lazily by the first action and kept for later actions, so creating a
        worker starts no query.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][string]$ModuleManifestPath
    )

    if (-not (Test-Path -LiteralPath $ModuleManifestPath -PathType Leaf)) {
        throw "The KNAT module manifest for the GUI worker was not found: $ModuleManifestPath"
    }

    $runspace = [RunspaceFactory]::CreateRunspace()
    $runspace.ApartmentState = [Threading.ApartmentState]::STA
    # ReuseThread would park a foreground pipeline thread that only a synchronous Close or
    # Dispose releases; after a busy close PowerShell 7 then never exits.
    $runspace.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::UseNewThread
    $runspace.Open()

    $worker = [pscustomobject]@{
        ModuleManifestPath = $ModuleManifestPath
        Runspace           = $runspace
        PowerShell         = $null
        AsyncResult        = $null
        ActionName         = $null
        StartedAt          = $null
        StopRequestedAt    = $null
        ActionCount        = 0
    }
    $worker.PSObject.TypeNames.Insert(0, 'KNAT.GuiActionWorker')
    return $worker
}
