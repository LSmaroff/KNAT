function Invoke-KNATGuiActionWork {
    <#
    .SYNOPSIS
        Runs one GUI action body and prepares everything the window needs to show it.
    .DESCRIPTION
        Runs inside the GUI background worker, in the KNAT module scope. The action body is
        passed as text and re-created here, so it never runs in the window's runspace. Only
        the variables named in -Variables are visible to it. An $ActionPayload hashtable is
        available for values the window needs after completion (for example a loaded plan).

        Normalization, notices, the display limit, Table display rows, and JSON text are all
        produced here so that large results do not stall the window. The function always
        returns one KNAT.GuiActionOutcome; a failure inside the body becomes Status Failed.
        A pipeline stop is not caught and ends the invocation as Stopped.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][string]$ActionName,
        [Parameter(Mandatory)][string]$WorkText,
        [AllowNull()][hashtable]$Variables,
        [ValidateRange(0, 5000)][int]$DisplayLimit = 0
    )

    $startedAt = [datetimeoffset]::Now
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $actionPayload = @{}
    $outcome = [ordered]@{
        ActionName           = $ActionName
        Status               = 'Completed'
        StartedAt            = $startedAt
        ElapsedMilliseconds  = 0
        RawResults           = @()
        Results              = @()
        DisplayRows          = @()
        JsonText             = '[]'
        Notice               = $null
        DisplayLimitApplied  = $false
        ErrorType            = $null
        ErrorMessage         = $null
        Payload              = $actionPayload
    }

    try {
        $workBlock = [scriptblock]::Create($WorkText)
        $rawResults = @(& {
            param($KNATGuiWorkVariables, $KNATGuiWorkBlock, $ActionPayload)
            foreach ($KNATGuiWorkVariableName in @($KNATGuiWorkVariables.Keys)) {
                Set-Variable -Name $KNATGuiWorkVariableName -Value $KNATGuiWorkVariables[$KNATGuiWorkVariableName]
            }
            & $KNATGuiWorkBlock
        } $(if ($null -eq $Variables) { @{} } else { $Variables }) $workBlock $actionPayload)

        $results = @(ConvertTo-KNATGuiResultCollection -InputObject $rawResults)
        $notice = Get-KNATGuiResultNotice -InputObject $rawResults
        if ($DisplayLimit -gt 0 -and $results.Count -gt $DisplayLimit) {
            $results = @($results | Select-Object -First $DisplayLimit)
            $displayNotice = "The GUI displayed the first $DisplayLimit rows. Refine the filter for a smaller result set."
            $notice = if ([string]::IsNullOrWhiteSpace($notice)) { $displayNotice } else { "$notice $displayNotice" }
            $outcome.DisplayLimitApplied = $true
        }
        $outcome.RawResults = $rawResults
        $outcome.Results = $results
        $outcome.Notice = $notice
        $outcome.DisplayRows = @(ConvertTo-KNATGuiDisplayRow -InputObject $results)
        if ($results.Count -gt 0) {
            $outcome.JsonText = [string]($results | ConvertTo-Json -Depth 12)
        }
    }
    catch [System.Management.Automation.PipelineStoppedException] {
        throw
    }
    catch {
        $outcome.Status = 'Failed'
        $outcome.ErrorType = $_.Exception.GetType().FullName
        $outcome.ErrorMessage = $_.Exception.Message
        $errorRow = [pscustomobject]@{
            Action       = $ActionName
            Status       = 'Failed'
            ErrorType    = $outcome.ErrorType
            ErrorMessage = $outcome.ErrorMessage
        }
        $outcome.RawResults = @()
        $outcome.Results = @($errorRow)
        $outcome.DisplayRows = @(ConvertTo-KNATGuiDisplayRow -InputObject @($errorRow))
        $outcome.JsonText = [string](@($errorRow) | ConvertTo-Json -Depth 4)
        $outcome.Notice = $null
    }

    $stopwatch.Stop()
    $outcome.ElapsedMilliseconds = [long]$stopwatch.ElapsedMilliseconds
    $result = [pscustomobject]$outcome
    $result.PSObject.TypeNames.Insert(0, 'KNAT.GuiActionOutcome')
    return $result
}
