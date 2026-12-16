function Test-KNATEndpointProtectedProcess {
    <#
    .SYNOPSIS
        Tests whether a process must never be ended by KNAT.

    .DESCRIPTION
        True for process IDs 0 and 4 and for the image names System, csrss.exe, wininit.exe,
        winlogon.exe, lsass.exe, services.exe, and smss.exe, with or without the .exe ending.
        Ending one of them stops or crashes Windows. Performs no network activity.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [AllowNull()][object]$ProcessId,
        [AllowNull()][string]$Name
    )

    if ($null -ne $ProcessId) {
        $number = [long]$ProcessId
        if ($number -eq 0 -or $number -eq 4) { return $true }
    }
    if (-not [string]::IsNullOrWhiteSpace($Name)) {
        $protectedNames = @('System', 'System Idle Process', 'csrss.exe', 'wininit.exe', 'winlogon.exe', 'lsass.exe', 'services.exe', 'smss.exe')
        $candidate = $Name.Trim()
        foreach ($protectedName in $protectedNames) {
            if ([string]::Equals($candidate, $protectedName, [StringComparison]::OrdinalIgnoreCase) -or
                [string]::Equals($candidate + '.exe', $protectedName, [StringComparison]::OrdinalIgnoreCase)) {
                return $true
            }
        }
    }
    return $false
}
