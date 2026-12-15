function Get-KNATHostExecutablePath {
    <#
    .SYNOPSIS
        Returns the PowerShell executable that is running KNAT.

    .DESCRIPTION
        Returns the path of the current process when it is powershell.exe or pwsh.exe.
        Another host (for example an editor) gives the console executable of the same
        PowerShell edition from $PSHOME instead.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param ()

    $processPath = $null
    try { $processPath = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName } catch { $processPath = $null }
    if (-not [string]::IsNullOrWhiteSpace($processPath)) {
        $leaf = [IO.Path]::GetFileName($processPath)
        if ($leaf -ieq 'powershell.exe' -or $leaf -ieq 'pwsh.exe') { return $processPath }
    }

    $edition = if ($PSVersionTable.ContainsKey('PSEdition')) { [string]$PSVersionTable.PSEdition } else { 'Desktop' }
    $executableName = if ($edition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
    return (Join-Path -Path $PSHOME -ChildPath $executableName)
}
