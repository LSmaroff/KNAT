function Get-KNATPrintJobInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowEmptyCollection()][string[]]$PrinterName = @(),
        [AllowNull()][object]$Context
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ownsContext = ($null -eq $Context)
    $warnings = New-Object System.Collections.Generic.List[string]
    $source = 'PrintManagement'
    try {
        if ($ownsContext) {
            $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        }

        $jobs = New-Object System.Collections.Generic.List[object]
        $getPrinter = Get-Command -Name 'Get-Printer' -ErrorAction SilentlyContinue
        $getPrintJob = Get-Command -Name 'Get-PrintJob' -ErrorAction SilentlyContinue
        $usedPrintManagement = ($null -ne $getPrinter -and $null -ne $getPrintJob)
        if ($usedPrintManagement) {
            try {
                $printerParameters = @{ ErrorAction = 'Stop' }
                if ($null -ne $Context.CimSession) { $printerParameters.CimSession = $Context.CimSession }
                $printers = @(Get-Printer @printerParameters)
                if ($PrinterName.Count -gt 0) {
                    $printers = @($printers | Where-Object {
                        $currentName = [string]$_.Name
                        $matched = $false
                        foreach ($requestedName in $PrinterName) {
                            if ($currentName -like $requestedName) { $matched = $true; break }
                        }
                        $matched
                    })
                }
                foreach ($printer in $printers) {
                    $jobParameters = @{ PrinterObject = $printer; ErrorAction = 'Stop' }
                    if ($null -ne $Context.CimSession) { $jobParameters.CimSession = $Context.CimSession }
                    foreach ($job in @(Get-PrintJob @jobParameters)) { $jobs.Add($job) }
                }
            }
            catch {
                $warnings.Add("PrintManagement job inventory failed; CIM fallback was used. $($_.Exception.Message)")
                $jobs.Clear()
                $usedPrintManagement = $false
            }
        }

        if (-not $usedPrintManagement) {
            $source = 'CIM.Win32_PrintJob'
            $fallbackJobs = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_PrintJob' -Property @(
                'JobId', 'Name', 'Document', 'Owner', 'JobStatus', 'Status',
                'TotalPages', 'PagesPrinted', 'Size', 'TimeSubmitted'
            ))
            if ($PrinterName.Count -gt 0) {
                $fallbackJobs = @($fallbackJobs | Where-Object {
                    $jobName = [string]$_.Name
                    $matched = $false
                    foreach ($requestedName in $PrinterName) {
                        if ($jobName -like ($requestedName + ',*')) { $matched = $true; break }
                    }
                    $matched
                })
            }
            foreach ($job in $fallbackJobs) { $jobs.Add($job) }
        }

        $records = foreach ($job in $jobs) {
            $jobName = [string](Get-KNATObjectPropertyValue -InputObject $job -Name 'Name')
            $printer = Get-KNATObjectPropertyValue -InputObject $job -Name 'PrinterName'
            if ([string]::IsNullOrWhiteSpace([string]$printer) -and $jobName.Contains(',')) {
                $printer = $jobName.Substring(0, $jobName.LastIndexOf(','))
            }
            # MSFT_PrintJob (PrintManagement) names the time SubmittedTime; Win32_PrintJob uses TimeSubmitted.
            $submittedValue = Get-KNATObjectPropertyValue -InputObject $job -Name 'SubmittedTime'
            if ($null -eq $submittedValue) { $submittedValue = Get-KNATObjectPropertyValue -InputObject $job -Name 'TimeSubmitted' }
            $record = [pscustomobject]@{
                PrinterName  = $printer
                JobId        = Get-KNATObjectPropertyValue -InputObject $job -Name 'ID'
                CimJobId     = Get-KNATObjectPropertyValue -InputObject $job -Name 'JobId'
                DocumentName = if ($null -ne $job.PSObject.Properties['DocumentName']) { $job.DocumentName } else { Get-KNATObjectPropertyValue -InputObject $job -Name 'Document' }
                UserName     = if ($null -ne $job.PSObject.Properties['UserName']) { $job.UserName } else { Get-KNATObjectPropertyValue -InputObject $job -Name 'Owner' }
                JobStatus    = Get-KNATObjectPropertyValue -InputObject $job -Name 'JobStatus'
                Status       = Get-KNATObjectPropertyValue -InputObject $job -Name 'Status'
                TotalPages   = Get-KNATObjectPropertyValue -InputObject $job -Name 'TotalPages'
                PagesPrinted = Get-KNATObjectPropertyValue -InputObject $job -Name 'PagesPrinted'
                SizeBytes    = Get-KNATObjectPropertyValue -InputObject $job -Name 'Size'
                SubmittedAt  = ConvertTo-KNATDateTime $submittedValue
                Source       = $source
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.PrintJobRecord')
            $record
        }

        $data = [pscustomobject]@{
            SchemaVersion = '1.0'
            ComputerName  = [string]$Target.ComputerName
            Source        = $source
            JobCount      = @($records).Count
            Jobs          = @($records | Sort-Object PrinterName, JobId, CimJobId)
            CollectedAt   = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.PrintJobInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider $source -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount 1 -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
