function Start-KNATConsoleProcess {
    <#
    .SYNOPSIS
        Starts a new PowerShell console window.

    .DESCRIPTION
        The only function that Start-KNATRemoteConsole uses to start a process. Unit tests
        replace this function, so no test opens a window. Returns the started process.
    #>
    [CmdletBinding()]
    [OutputType([System.Diagnostics.Process])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$FilePath,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ArgumentList
    )

    return Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -PassThru -ErrorAction Stop
}
