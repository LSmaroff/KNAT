function Get-KNATServiceInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowEmptyCollection()][string[]]$Name = @(),
        [AllowEmptyCollection()][string[]]$State = @(),
        [AllowEmptyCollection()][string[]]$StartMode = @(),
        [bool]$AutomaticNotRunning = $false,
        [AllowNull()][object]$Context
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ownsContext = ($null -eq $Context)
    try {
        if ($ownsContext) {
            $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        }
        $services = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Service' -Property @(
            'Name', 'DisplayName', 'Description', 'State', 'Status', 'StartMode',
            'DelayedAutoStart', 'StartName', 'PathName', 'ProcessId', 'ServiceType',
            'Started', 'AcceptStop', 'AcceptPause', 'ExitCode',
            'ServiceSpecificExitCode', 'ErrorControl', 'DesktopInteract'
        ))

        if ($Name.Count -gt 0) {
            $services = @($services | Where-Object {
                $serviceName = [string]$_.Name
                $displayName = [string]$_.DisplayName
                $matched = $false
                foreach ($requestedName in $Name) {
                    if ($serviceName -like $requestedName -or $displayName -like $requestedName) { $matched = $true; break }
                }
                $matched
            })
        }
        if ($State.Count -gt 0) {
            $services = @($services | Where-Object { [string]$_.State -in $State })
        }
        if ($StartMode.Count -gt 0) {
            $services = @($services | Where-Object { [string]$_.StartMode -in $StartMode })
        }
        if ($AutomaticNotRunning) {
            $services = @($services | Where-Object { $_.StartMode -eq 'Auto' -and $_.State -ne 'Running' })
        }

        $records = foreach ($service in $services) {
            $record = [pscustomobject]@{
                Name                    = [string]$service.Name
                DisplayName             = [string]$service.DisplayName
                Description             = if ([string]::IsNullOrWhiteSpace([string]$service.Description)) { $null } else { [string]$service.Description }
                State                   = [string]$service.State
                Status                  = [string]$service.Status
                StartMode               = [string]$service.StartMode
                DelayedAutoStart        = [bool]$service.DelayedAutoStart
                StartName               = if ([string]::IsNullOrWhiteSpace([string]$service.StartName)) { $null } else { [string]$service.StartName }
                PathName                = if ([string]::IsNullOrWhiteSpace([string]$service.PathName)) { $null } else { [string]$service.PathName }
                ProcessId               = [uint32]$service.ProcessId
                ServiceType             = [string]$service.ServiceType
                Started                 = [bool]$service.Started
                AcceptsStop             = [bool]$service.AcceptStop
                AcceptsPause            = [bool]$service.AcceptPause
                ExitCode                = [uint32]$service.ExitCode
                ServiceSpecificExitCode = [uint32]$service.ServiceSpecificExitCode
                ErrorControl            = [string]$service.ErrorControl
                DesktopInteract         = [bool]$service.DesktopInteract
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.ServiceRecord')
            $record
        }

        $data = [pscustomobject]@{
            SchemaVersion = '1.0'
            ComputerName  = [string]$Target.ComputerName
            ServiceCount  = @($records).Count
            Services      = @($records | Sort-Object DisplayName, Name)
            CollectedAt   = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.ServiceInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'CIM' -Transport $Context.Transport -Data $data -QueryCount 1 -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
