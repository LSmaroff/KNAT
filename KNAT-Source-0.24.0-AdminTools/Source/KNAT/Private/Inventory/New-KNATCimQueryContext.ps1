function New-KNATCimQueryContext {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 60
    )

    if ($Target.PSObject.TypeNames -notcontains 'KNAT.Target') {
        throw 'Target must be a KNAT.Target object.'
    }
    if ($Target.ValidationStatus -ne 'Valid' -or -not $Target.EligibleForExecution) {
        throw "Target is not eligible for CIM inventory: $($Target.ComputerName)"
    }
    if ($null -eq (Get-Command -Name Get-CimInstance -ErrorAction SilentlyContinue)) {
        throw 'Get-CimInstance is not available in this PowerShell runtime.'
    }

    # The time budget starts before the session is opened; Get-KNATCimOperationTimeout reads it.
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $session = $null
    $transport = 'LocalCim'
    if (-not $Target.IsLocal) {
        if ($null -eq (Get-Command -Name New-CimSession -ErrorAction SilentlyContinue)) {
            throw 'New-CimSession is not available in this PowerShell runtime.'
        }
        $session = New-CimSession `
            -ComputerName $Target.ComputerName `
            -OperationTimeoutSec $TimeoutSeconds `
            -ErrorAction Stop
        $transport = 'CimWSMan'
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        Target        = $Target
        ComputerName  = [string]$Target.ComputerName
        CimSession    = $session
        OwnsSession   = ($null -ne $session)
        Transport     = $transport
        TimeoutSeconds = $TimeoutSeconds
        Clock         = $clock
        CreatedAt     = [datetimeoffset]::Now
        IsDisposed    = $false
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.CimQueryContext')
    return $result
}
