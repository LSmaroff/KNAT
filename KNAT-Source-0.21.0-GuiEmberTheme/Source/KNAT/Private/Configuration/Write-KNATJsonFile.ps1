function Write-KNATJsonFile {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [object]$InputObject
    )

    $parent = Split-Path -Path $Path -Parent
    if ([string]::IsNullOrWhiteSpace($parent)) {
        throw "A parent directory is required for JSON output path '$Path'."
    }
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
        $null = New-Item -Path $parent -ItemType Directory -Force -ErrorAction Stop
    }

    $temporaryPath = Join-Path -Path $parent -ChildPath ('.{0}.tmp' -f [guid]::NewGuid().ToString('N'))
    $backupPath = Join-Path -Path $parent -ChildPath ('.{0}.bak' -f [guid]::NewGuid().ToString('N'))
    try {
        $json = ConvertTo-Json -InputObject $InputObject -Depth 32
        $encoding = New-Object Text.UTF8Encoding($false)
        [IO.File]::WriteAllText($temporaryPath, $json + [Environment]::NewLine, $encoding)
        $null = Read-KNATJsonFile -Path $temporaryPath

        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            [IO.File]::Replace($temporaryPath, $Path, $backupPath, $true)
        }
        else {
            [IO.File]::Move($temporaryPath, $Path)
        }
    }
    finally {
        if (Test-Path -LiteralPath $temporaryPath -PathType Leaf) {
            Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path -LiteralPath $backupPath -PathType Leaf) {
            Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
        }
    }
}
