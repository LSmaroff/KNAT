function ConvertTo-KNATTargetResultStorageRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][object]$TargetResult)

    if ($TargetResult.PSObject.TypeNames -notcontains 'KNAT.TargetResult') {
        throw 'TargetResult must be a KNAT.TargetResult object.'
    }

    return [pscustomobject][ordered]@{
        SchemaVersion     = $TargetResult.SchemaVersion
        OperationId       = $TargetResult.OperationId.ToString('D')
        Timestamp         = ([datetime]$TargetResult.Timestamp).ToString('o')
        Function          = $TargetResult.Function
        Target            = $TargetResult.Target
        OriginalTarget    = $TargetResult.OriginalTarget
        TargetType        = $TargetResult.TargetType
        RowNumber         = $TargetResult.RowNumber
        Group             = $TargetResult.Group
        ReadOnly          = $TargetResult.ReadOnly
        StateChanging     = $TargetResult.StateChanging
        Succeeded         = $TargetResult.Succeeded
        Changed           = $TargetResult.Changed
        Status            = $TargetResult.Status
        RestartRequired   = $TargetResult.RestartRequired
        DurationMs        = $TargetResult.DurationMs
        Transport         = $TargetResult.Transport
        Provider          = $TargetResult.Provider
        PowerShellVersion = if ($null -ne $TargetResult.PowerShellVersion) { [string]$TargetResult.PowerShellVersion } else { $null }
        Data              = $TargetResult.Data
        Error             = $TargetResult.Error
    }
}
