function Write-KNATJsonLine {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Json
    )

    $parent = Split-Path -Path $Path -Parent
    if ([string]::IsNullOrWhiteSpace($parent)) {
        throw "A parent directory is required for JSON Lines path '$Path'."
    }
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
        $null = New-Item -Path $parent -ItemType Directory -Force -ErrorAction Stop
    }

    $mutex = New-Object -TypeName System.Threading.Mutex -ArgumentList @($false, 'Local\KNAT.ApplicationLog')
    $hasHandle = $false
    try {
        try {
            $hasHandle = $mutex.WaitOne([timespan]::FromSeconds(30))
        }
        catch [System.Threading.AbandonedMutexException] {
            $hasHandle = $true
        }
        if (-not $hasHandle) {
            throw 'Timed out waiting for the KNAT application-log writer.'
        }

        $encoding = New-Object Text.UTF8Encoding($false)
        [IO.File]::AppendAllText($Path, $Json + [Environment]::NewLine, $encoding)
    }
    finally {
        if ($hasHandle) {
            $mutex.ReleaseMutex()
        }
        $mutex.Dispose()
    }
}
