function Get-KNATSessionInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $warnings = New-Object System.Collections.Generic.List[string]
    $records = New-Object System.Collections.Generic.List[object]
    $provider = 'TerminalServicesApi'
    $transport = if ($Target.IsLocal) { 'LocalWTS' } else { 'RemoteWTS' }
    $rawSessionText = $null
    try {
        try {
            Initialize-KNATWtsApi
            # The enumeration gives up after TimeoutSeconds: a remote computer that does not
            # answer the Terminal Services RPC call would otherwise block for an unbounded time.
            $enumerationTimeoutMilliseconds = [int][Math]::Min([long]$TimeoutSeconds * 1000, [long][int]::MaxValue)
            foreach ($session in @([KNAT.Native.WtsApi]::Enumerate(
                [string]$Target.ComputerName, [bool]$Target.IsLocal, $enumerationTimeoutMilliseconds))) {
                $accountName = if ([string]::IsNullOrWhiteSpace([string]$session.UserName)) {
                    $null
                }
                elseif ([string]::IsNullOrWhiteSpace([string]$session.DomainName)) {
                    [string]$session.UserName
                }
                else {
                    '{0}\{1}' -f $session.DomainName, $session.UserName
                }
                $record = [pscustomobject]@{
                    ComputerName  = [string]$Target.ComputerName
                    SessionId     = [int]$session.SessionId
                    SessionName   = [string]$session.SessionName
                    State         = [string]$session.State
                    IsActive      = ([string]$session.State -eq 'Active')
                    IsDisconnected = ([string]$session.State -eq 'Disconnected')
                    IsConsole     = ([string]$session.SessionName -eq 'console')
                    UserName      = [string]$session.UserName
                    Domain        = [string]$session.DomainName
                    AccountName   = $accountName
                    ClientName    = [string]$session.ClientName
                    ClientAddress = [string]$session.ClientAddress
                    ProtocolType  = [uint16]$session.ProtocolType
                    LogonTime     = $session.LogonTime
                    IdleTime      = $session.IdleTime
                }
                $record.PSObject.TypeNames.Insert(0, 'KNAT.SessionRecord')
                $records.Add($record)
            }
        }
        catch {
            # quser.exe uses the same RPC interface, so after a timeout it would block as well.
            $timeoutFailure = $_.Exception
            while ($null -ne $timeoutFailure -and $timeoutFailure -isnot [System.TimeoutException]) {
                $timeoutFailure = $timeoutFailure.InnerException
            }
            if ($null -ne $timeoutFailure) { throw $timeoutFailure }
            $records.Clear()
            $provider = 'QUserFallback'
            $transport = if ($Target.IsLocal) { 'LocalProcess' } else { 'RemoteTerminalServices' }
            $warnings.Add("Terminal Services API inventory was unavailable. $($_.Exception.Message)")
            $quserPath = Join-Path -Path $env:SystemRoot -ChildPath 'System32\quser.exe'
            if (-not (Test-Path -LiteralPath $quserPath -PathType Leaf)) {
                throw 'Neither the Terminal Services API nor quser.exe was available.'
            }
            $arguments = @()
            if (-not $Target.IsLocal) { $arguments += "/server:$($Target.ComputerName)" }
            $lines = @(& $quserPath @arguments 2>&1 | ForEach-Object { ([string]$_).TrimEnd() } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $exitCode = $LASTEXITCODE
            if ($exitCode -eq 1 -and $lines.Count -eq 1 -and $lines[0] -match '^No User exists for ') {
                # quser.exe exits 1 with this message when no user session exists. Only this known
                # text means "no sessions"; any other non-zero exit (access denied, RPC) still fails.
                $warnings.Add('quser.exe reported no interactive user sessions.')
                $lines = @()
            }
            elseif ($exitCode -ne 0) {
                throw "quser.exe returned exit code $exitCode. $($lines -join ' ')"
            }
            $rawSessionText = [string[]]$lines
            # The first line is the localized column header. Each further line is one user session.
            foreach ($line in @($lines | Select-Object -Skip 1)) {
                $record = [pscustomobject]@{
                    ComputerName   = [string]$Target.ComputerName
                    SessionId      = $null
                    SessionName    = $null
                    State          = $null
                    IsActive       = $null
                    IsDisconnected = $null
                    IsConsole      = $null
                    UserName       = $null
                    Domain         = $null
                    AccountName    = $null
                    ClientName     = $null
                    ClientAddress  = $null
                    ProtocolType   = $null
                    LogonTime      = $null
                    IdleTime       = $null
                    RawText        = [string]$line
                }
                $record.PSObject.TypeNames.Insert(0, 'KNAT.SessionRecord')
                $records.Add($record)
            }
            if ($records.Count -gt 0) {
                $warnings.Add('Fallback session rows hold raw quser.exe text because localized quser columns are not parsed. Session counts are unknown.')
            }
        }

        $isFallback = ($provider -eq 'QUserFallback')
        $data = [pscustomobject]@{
            SchemaVersion     = '1.0'
            ComputerName      = [string]$Target.ComputerName
            SessionCount      = if ($isFallback) { $null } else { $records.Count }
            ActiveSessionCount = if ($isFallback) { $null } else { @($records | Where-Object IsActive).Count }
            DisconnectedSessionCount = if ($isFallback) { $null } else { @($records | Where-Object IsDisconnected).Count }
            Sessions          = $records.ToArray()
            CollectionProvider = $provider
            RawSessionText    = $rawSessionText
            Warnings          = $warnings.ToArray()
            CollectedAt       = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.SessionInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider $provider `
            -Transport $transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount 1 -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
    }
}
