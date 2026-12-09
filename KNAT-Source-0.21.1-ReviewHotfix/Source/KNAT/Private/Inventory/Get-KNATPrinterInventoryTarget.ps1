function Get-KNATPrinterInventoryTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowEmptyCollection()][string[]]$Name = @(),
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

        $printers = $null
        $getPrinter = Get-Command -Name 'Get-Printer' -ErrorAction SilentlyContinue
        if ($null -ne $getPrinter) {
            try {
                $parameters = @{ Full = $true; ErrorAction = 'Stop' }
                if ($null -ne $Context.CimSession) { $parameters.CimSession = $Context.CimSession }
                $printers = @(Get-Printer @parameters)
            }
            catch {
                $warnings.Add("PrintManagement inventory failed; CIM fallback was used. $($_.Exception.Message)")
                $printers = $null
            }
        }

        if ($null -eq $printers) {
            $source = 'CIM.Win32_Printer'
            $printers = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Printer' -Property @(
                'Name', 'DriverName', 'PortName', 'PrinterStatus', 'JobCount',
                'Shared', 'ShareName', 'Published', 'Default', 'Local', 'Network',
                'Comment', 'Location', 'WorkOffline'
            ))
        }

        if ($Name.Count -gt 0) {
            $printers = @($printers | Where-Object {
                $printerName = [string](Get-KNATObjectPropertyValue -InputObject $_ -Name 'Name')
                $matched = $false
                foreach ($requestedName in $Name) {
                    if ($printerName -like $requestedName) { $matched = $true; break }
                }
                $matched
            })
        }

        $records = foreach ($printer in $printers) {
            $record = [pscustomobject]@{
                Name          = [string](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Name')
                ComputerName  = [string]$Target.ComputerName
                DriverName    = [string](Get-KNATObjectPropertyValue -InputObject $printer -Name 'DriverName')
                PortName      = [string](Get-KNATObjectPropertyValue -InputObject $printer -Name 'PortName')
                PrinterStatus = Get-KNATObjectPropertyValue -InputObject $printer -Name 'PrinterStatus'
                JobCount      = Get-KNATObjectPropertyValue -InputObject $printer -Name 'JobCount'
                Shared        = [bool](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Shared')
                ShareName     = Get-KNATObjectPropertyValue -InputObject $printer -Name 'ShareName'
                Published     = [bool](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Published')
                Default       = [bool](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Default')
                Local         = [bool](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Local')
                Network       = [bool](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Network')
                Type          = Get-KNATObjectPropertyValue -InputObject $printer -Name 'Type'
                Comment       = Get-KNATObjectPropertyValue -InputObject $printer -Name 'Comment'
                Location      = Get-KNATObjectPropertyValue -InputObject $printer -Name 'Location'
                RenderingMode = Get-KNATObjectPropertyValue -InputObject $printer -Name 'RenderingMode'
                WorkOffline   = [bool](Get-KNATObjectPropertyValue -InputObject $printer -Name 'WorkOffline')
                Source        = $source
            }
            $record.PSObject.TypeNames.Insert(0, 'KNAT.PrinterRecord')
            $record
        }

        $data = [pscustomobject]@{
            SchemaVersion = '1.0'
            ComputerName  = [string]$Target.ComputerName
            Source        = $source
            PrinterCount  = @($records).Count
            Printers      = @($records | Sort-Object Name)
            CollectedAt   = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.PrinterInventory')
        return New-KNATInventoryProviderResult -Target $Target -Provider $source -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount 1 -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
