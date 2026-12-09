function New-KNATGuiActionWorker {
    <#
    .SYNOPSIS
        Creates the background runspace that runs GUI actions off the window thread.
    .DESCRIPTION
        The runspace is single-threaded apartment (STA) with ReuseThread, matching the
        apartment the window thread used for actions before 0.20.0. The KNAT module is
        imported lazily by the first action, so creating a worker starts no query.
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
    $runspace.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::ReuseThread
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
