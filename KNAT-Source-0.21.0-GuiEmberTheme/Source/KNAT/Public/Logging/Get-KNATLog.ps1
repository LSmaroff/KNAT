function Get-KNATLog {
    <#
    .SYNOPSIS
        Reads a bounded set of KNAT application-log events.

    .DESCRIPTION
        Reads JSON Lines events from an explicit log file or the KNAT application
        log for a selected date. Results are returned in chronological order.
        This command performs no remote or administrative operations.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [string]$Path,
        [datetime]$Date = [datetime]::Now,

        [ValidateRange(1, 5000)]
        [int]$Tail = 100,

        [AllowNull()][string]$EventType
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        $Path = Get-KNATLogPath -Date $Date
    }
    elseif (-not [IO.Path]::IsPathRooted($Path)) {
        throw "Log path must be absolute: $Path"
    }
    else {
        $Path = [IO.Path]::GetFullPath($Path)
    }

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return
    }

    $events = New-Object 'System.Collections.Generic.Queue[object]'
    $lineNumber = 0
    foreach ($line in [IO.File]::ReadLines($Path)) {
        $lineNumber++
        if ([string]::IsNullOrWhiteSpace($line)) {
            continue
        }

        try {
            $event = ConvertFrom-Json -InputObject $line -ErrorAction Stop
        }
        catch {
            throw "Invalid JSON Lines event in '$Path' at line $lineNumber. $($_.Exception.Message)"
        }

        if (-not [string]::IsNullOrWhiteSpace($EventType) -and
            [string]$event.EventType -ne $EventType) {
            continue
        }

        $event.PSObject.TypeNames.Insert(0, 'KNAT.LogEventRecord')
        $events.Enqueue($event)
        while ($events.Count -gt $Tail) {
            $null = $events.Dequeue()
        }
    }

    return $events.ToArray()
}
