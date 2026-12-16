function ConvertTo-KNATUptimeText {
    <#
    .SYNOPSIS
        Formats an uptime as short text such as "3 d 4 h".

    .DESCRIPTION
        Shows the two largest units: days and hours, hours and minutes, or minutes alone.
        Returns $null when the uptime is unknown or negative.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][object]$Uptime
    )

    if ($null -eq $Uptime -or $Uptime -isnot [timespan]) { return $null }
    $span = [timespan]$Uptime
    if ($span -lt [timespan]::Zero) { return $null }
    $days = [int][Math]::Floor($span.TotalDays)
    if ($days -ge 1) { return ('{0} d {1} h' -f $days, $span.Hours) }
    if ($span.Hours -ge 1) { return ('{0} h {1} min' -f $span.Hours, $span.Minutes) }
    return ('{0} min' -f $span.Minutes)
}
