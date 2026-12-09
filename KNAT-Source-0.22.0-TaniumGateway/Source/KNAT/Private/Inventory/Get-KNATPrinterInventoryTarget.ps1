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
            # Win32_Printer has no JobCount property; asking for it makes the whole query invalid.
            $printers = @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Printer' -Property @(
                'Name', 'DriverName', 'PortName', 'PrinterStatus',
                'Shared', 'ShareName', 'Published', 'Default', 'Local', 'Network',
                'Comment', 'Location', 'WorkOffline'
            ))
        }
        $queryCount = 1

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

        # MSFT_Printer (PrintManagement) has no Default or WorkOffline property. Read both flags from
        # Win32_Printer and join by name in memory, so no WQL filter is built from printer names.
        $win32ByName = @{}
        if ($source -eq 'PrintManagement' -and $printers.Count -gt 0) {
            try {
                foreach ($win32Printer in @(Invoke-KNATCimQuery -Context $Context -ClassName 'Win32_Printer' -Property @('Name', 'Default', 'WorkOffline'))) {
                    $win32Name = [string](Get-KNATObjectPropertyValue -InputObject $win32Printer -Name 'Name')
                    if (-not [string]::IsNullOrEmpty($win32Name)) { $win32ByName[$win32Name] = $win32Printer }
                }
                $queryCount++
            }
            catch {
                $warnings.Add("Default and WorkOffline printer flags are unavailable. $($_.Exception.Message)")
            }
        }

        $records = foreach ($printer in $printers) {
            $printerName = [string](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Name')
            # MSFT_Printer reports the queue Type (Local or Connection; 0 or 1 as a raw CIM value)
            # instead of Local and Network flags.
            $typeValue = Get-KNATObjectPropertyValue -InputObject $printer -Name 'Type'
            $typeText = if ($null -eq $typeValue) { '' } else { [string]$typeValue }
            $localValue = Get-KNATObjectPropertyValue -InputObject $printer -Name 'Local'
            if ($null -eq $localValue -and $typeText.Length -gt 0) { $localValue = ($typeText -eq 'Local' -or $typeText -eq '0') }
            $networkValue = Get-KNATObjectPropertyValue -InputObject $printer -Name 'Network'
            if ($null -eq $networkValue -and $typeText.Length -gt 0) { $networkValue = ($typeText -eq 'Connection' -or $typeText -eq '1') }
            $flagSource = if ($win32ByName.ContainsKey($printerName)) { $win32ByName[$printerName] } else { $printer }
            $defaultValue = Get-KNATObjectPropertyValue -InputObject $flagSource -Name 'Default'
            # Win32_Printer.Default is the default printer of the querying account. On a remote
            # computer that is not the signed-in user's default, so it is reported as unknown.
            if (-not $Target.IsLocal) { $defaultValue = $null }
            $workOfflineValue = Get-KNATObjectPropertyValue -InputObject $flagSource -Name 'WorkOffline'
            $record = [pscustomobject]@{
                Name          = $printerName
                ComputerName  = [string]$Target.ComputerName
                DriverName    = [string](Get-KNATObjectPropertyValue -InputObject $printer -Name 'DriverName')
                PortName      = [string](Get-KNATObjectPropertyValue -InputObject $printer -Name 'PortName')
                PrinterStatus = Get-KNATObjectPropertyValue -InputObject $printer -Name 'PrinterStatus'
                JobCount      = Get-KNATObjectPropertyValue -InputObject $printer -Name 'JobCount'
                Shared        = [bool](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Shared')
                ShareName     = Get-KNATObjectPropertyValue -InputObject $printer -Name 'ShareName'
                Published     = [bool](Get-KNATObjectPropertyValue -InputObject $printer -Name 'Published')
                # An unknown flag is $null, never False.
                Default       = if ($null -eq $defaultValue) { $null } else { [bool]$defaultValue }
                Local         = if ($null -eq $localValue) { $null } else { [bool]$localValue }
                Network       = if ($null -eq $networkValue) { $null } else { [bool]$networkValue }
                Type          = $typeValue
                Comment       = Get-KNATObjectPropertyValue -InputObject $printer -Name 'Comment'
                Location      = Get-KNATObjectPropertyValue -InputObject $printer -Name 'Location'
                RenderingMode = Get-KNATObjectPropertyValue -InputObject $printer -Name 'RenderingMode'
                WorkOffline   = if ($null -eq $workOfflineValue) { $null } else { [bool]$workOfflineValue }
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
        return New-KNATInventoryProviderResult -Target $Target -Provider $source -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) { Remove-KNATCimQueryContext -Context $Context }
    }
}
