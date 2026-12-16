function Get-KNATProcessInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowEmptyCollection()][string[]]$Name = @(),
        [AllowEmptyCollection()][uint32[]]$ProcessId = @(),
        [bool]$IncludeOwner = $false,
        [bool]$IncludeCommandLine = $false,
        [AllowNull()][object]$Context
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ownsContext = ($null -eq $Context)
    $warnings = New-Object System.Collections.Generic.List[string]
    $queryCount = 0
    try {
        if ($ownsContext) {
            $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        }

        $properties = @(
            'Name', 'ProcessId', 'ParentProcessId', 'SessionId', 'ExecutablePath',
            'CreationDate', 'WorkingSetSize', 'PrivatePageCount', 'ThreadCount',
            'HandleCount', 'Priority'
        )
        if ($IncludeCommandLine) { $properties += 'CommandLine' }

        $processes = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Process' -Property $properties)
        $queryCount++

        if ($Name.Count -gt 0) {
            $processes = @($processes | Where-Object {
                $candidateName = [string]$_.Name
                $matched = $false
                foreach ($requestedName in $Name) {
                    if ($candidateName -like $requestedName) { $matched = $true; break }
                }
                $matched
            })
        }
        if ($ProcessId.Count -gt 0) {
            $processes = @($processes | Where-Object { [uint32]$_.ProcessId -in $ProcessId })
        }

        $ownerFailureCount = 0
        $records = foreach ($process in $processes) {
            $owner = $null
            if ($IncludeOwner) {
                try {
                    $ownerParameters = @{ InputObject = $process; MethodName = 'GetOwner'; ErrorAction = 'Stop' }
                    $ownerTimeout = Get-KNATCimOperationTimeout -Context $Context
                    if ($null -ne $ownerTimeout) { $ownerParameters.OperationTimeoutSec = $ownerTimeout }
                    $ownerResult = Invoke-CimMethod @ownerParameters
                    if ([uint32]$ownerResult.ReturnValue -eq 0 -and
                        -not [string]::IsNullOrWhiteSpace([string]$ownerResult.User)) {
                        $owner = if ([string]::IsNullOrWhiteSpace([string]$ownerResult.Domain)) {
                            [string]$ownerResult.User
                        }
                        else {
                            '{0}\{1}' -f $ownerResult.Domain, $ownerResult.User
                        }
                    }
                    else {
                        $ownerFailureCount++
                    }
                }
                catch {
                    $ownerFailureCount++
                }
            }

            $record = [pscustomobject]@{
                Name               = [string]$process.Name
                ProcessId          = [uint32]$process.ProcessId
                ParentProcessId    = [uint32]$process.ParentProcessId
                SessionId          = [uint32]$process.SessionId
                ExecutablePath     = if ([string]::IsNullOrWhiteSpace([string]$process.ExecutablePath)) { $null } else { [string]$process.ExecutablePath }
                StartTime          = ConvertTo-KNATDateTime $process.CreationDate
                WorkingSetBytes    = [uint64]$process.WorkingSetSize
                PrivateMemoryBytes = [uint64]$process.PrivatePageCount
                ThreadCount        = [uint32]$process.ThreadCount
                HandleCount        = [uint32]$process.HandleCount
                Priority           = [uint32]$process.Priority
                Owner              = $owner
                CommandLine        = if ($IncludeCommandLine -and -not [string]::IsNullOrWhiteSpace([string]$process.CommandLine)) { [string]$process.CommandLine } else { $null }
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.ProcessRecord')
            $record
        }
        if ($IncludeOwner -and $ownerFailureCount -gt 0) {
            $warnings.Add("Owner information was unavailable for $ownerFailureCount process record(s).")
        }

        $data = [pscustomobject]@{
            SchemaVersion      = '1.0'
            ComputerName       = [string]$Target.ComputerName
            IncludeOwner       = $IncludeOwner
            IncludeCommandLine = $IncludeCommandLine
            ProcessCount       = @($records).Count
            Processes          = @($records | Sort-Object Name, ProcessId)
            CollectedAt        = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.ProcessInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'CIM' -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
