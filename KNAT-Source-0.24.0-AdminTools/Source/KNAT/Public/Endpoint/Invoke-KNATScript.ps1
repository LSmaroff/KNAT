function Invoke-KNATScript {
    <#
    .SYNOPSIS
        Runs one of your PowerShell scripts on a computer or on this PC.

    .DESCRIPTION
        -RunOn Target copies the script to a new folder under the target's Windows\Temp,
        runs it there with Windows PowerShell (-NoProfile -ExecutionPolicy Bypass -File)
        over PowerShell remoting, and removes the copy. A script that reads a network share
        from the target may be refused access (the second hop); copy what it needs with it.

        -RunOn Local runs the script on this PC in a separate Windows PowerShell process. When
        the script has a ComputerName parameter, -ComputerName <computer> is passed to it.

        The script's output (up to 100 000 characters) and exit code are returned. Group
        Policy execution policy and application control still apply. The command needs an
        elevated session of an administrative account. One ToolInvoked event with the
        script's name and SHA-256 (never its output) is written to the KNAT application log.

    .OUTPUTS
        KNAT.ScriptRunResult: ComputerName, RunOn, ScriptName, Sha256, ExitCode, Succeeded,
        Output, OutputTruncated, DurationMs, CompletedAt.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [Parameter(Mandatory, Position = 1)][ValidateNotNullOrEmpty()][string]$Path,
        [ValidateSet('Target', 'Local')][string]$RunOn = 'Target',
        [ValidateRange(30, 14400)][int]$TimeoutSeconds = 1800,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    $fullPath = [IO.Path]::GetFullPath($Path)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) { throw "The script '$Path' was not found." }
    if ([IO.Path]::GetExtension($fullPath) -ne '.ps1') { throw 'Only .ps1 scripts can be run.' }
    $scriptName = [IO.Path]::GetFileName($fullPath)
    $resolved = Resolve-KNATRemoteOperationTarget -ComputerName $ComputerName -Configuration $Configuration
    $where = if ($RunOn -eq 'Target') { 'on ' + $resolved.ComputerName } else { 'on this PC for ' + $resolved.ComputerName }
    if (-not $PSCmdlet.ShouldProcess($resolved.ComputerName, ('Run script {0} {1}' -f $scriptName, $where))) { return }

    $sha256 = (Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash
    $clock = [Diagnostics.Stopwatch]::StartNew()
    if ($RunOn -eq 'Target') {
        $outcome = Invoke-KNATRemoteSessionOperation -ComputerName $resolved.ComputerName -IsLocal $resolved.IsLocal `
            -Operation RunScript -LocalFile $fullPath -TimeoutSeconds $TimeoutSeconds
    }
    else {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($fullPath, [ref]$tokens, [ref]$errors)
        $passName = ($null -ne $ast.ParamBlock -and @($ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'ComputerName' }).Count -gt 0)
        $nameArgument = if ($passName) { $resolved.ComputerName } else { $null }
        $outcome = Invoke-KNATLocalScript -Path $fullPath -ComputerName $nameArgument -TimeoutSeconds $TimeoutSeconds
    }
    $clock.Stop()
    $output = [string]$outcome.Output
    $truncated = $false
    if ($output.Length -gt 100000) { $output = $output.Substring(0, 100000); $truncated = $true }
    $succeeded = ($outcome.ExitCode -eq 0)

    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Invoke-KNATScript' `
            -Status $(if ($succeeded) { 'Succeeded' } else { 'Failed' }) -TargetCount 1 `
            -SucceededCount $(if ($succeeded) { 1 } else { 0 }) -FailedCount $(if ($succeeded) { 0 } else { 1 }) `
            -Message ('Script {0} ran {1} with exit code {2}.' -f $scriptName, $where, $outcome.ExitCode) `
            -Data @{ ComputerName = $resolved.ComputerName; RunOn = $RunOn; ScriptName = $scriptName; Sha256 = $sha256; ExitCode = $outcome.ExitCode }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }

    $result = [pscustomobject]@{
        SchemaVersion   = '1.0'
        ComputerName    = $resolved.ComputerName
        RunOn           = $RunOn
        ScriptName      = $scriptName
        Sha256          = $sha256
        ExitCode        = $outcome.ExitCode
        Succeeded       = $succeeded
        Output          = $output
        OutputTruncated = $truncated
        DurationMs      = [int64]$clock.Elapsed.TotalMilliseconds
        CompletedAt     = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ScriptRunResult')
    return $result
}
