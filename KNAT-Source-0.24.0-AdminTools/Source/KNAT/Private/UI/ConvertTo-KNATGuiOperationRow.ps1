function ConvertTo-KNATGuiOperationRow {
    <#
    .SYNOPSIS
        Flattens a KNAT.Operation record into one GUI operation-history row.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Operation
    )

    $operationIdText = [string]$Operation.OperationId
    $parsedOperationId = [guid]::Empty
    if ([guid]::TryParse($operationIdText, [ref]$parsedOperationId)) {
        $operationIdText = $parsedOperationId.ToString('D')
    }

    $durationText = $null
    $durationProperty = $Operation.PSObject.Properties['Duration']
    if ($null -ne $durationProperty -and $null -ne $durationProperty.Value) {
        try {
            $durationText = ([timespan]$durationProperty.Value).ToString('c')
        }
        catch {
            $durationText = [string]$durationProperty.Value
        }
    }

    $powerShellText = (('{0} {1}' -f [string]$Operation.PowerShellVersion, [string]$Operation.PowerShellEdition).Trim())

    $row = [pscustomobject]@{
        OperationId     = $operationIdText
        Function        = [string]$Operation.Function
        Category        = [string]$Operation.Category
        Status          = [string]$Operation.Status
        ReadOnly        = [bool]$Operation.ReadOnly
        StartTime       = $Operation.StartTime
        EndTime         = $Operation.EndTime
        Duration        = $durationText
        TargetCount     = [int]$Operation.TargetCount
        CompletedCount  = [int]$Operation.CompletedCount
        SucceededCount  = [int]$Operation.SucceededCount
        FailedCount     = [int]$Operation.FailedCount
        SkippedCount    = [int]$Operation.SkippedCount
        CancelledCount  = [int]$Operation.CancelledCount
        TimedOutCount   = [int]$Operation.TimedOutCount
        Operator        = [string]$Operation.Operator
        SourceComputer  = [string]$Operation.SourceComputer
        PowerShell      = $powerShellText
        ReadError       = $null
    }
    $row.PSObject.TypeNames.Insert(0, 'KNAT.GuiOperationRow')
    return $row
}
