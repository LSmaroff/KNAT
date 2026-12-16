function New-KNATTaniumQuestionVariableSet {
    <#
    .SYNOPSIS
        Builds the query name and variables of a live-question request or refresh.

    .DESCRIPTION
        Filter: {"any": true, "filters": [...]} with one EQ entry per target name and, for a name
        without a dot, a STARTS_WITH "<name>." entry (the reference syntax uses any for OR).
        first = 100, expectedCount = the number of targets, stableWaitTime = the stable wait.

        maxWaitTime (when -UseMaxWaitTime): the guide shows this source.ts option in one example
        without describing it. KNAT sends the smaller of the seconds left until its own deadline
        and three quarters of the request timeout (at least 1), so that if Gateway holds the
        response open until maxWaitTime, the request still ends before its HTTP timeout. KNAT's
        own deadline stays the bound of the whole wait.

        -Refresh adds the refresh cursor (collectionInfo.startCursor) and selects the refresh
        document. Returns QueryName and Variables.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [string[]]$Targets,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Sensor,

        [Parameter(Mandatory)]
        [ValidateRange(1, 120)]
        [int]$StableWaitSeconds,

        [bool]$UseMaxWaitTime = $true,

        [ValidateRange(0, [int]::MaxValue)]
        [int]$RemainingSeconds = 0,

        [ValidateRange(1, 300)]
        [int]$TimeoutSeconds = 60,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$Refresh
    )

    $filters = New-Object System.Collections.Generic.List[object]
    foreach ($target in $Targets) {
        $filters.Add([ordered]@{ path = 'name'; op = 'EQ'; value = $target })
        if ($target.IndexOf('.') -lt 0) {
            $filters.Add([ordered]@{ path = 'name'; op = 'STARTS_WITH'; value = ($target + '.') })
        }
    }

    $variables = [ordered]@{}
    if (-not [string]::IsNullOrEmpty($Refresh)) {
        $variables['refresh'] = $Refresh
    }
    $variables['first'] = 100
    $variables['filter'] = [ordered]@{ any = $true; filters = [object[]]$filters.ToArray() }
    $variables['expectedCount'] = $Targets.Count
    $variables['stableWaitTime'] = $StableWaitSeconds
    if ($UseMaxWaitTime) {
        $serverWait = [Math]::Min($RemainingSeconds, [int][Math]::Floor($TimeoutSeconds * 0.75))
        $variables['maxWaitTime'] = [int][Math]::Max(1, $serverWait)
    }
    $variables['sensorName'] = $Sensor

    $baseName = if ($UseMaxWaitTime) { 'KnatLiveQuestion' } else { 'KnatLiveQuestionNoMaxWait' }
    $queryName = if ([string]::IsNullOrEmpty($Refresh)) { $baseName } else { $baseName + 'Refresh' }
    return [pscustomobject]@{
        QueryName = $queryName
        Variables = $variables
    }
}
