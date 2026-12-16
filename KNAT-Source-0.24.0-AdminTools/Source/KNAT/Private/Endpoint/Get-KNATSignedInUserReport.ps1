function Get-KNATSignedInUserReport {
    <#
    .SYNOPSIS
        Builds the signed-in user report of one resolved target.

    .DESCRIPTION
        Reads the sessions of the target with the session collector that Get-KNATSession uses
        (Terminal Services API, with its quser.exe fallback) and keeps the sessions that have
        a user, whatever their state: an active or a disconnected user loses work on a
        restart. Domain accounts are then looked up in Active Directory from the operator's
        computer. It never throws for a computer that does not answer: the report then has
        Reachable false and a warning. Read-only.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [AllowNull()][object]$Configuration,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 60,
        [ValidateRange(1, 86400)][int]$DirectoryTimeoutSeconds = 30,
        [bool]$SkipDirectoryLookup = $false
    )

    $computerName = [string]$Target.ComputerName
    $warnings = New-Object System.Collections.Generic.List[string]
    $sessions = New-Object System.Collections.Generic.List[object]
    $reachable = $true
    $provider = $null
    $signedInCount = $null
    $activeCount = $null
    $localAccountDomain = ($computerName -split '\.')[0]

    try {
        $inventory = Get-KNATSessionInventoryTarget -Target $Target -TimeoutSeconds $TimeoutSeconds
        $provider = [string]$inventory.Provider
        foreach ($warning in @($inventory.Warnings)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$warning)) { $warnings.Add([string]$warning) }
        }
        foreach ($row in @($inventory.Data.Sessions)) {
            if ($null -eq $row) { continue }
            $rawTextProperty = $row.PSObject.Properties['RawText']
            $rawText = if ($null -ne $rawTextProperty) { [string]$rawTextProperty.Value } else { $null }
            $userName = [string]$row.UserName
            if ([string]::IsNullOrWhiteSpace($userName) -and [string]::IsNullOrWhiteSpace($rawText)) { continue }

            $domain = [string]$row.Domain
            $state = if ([string]::IsNullOrWhiteSpace([string]$row.State)) { 'Unknown' } else { [string]$row.State }
            $isLocalAccount = (
                -not [string]::IsNullOrWhiteSpace($userName) -and
                -not [string]::IsNullOrWhiteSpace($domain) -and
                [string]::Equals($domain, $localAccountDomain, [StringComparison]::OrdinalIgnoreCase)
            )
            $logonTimeProperty = $row.PSObject.Properties['LogonTime']
            $idleTimeProperty = $row.PSObject.Properties['IdleTime']
            $record = [pscustomobject]@{
                ComputerName   = $computerName
                UserName       = if ([string]::IsNullOrWhiteSpace($userName)) { $null } else { $userName }
                Domain         = if ([string]::IsNullOrWhiteSpace($domain)) { $null } else { $domain }
                AccountName    = if ([string]::IsNullOrWhiteSpace($userName)) { $null } elseif ([string]::IsNullOrWhiteSpace($domain)) { $userName } else { '{0}\{1}' -f $domain, $userName }
                SessionId      = if ($null -eq $row.SessionId) { $null } else { [int]$row.SessionId }
                SessionName    = if ([string]::IsNullOrWhiteSpace([string]$row.SessionName)) { $null } else { [string]$row.SessionName }
                State          = $state
                LogonTime      = if ($null -ne $logonTimeProperty) { $logonTimeProperty.Value } else { $null }
                IdleTime       = if ($null -ne $idleTimeProperty) { $idleTimeProperty.Value } else { $null }
                DisplayName    = $null
                Title          = $null
                IsLocalAccount = $isLocalAccount
                RawText        = if ([string]::IsNullOrWhiteSpace($rawText)) { $null } else { $rawText }
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.SignedInUser')
            $sessions.Add($record)
        }
        $signedInCount = $sessions.Count
        if ($provider -ne 'QUserFallback') {
            $activeCount = @($sessions | Where-Object { $_.State -eq 'Active' }).Count
        }
    }
    catch {
        $reachable = $false
        $sessions.Clear()
        $warnings.Add(("The signed-in users of {0} could not be read. {1}" -f $computerName, ([string]$_.Exception.Message).Trim()))
    }

    $directoryLookup = 'Skipped'
    $lookupNames = @($sessions | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.UserName) -and -not $_.IsLocalAccount } |
            ForEach-Object { [string]$_.UserName } | Select-Object -Unique)
    if ($reachable -and -not $SkipDirectoryLookup -and $lookupNames.Count -gt 0) {
        $directory = Resolve-KNATSignedInUserDirectoryInfo -SamAccountName $lookupNames -Configuration $Configuration -TimeoutSeconds $DirectoryTimeoutSeconds
        if (-not $directory.Available) {
            $directoryLookup = 'Unavailable'
            $warnings.Add(("Active Directory names were not looked up. {0}" -f ([string]$directory.Message).Trim()))
        }
        else {
            $missing = New-Object System.Collections.Generic.List[string]
            foreach ($record in $sessions) {
                if ([string]::IsNullOrWhiteSpace([string]$record.UserName) -or $record.IsLocalAccount) { continue }
                $key = ([string]$record.UserName).ToLowerInvariant()
                if ($directory.Entries.ContainsKey($key)) {
                    $record.DisplayName = $directory.Entries[$key].DisplayName
                    $record.Title = $directory.Entries[$key].Title
                }
                elseif (-not $missing.Contains([string]$record.UserName)) {
                    $missing.Add([string]$record.UserName)
                }
            }
            if ($missing.Count -eq 0) {
                $directoryLookup = 'Resolved'
            }
            else {
                $directoryLookup = 'Partial'
                $warnings.Add(("Active Directory has no user named {0} in the default domain profile." -f ($missing.ToArray() -join ', ')))
            }
        }
    }

    $report = [pscustomobject]@{
        SchemaVersion      = '1.0'
        ComputerName       = $computerName
        Reachable          = $reachable
        Sessions           = [object[]]$sessions.ToArray()
        SignedInCount      = $signedInCount
        ActiveCount        = $activeCount
        DirectoryLookup    = $directoryLookup
        CollectionProvider = $provider
        Warnings           = [string[]]$warnings.ToArray()
        RetrievedAt        = [datetimeoffset]::Now
    }
    $report.PSObject.TypeNames.Insert(0, 'KNAT.SignedInUserReport')
    return $report
}
