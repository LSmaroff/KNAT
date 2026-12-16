function Test-KNATWSManCapability {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1000, 60000)][int]$TimeoutMilliseconds = 10000
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $session = $null
    try {
        if ($null -eq (Get-Command -Name New-PSSession -ErrorAction SilentlyContinue)) {
            return New-KNATCapabilityResult -Name 'WSMan' -State 'ModuleUnavailable' -Reason 'New-PSSession is not available in this runtime.' -DurationMs $stopwatch.ElapsedMilliseconds
        }

        $sessionOption = New-PSSessionOption `
            -OpenTimeout $TimeoutMilliseconds `
            -OperationTimeout 60000
        $session = New-PSSession `
            -ComputerName $Target.ComputerName `
            -SessionOption $sessionOption `
            -ErrorAction Stop
        $evidence = [pscustomobject]@{
            SessionState = $session.State.ToString()
            ComputerName = [string]$session.ComputerName
            Transport    = 'WSMan'
        }
        return New-KNATCapabilityResult -Name 'WSMan' -State 'Available' -Evidence $evidence -DurationMs $stopwatch.ElapsedMilliseconds
    }
    catch {
        $message = $_.Exception.Message
        $state = if ($message -match 'Access is denied|unauthorized') { 'AccessDenied' }
        elseif ($message -match 'authentication|logon failure') { 'AuthenticationFailed' }
        elseif ($message -match 'timed out|timeout') { 'TimedOut' }
        else { 'Unavailable' }
        $category = if ($state -eq 'AccessDenied') { 'Authorization' }
        elseif ($state -eq 'AuthenticationFailed') { 'Authentication' }
        elseif ($state -eq 'TimedOut') { 'Timeout' }
        else { 'TransportUnavailable' }
        $errorRecord = New-KNATErrorRecord -InputErrorRecord $_ -Category $category -Target $Target.ComputerName -Transport 'WSMan' -Provider 'PowerShellRemoting'
        return New-KNATCapabilityResult -Name 'WSMan' -State $state -Reason $message -Error $errorRecord -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        if ($null -ne $session) {
            Remove-PSSession -Session $session -ErrorAction SilentlyContinue
        }
        $stopwatch.Stop()
    }
}
