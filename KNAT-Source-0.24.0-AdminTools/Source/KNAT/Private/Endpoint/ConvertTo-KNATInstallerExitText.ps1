function ConvertTo-KNATInstallerExitText {
    <#
    .SYNOPSIS
        Explains an installer exit code and says whether it means success and a restart.
    .DESCRIPTION
        Knows the Windows Installer, wusa.exe, and dism.exe codes that KNAT sees most.
        Returns Succeeded, RestartRequired, and Text.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][int]$ExitCode)
    $known = @{
        0          = @($true, $false, 'Completed.')
        3010       = @($true, $true, 'Completed. A restart is needed to finish.')
        1641       = @($true, $true, 'Completed. The installer started a restart.')
        2359302    = @($true, $false, 'The update is already installed.')
        -2145124329 = @($false, $false, 'The update does not apply to this computer.')
        1605       = @($false, $false, 'The program is not installed (Windows Installer 1605).')
        1618       = @($false, $false, 'Another installation is running. Try again when it has finished (1618).')
        1603       = @($false, $false, 'The installer failed (Windows Installer 1603). See the installer log on the computer.')
        87         = @($false, $false, 'The installer rejected its arguments (87).')
        5          = @($false, $false, 'Access is denied (5).')
    }
    if ($known.ContainsKey($ExitCode)) {
        $entry = $known[$ExitCode]
        return [pscustomobject]@{ Succeeded = [bool]$entry[0]; RestartRequired = [bool]$entry[1]; Text = [string]$entry[2] }
    }
    return [pscustomobject]@{ Succeeded = $false; RestartRequired = $false; Text = ('The installer ended with exit code {0} (0x{1:X8}).' -f $ExitCode, $ExitCode) }
}
