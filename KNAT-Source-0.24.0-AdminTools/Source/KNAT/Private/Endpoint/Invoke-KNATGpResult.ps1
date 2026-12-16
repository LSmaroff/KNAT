function Invoke-KNATGpResult {
    <#
    .SYNOPSIS
        Runs gpresult.exe on this computer and waits for it.

    .DESCRIPTION
        The only function that starts gpresult.exe. Unit tests replace it. The argument list
        is built by Export-KNATGroupPolicyReport from checked values. Output is captured
        through temporary files, which are removed afterwards. A run that takes longer than
        -TimeoutSeconds is stopped. Returns ExitCode, TimedOut, and Output.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ArgumentList,
        [ValidateRange(10, 1800)][int]$TimeoutSeconds = 300
    )

    $filePath = Join-Path -Path $env:SystemRoot -ChildPath 'System32\gpresult.exe'
    $outputFile = [IO.Path]::GetTempFileName()
    $errorFile = [IO.Path]::GetTempFileName()
    try {
        $process = Start-Process -FilePath $filePath -ArgumentList $ArgumentList -NoNewWindow -PassThru `
            -RedirectStandardOutput $outputFile -RedirectStandardError $errorFile -ErrorAction Stop
        $timedOut = -not $process.WaitForExit($TimeoutSeconds * 1000)
        if ($timedOut) {
            try { $process.Kill() } catch { }
            return [pscustomobject]@{ ExitCode = -1; TimedOut = $true; Output = '' }
        }
        $process.WaitForExit()
        $output = (@(Get-Content -LiteralPath $outputFile -ErrorAction SilentlyContinue) + @(Get-Content -LiteralPath $errorFile -ErrorAction SilentlyContinue)) -join ' '
        return [pscustomobject]@{ ExitCode = [int]$process.ExitCode; TimedOut = $false; Output = $output }
    }
    finally {
        Remove-Item -LiteralPath $outputFile, $errorFile -Force -ErrorAction SilentlyContinue
    }
}
