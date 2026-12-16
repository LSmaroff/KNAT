function Get-KNATUserProfileTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [bool]$IncludeSpecial = $false,
        [AllowNull()][object]$Context
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ownsContext = ($null -eq $Context)
    $warnings = New-Object System.Collections.Generic.List[string]
    $source = 'CIM.Win32_UserProfile'
    try {
        if ($ownsContext) {
            $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        }
        $profiles = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_UserProfile' -Property @(
                'SID', 'LocalPath', 'Loaded', 'Special', 'LastUseTime', 'RoamingConfigured', 'Status'))
        $now = [datetime]::Now
        $records = foreach ($profile in $profiles) {
            $special = [bool](Get-KNATObjectPropertyValue -InputObject $profile -Name 'Special')
            if ($special -and -not $IncludeSpecial) { continue }
            $sid = [string](Get-KNATObjectPropertyValue -InputObject $profile -Name 'SID')
            $localPath = [string](Get-KNATObjectPropertyValue -InputObject $profile -Name 'LocalPath')
            # The account name is looked up from the SID on this computer; a deleted account
            # keeps its SID and has no name.
            $accountName = $null
            try {
                $accountName = ([System.Security.Principal.SecurityIdentifier]$sid).Translate([System.Security.Principal.NTAccount]).Value
            }
            catch { $accountName = $null }
            $lastUse = ConvertTo-KNATDateTime -Value (Get-KNATObjectPropertyValue -InputObject $profile -Name 'LastUseTime')
            $record = [pscustomobject]@{
                ComputerName      = [string]$Target.ComputerName
                UserName          = $accountName
                FolderName        = $(if ([string]::IsNullOrWhiteSpace($localPath)) { $null } else { Split-Path -Path $localPath -Leaf })
                LocalPath         = $localPath
                Sid               = $sid
                Loaded            = [bool](Get-KNATObjectPropertyValue -InputObject $profile -Name 'Loaded')
                Special           = $special
                LastUseTime       = $lastUse
                DaysSinceLastUse  = $(if ($null -eq $lastUse) { $null } else { [int][math]::Floor(($now - $lastUse).TotalDays) })
                RoamingConfigured = [bool](Get-KNATObjectPropertyValue -InputObject $profile -Name 'RoamingConfigured')
                Status            = Get-KNATObjectPropertyValue -InputObject $profile -Name 'Status'
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.UserProfileRecord')
            $record
        }
        $sorted = @($records | Sort-Object -Property @{ Expression = { if ($null -eq $_.DaysSinceLastUse) { [int]::MaxValue } else { $_.DaysSinceLastUse } }; Descending = $true })
        $data = [pscustomobject]@{
            SchemaVersion = '1.0'
            ComputerName  = [string]$Target.ComputerName
            Source        = $source
            ProfileCount  = $sorted.Count
            LoadedCount   = @($sorted | Where-Object { $_.Loaded }).Count
            Profiles      = $sorted
            CollectedAt   = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.UserProfileInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider $source -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount 1 -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
