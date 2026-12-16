function Get-KNATGuiOperationResult {
    <#
    .SYNOPSIS
        Returns bounded per-target result rows for one GUI-selected operation.

    .DESCRIPTION
        Reads persisted target results only through Get-KNATOperationResult and
        returns the latest Tail rows, one row per target result. Collected data is
        kept in ResultData so the shared views do not expand nested inventory
        collections into thousands of rows. Returns a KNAT.GuiOperationResult
        wrapper whose Items, Warnings, and Truncated properties feed the shared GUI
        result views and notices.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Request
    )

    if ($null -eq $Request.OperationId) {
        throw 'Select an operation in the list or enter an operation ID first.'
    }
    $operationId = [guid]$Request.OperationId
    $root = [string]$Request.OperationRoot
    $tail = [int]$Request.Tail
    $warnings = New-Object 'System.Collections.Generic.List[string]'
    $truncated = $false

    # A skipped incomplete final line is reported as a warning; show it in the GUI notice
    # instead of the host.
    $readerWarnings = $null
    $results = @(Get-KNATOperationResult -OperationRoot $root -OperationId $operationId -Tail ($tail + 1) `
        -WarningVariable readerWarnings -WarningAction SilentlyContinue | Where-Object { $null -ne $_ })
    foreach ($readerWarning in @($readerWarnings)) {
        if ($null -ne $readerWarning) { $warnings.Add([string]$readerWarning.Message) }
    }
    if ($results.Count -gt $tail) {
        $truncated = $true
        $results = @($results | Select-Object -Last $tail)
    }
    if ($results.Count -eq 0) {
        $warnings.Add(("No target results (results.jsonl) were found for operation {0}." -f $operationId.ToString('D')))
    }

    $rows = @(foreach ($result in $results) {
        $targetError = ConvertTo-KNATGuiTargetError -TargetResult $result
        $row = [pscustomobject]@{
            Timestamp       = $result.Timestamp
            Target          = [string]$result.Target
            OriginalTarget  = [string]$result.OriginalTarget
            Status          = [string]$result.Status
            Succeeded       = [bool]$result.Succeeded
            Changed         = [bool]$result.Changed
            RestartRequired = [bool]$result.RestartRequired
            DurationMs      = $result.DurationMs
            Provider        = [string]$result.Provider
            Transport       = [string]$result.Transport
            ErrorCategory   = $targetError.ErrorCategory
            ErrorCode       = $targetError.ErrorCode
            ErrorSummary    = $targetError.ErrorSummary
            Function        = [string]$result.Function
            OperationId     = $operationId.ToString('D')
            ResultData      = $result.Data
        }
        $row.PSObject.TypeNames.Insert(0, 'KNAT.GuiOperationResultRow')
        $row
    })

    $wrapper = [pscustomobject]@{
        OperationId = $operationId.ToString('D')
        RowCount    = $rows.Count
        Truncated   = $truncated
        Warnings    = @($warnings.ToArray())
        Items       = $rows
    }
    $wrapper.PSObject.TypeNames.Insert(0, 'KNAT.GuiOperationResult')
    return $wrapper
}
