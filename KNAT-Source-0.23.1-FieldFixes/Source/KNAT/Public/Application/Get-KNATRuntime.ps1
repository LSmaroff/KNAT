function Get-KNATRuntime {
    <#
    .SYNOPSIS
        Returns information about the current KNAT PowerShell runtime.

    .DESCRIPTION
        Returns structured information about the current PowerShell process.
        This command performs no network or administrative operations.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ()

    $edition = if ($PSVersionTable.ContainsKey('PSEdition')) {
        [string]$PSVersionTable.PSEdition
    }
    else {
        'Desktop'
    }

    $runtimeName = if ($edition -eq 'Core') {
        'PowerShell'
    }
    else {
        'Windows PowerShell'
    }

    $architecture = if ([Environment]::Is64BitProcess) {
        'x64'
    }
    else {
        'x86'
    }

    $result = [pscustomobject]@{
        SchemaVersion       = '1.0'
        RuntimeName         = $runtimeName
        PowerShellVersion   = $PSVersionTable.PSVersion
        PowerShellEdition   = $edition
        ProcessArchitecture = $architecture
        Is64BitProcess      = [Environment]::Is64BitProcess
        IsWindows           = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)
        OperatingSystem     = [Environment]::OSVersion.VersionString
        LanguageMode        = $ExecutionContext.SessionState.LanguageMode.ToString()
        ProcessId           = $PID
    }

    $result.PSObject.TypeNames.Insert(0, 'KNAT.RuntimeInfo')
    return $result
}
