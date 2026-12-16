function Test-KNATSmbCapability {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(100, 60000)][int]$TimeoutMilliseconds = 3000
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    try {
        if (-not (Test-KNATTcpPort -ComputerName $Target.ComputerName -Port 445 -TimeoutMilliseconds $TimeoutMilliseconds)) {
            return New-KNATCapabilityResult -Name 'Smb' -State 'Unavailable' -Reason 'TCP port 445 did not accept a connection.' -DurationMs $stopwatch.ElapsedMilliseconds
        }

        $sharePath = '\\{0}\C$' -f $Target.ComputerName
        try {
            $null = Get-Item -LiteralPath $sharePath -ErrorAction Stop
            return New-KNATCapabilityResult -Name 'Smb' -State 'Available' -Evidence ([pscustomobject]@{ SharePath = $sharePath; Access = 'Read' }) -DurationMs $stopwatch.ElapsedMilliseconds
        }
        catch {
            $message = $_.Exception.Message
            $state = if ($message -match 'Access is denied|unauthorized|logon failure') { 'AccessDenied' } else { 'Unavailable' }
            $category = if ($state -eq 'AccessDenied') { 'Authorization' } else { 'TransportUnavailable' }
            $errorRecord = New-KNATErrorRecord -InputErrorRecord $_ -Category $category -Target $Target.ComputerName -Transport 'SMB' -Provider 'AdministrativeShare'
            return New-KNATCapabilityResult -Name 'Smb' -State $state -Reason $message -Error $errorRecord -DurationMs $stopwatch.ElapsedMilliseconds
        }
    }
    finally {
        $stopwatch.Stop()
    }
}
