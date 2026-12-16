function Get-KNATGuiOperationProgress {
    <#
    .SYNOPSIS
        Returns current or bounded historical progress for one GUI-selected operation.

    .DESCRIPTION
        Reads progress only through Get-KNATOperationProgress. History returns the
        latest Tail records and reports truncation when older records exist.
        Returns a KNAT.GuiOperationProgress wrapper whose Items, Warnings, and
        Truncated properties feed the shared GUI result views and notices.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Request,
        [switch]$History
    )

    if ($null -eq $Request.OperationId) {
        throw 'Select an operation in the list or enter an operation ID first.'
    }
    $operationId = [guid]$Request.OperationId
    $root = [string]$Request.OperationRoot
    $tail = [int]$Request.Tail
    $warnings = New-Object 'System.Collections.Generic.List[string]'
    $truncated = $false

    if ($History) {
        # A skipped incomplete final line is reported as a warning; show it in the GUI notice
        # instead of the host.
        $readerWarnings = $null
        $items = @(Get-KNATOperationProgress -OperationRoot $root -OperationId $operationId -History -Tail ($tail + 1) `
            -WarningVariable readerWarnings -WarningAction SilentlyContinue | Where-Object { $null -ne $_ })
        foreach ($readerWarning in @($readerWarnings)) {
            if ($null -ne $readerWarning) { $warnings.Add([string]$readerWarning.Message) }
        }
        if ($items.Count -gt $tail) {
            $truncated = $true
            $items = @($items | Select-Object -Last $tail)
        }
        if ($items.Count -eq 0) {
            $warnings.Add(("No progress history (progress.jsonl) was found for operation {0}." -f $operationId.ToString('D')))
        }
    }
    else {
        $items = @(Get-KNATOperationProgress -OperationRoot $root -OperationId $operationId | Where-Object { $null -ne $_ })
        if ($items.Count -eq 0) {
            $warnings.Add(("No current progress record (progress.json) was found for operation {0}." -f $operationId.ToString('D')))
        }
    }

    $wrapper = [pscustomobject]@{
        OperationId = $operationId.ToString('D')
        History     = [bool]$History
        RowCount    = $items.Count
        Truncated   = $truncated
        Warnings    = @($warnings.ToArray())
        Items       = $items
    }
    $wrapper.PSObject.TypeNames.Insert(0, 'KNAT.GuiOperationProgress')
    return $wrapper
}
