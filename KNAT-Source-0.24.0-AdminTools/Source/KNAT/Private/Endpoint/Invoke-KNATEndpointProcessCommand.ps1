function Invoke-KNATEndpointProcessCommand {
    <#
    .SYNOPSIS
        Starts one fixed command line on an endpoint through Win32_Process.Create.

    .DESCRIPTION
        Used for the endpoint actions that run a Windows tool on the target (logoff.exe,
        ipconfig.exe, gpupdate.exe, and the spool-folder clean-up). The command line is built
        by KNAT from constants and validated numbers, never from free text. Create returns as
        soon as the process has started, so the exit code of the tool is not known; with
        -WaitForExitSeconds the function waits, with read-only queries, until the process is
        gone.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Context,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$CommandLine,
        [ValidateRange(0, 600)][int]$WaitForExitSeconds = 0
    )

    $methodResult = Invoke-KNATEndpointCimMethod -Context $Context -ClassName 'Win32_Process' `
        -MethodName 'Create' -Arguments @{ CommandLine = $CommandLine }
    $returnCode = Get-KNATEndpointMethodReturnCode -MethodResult $methodResult
    $createdProcessId = $null
    $first = @($methodResult | Where-Object { $null -ne $_ }) | Select-Object -First 1
    if ($null -ne $first) {
        $processIdProperty = $first.PSObject.Properties['ProcessId']
        if ($null -ne $processIdProperty -and $null -ne $processIdProperty.Value) {
            $createdProcessId = [long]$processIdProperty.Value
        }
    }

    $exited = $null
    if ($returnCode -eq 0 -and $WaitForExitSeconds -gt 0 -and $null -ne $createdProcessId -and $createdProcessId -gt 0) {
        $exited = $false
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while ($true) {
            try {
                $running = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Process' `
                        -Filter ('ProcessId = {0}' -f $createdProcessId) -Property @('ProcessId') | Where-Object { $null -ne $_ })
            }
            catch { break }
            if ($running.Count -eq 0) { $exited = $true; break }
            if ($clock.Elapsed.TotalSeconds -ge $WaitForExitSeconds) { break }
            Start-Sleep -Milliseconds 250
        }
        $clock.Stop()
    }

    return [pscustomobject]@{
        CommandLine = $CommandLine
        ReturnCode  = $returnCode
        Accepted    = ($returnCode -eq 0)
        ProcessId   = $createdProcessId
        Exited      = $exited
        Text        = ConvertTo-KNATEndpointReturnCodeText -Kind Process -ReturnCode $returnCode
    }
}
