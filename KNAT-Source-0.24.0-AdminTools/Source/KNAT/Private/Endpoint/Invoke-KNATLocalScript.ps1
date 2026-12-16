function Invoke-KNATLocalScript {
    <#
    .SYNOPSIS
        Runs a script on this PC in a separate Windows PowerShell process and waits for it.

    .DESCRIPTION
        The only function that runs an operator's script locally. Unit tests replace it.
        Output and errors are captured through temporary files that are removed afterwards.
        A run longer than -TimeoutSeconds is stopped (exit code -1). Returns ExitCode and
        Output.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [AllowNull()][ValidatePattern('^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,252})$')][string]$ComputerName,
        [ValidateRange(30, 14400)][int]$TimeoutSeconds = 1800
    )
    if ($Path.Contains('"')) { throw 'The script path cannot contain quotation marks.' }
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $argumentList = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f $Path
    if (-not [string]::IsNullOrWhiteSpace($ComputerName)) { $argumentList += ' -ComputerName {0}' -f $ComputerName }
    $outputFile = [IO.Path]::GetTempFileName()
    $errorFile = [IO.Path]::GetTempFileName()
    try {
        $process = Start-Process -FilePath $powershell -ArgumentList $argumentList -NoNewWindow -PassThru `
            -RedirectStandardOutput $outputFile -RedirectStandardError $errorFile -ErrorAction Stop
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { }
            return [pscustomobject]@{ ExitCode = -1; Output = "The script did not finish within $TimeoutSeconds seconds and was stopped." }
        }
        $process.WaitForExit()
        $text = [IO.File]::ReadAllText($outputFile)
        $errorText = [IO.File]::ReadAllText($errorFile)
        if (-not [string]::IsNullOrWhiteSpace($errorText)) { $text = $text + [Environment]::NewLine + $errorText }
        return [pscustomobject]@{ ExitCode = [int]$process.ExitCode; Output = $text }
    }
    finally {
        Remove-Item -LiteralPath $outputFile, $errorFile -Force -ErrorAction SilentlyContinue
    }
}
