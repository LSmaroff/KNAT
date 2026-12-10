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
    try {
        try {
            Initialize-KNATWtsApi
            foreach ($session in @([KNAT.Native.WtsApi]::Enumerate(
                [string]$Target.ComputerName, [bool]$Target.IsLocal))) {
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
                }
                $record.PSObject.TypeNames.Insert(0, 'KNAT.SessionRecord')
                $records.Add($record)
            }
        }
        catch {
            $provider = 'QUserFallback'
            $transport = if ($Target.IsLocal) { 'LocalProcess' } else { 'RemoteTerminalServices' }
            $warnings.Add("Terminal Services API inventory was unavailable. $($_.Exception.Message)")
            $quserPath = Join-Path -Path $env:SystemRoot -ChildPath 'System32\quser.exe'
            if (-not (Test-Path -LiteralPath $quserPath -PathType Leaf)) {
                throw 'Neither the Terminal Services API nor quser.exe was available.'
            }
            $arguments = @()
            if (-not $Target.IsLocal) { $arguments += "/server:$($Target.ComputerName)" }
            $lines = @(& $quserPath @arguments 2>&1)
            if ($LASTEXITCODE -ne 0) {
                throw "quser.exe returned exit code $LASTEXITCODE. $($lines -join ' ')"
            }
            $warnings.Add('Fallback session output was captured as raw text because localized quser columns are not parsed.')
        }

        $activeCount = @($records | Where-Object IsActive).Count
        $disconnectedCount = @($records | Where-Object IsDisconnected).Count
        $data = [pscustomobject]@{
            SchemaVersion     = '1.0'
            ComputerName      = [string]$Target.ComputerName
            SessionCount      = $records.Count
            ActiveSessionCount = $activeCount
            DisconnectedSessionCount = $disconnectedCount
            Sessions          = $records.ToArray()
            CollectionProvider = $provider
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
