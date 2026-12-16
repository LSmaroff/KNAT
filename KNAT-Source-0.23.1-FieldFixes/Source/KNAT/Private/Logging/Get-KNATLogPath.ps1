function Get-KNATLogPath {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [datetime]$Date = [datetime]::Now,
        [string]$LogRoot,
        [switch]$EnsureDirectory
    )

    if ([string]::IsNullOrWhiteSpace($LogRoot)) {
        $LogRoot = Join-Path -Path (Get-KNATDataRoot) -ChildPath 'Logs\Application'
    }
    elseif (-not [IO.Path]::IsPathRooted($LogRoot)) {
        throw "LogRoot must be an absolute path: $LogRoot"
    }

    $resolvedRoot = [IO.Path]::GetFullPath($LogRoot)
    if ($EnsureDirectory -and -not (Test-Path -LiteralPath $resolvedRoot -PathType Container)) {
        $null = New-Item -Path $resolvedRoot -ItemType Directory -Force -ErrorAction Stop
    }

    $fileName = 'knat-application-{0}.jsonl' -f $Date.ToString('yyyyMMdd')
    return [IO.Path]::GetFullPath((Join-Path -Path $resolvedRoot -ChildPath $fileName))
}
