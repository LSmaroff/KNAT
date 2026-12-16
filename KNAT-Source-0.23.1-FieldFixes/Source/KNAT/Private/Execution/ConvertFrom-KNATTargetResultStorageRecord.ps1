function ConvertFrom-KNATTargetResultStorageRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][object]$Record)

    $operationId = [guid]::Empty
    if (-not [guid]::TryParse([string]$Record.OperationId, [ref]$operationId) -or
        $operationId -eq [guid]::Empty) {
        throw 'Stored target result contains an invalid OperationId.'
    }

    $normalizedError = $null
    if ($null -ne $Record.Error) {
        $normalizedError = [pscustomobject]$Record.Error
        $normalizedError.PSObject.TypeNames.Insert(0, 'KNAT.ErrorRecord')
    }

    $parameters = @{
        OperationId       = $operationId
        FunctionName      = [string]$Record.Function
        Target            = [string]$Record.Target
        OriginalTarget    = $Record.OriginalTarget
        TargetType        = [string]$Record.TargetType
        RowNumber         = $Record.RowNumber
        Group             = $Record.Group
        Succeeded         = [bool]$Record.Succeeded
        Changed           = [bool]$Record.Changed
        Status            = [string]$Record.Status
        RestartRequired   = [bool]$Record.RestartRequired
        DurationMs        = [long]$Record.DurationMs
        Transport         = $Record.Transport
        Provider          = $Record.Provider
        PowerShellVersion = $Record.PowerShellVersion
        Data              = $Record.Data
        Error             = $normalizedError
        Timestamp         = [datetime]$Record.Timestamp
    }
    if ([bool]$Record.ReadOnly) { $parameters.ReadOnly = $true }
    else { $parameters.StateChanging = $true }

    return New-KNATTargetResult @parameters
}
