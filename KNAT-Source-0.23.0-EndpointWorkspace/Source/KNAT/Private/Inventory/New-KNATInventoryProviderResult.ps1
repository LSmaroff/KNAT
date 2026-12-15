function New-KNATInventoryProviderResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Provider,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Transport,
        [Parameter(Mandatory)][object]$Data,
        [AllowEmptyCollection()][string[]]$Warnings = @(),
        [ValidateRange(0, [int]::MaxValue)][int]$QueryCount = 0,
        [ValidateRange(0, [long]::MaxValue)][long]$DurationMs = 0
    )

    if ($Target.PSObject.TypeNames -notcontains 'KNAT.Target') {
        throw 'Target must be a KNAT.Target object.'
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        ComputerName  = [string]$Target.ComputerName
        Target        = $Target
        Provider      = $Provider
        Transport     = $Transport
        Data          = $Data
        Warnings      = @($Warnings)
        QueryCount    = $QueryCount
        DurationMs    = $DurationMs
        CollectedAt   = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.InventoryProviderResult')
    return $result
}
