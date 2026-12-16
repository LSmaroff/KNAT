function Start-KNATGuiAction {
    <#
    .SYNOPSIS
        Starts one GUI action on the background worker and returns immediately.
    .DESCRIPTION
        The action body is sent as text and re-created in the worker, inside the KNAT module
        scope, by Invoke-KNATGuiActionWork. Only one action can run on a worker at a time.
        Poll the worker's AsyncResult.IsCompleted, then call Receive-KNATGuiAction.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        [Parameter(Mandatory)][object]$Worker,
        [Parameter(Mandatory)][string]$ActionName,
        [Parameter(Mandatory)][scriptblock]$Work,
        [AllowNull()][hashtable]$Variables,
        [ValidateRange(0, 5000)][int]$DisplayLimit = 0
    )

    if ($null -ne $Worker.PowerShell) {
        throw "The GUI worker is already running '$($Worker.ActionName)'."
    }
    if ($Worker.Runspace.RunspaceStateInfo.State -ne [System.Management.Automation.Runspaces.RunspaceState]::Opened) {
        throw 'The GUI worker runspace is not open.'
    }

    $bootstrap = @'
param($ManifestPath, $ActionName, $WorkText, $Variables, $DisplayLimit)
$module = $null
$moduleVariable = Get-Variable -Name KNATGuiWorkerModule -Scope Global -ErrorAction SilentlyContinue
if ($null -ne $moduleVariable) { $module = $moduleVariable.Value }
if ($null -eq $module) {
    # A failed import only ends its own statement here, so stop the action explicitly.
    try {
        $module = Import-Module -Name $ManifestPath -Force -PassThru -ErrorAction Stop
    }
    catch {
        throw "The KNAT module could not be imported in the GUI worker. $($_.Exception.Message)"
    }
    if ($null -eq $module) {
        throw 'The KNAT module could not be imported in the GUI worker.'
    }
    # Import-Module reads square brackets in the path as a wildcard and can load a sibling
    # folder. Fail closed unless the module and its root module came from the manifest's folder.
    $expectedModuleBase = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($ManifestPath)).TrimEnd([char]92)
    if (@($module).Count -ne 1 -or
        -not [string]::Equals(([string]$module.ModuleBase).TrimEnd([char]92), $expectedModuleBase, [System.StringComparison]::OrdinalIgnoreCase) -or
        -not [string]::Equals(([string][IO.Path]::GetDirectoryName([string]$module.Path)).TrimEnd([char]92), $expectedModuleBase, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "The GUI worker did not import KNAT from the selected manifest: $ManifestPath"
    }
    Set-Variable -Name KNATGuiWorkerModule -Scope Global -Value $module
}
& $module {
    param($PrivateActionName, $PrivateWorkText, $PrivateVariables, $PrivateDisplayLimit)
    Invoke-KNATGuiActionWork -ActionName $PrivateActionName -WorkText $PrivateWorkText -Variables $PrivateVariables -DisplayLimit $PrivateDisplayLimit
} $ActionName $WorkText $Variables $DisplayLimit
'@

    $powerShell = [PowerShell]::Create()
    $powerShell.Runspace = $Worker.Runspace
    [void]$powerShell.AddScript($bootstrap)
    [void]$powerShell.AddArgument($Worker.ModuleManifestPath)
    [void]$powerShell.AddArgument($ActionName)
    [void]$powerShell.AddArgument($Work.ToString())
    [void]$powerShell.AddArgument($Variables)
    [void]$powerShell.AddArgument($DisplayLimit)

    $Worker.ActionName = $ActionName
    $Worker.StartedAt = [datetimeoffset]::Now
    $Worker.StopRequestedAt = $null
    $Worker.PowerShell = $powerShell
    $Worker.AsyncResult = $powerShell.BeginInvoke()
    $Worker.ActionCount++
}
