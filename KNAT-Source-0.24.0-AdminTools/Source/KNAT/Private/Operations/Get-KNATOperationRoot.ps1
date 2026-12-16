function Get-KNATOperationRoot {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [string]$OperationRoot,
        [switch]$EnsureExists
    )

    if ([string]::IsNullOrWhiteSpace($OperationRoot)) {
        $OperationRoot = Join-Path -Path (Get-KNATDataRoot) -ChildPath 'Operations'
    }
    elseif (-not [IO.Path]::IsPathRooted($OperationRoot)) {
        throw "OperationRoot must be an absolute path: $OperationRoot"
    }

    $resolvedRoot = [IO.Path]::GetFullPath($OperationRoot)
    if ($EnsureExists -and -not (Test-Path -LiteralPath $resolvedRoot -PathType Container)) {
        $null = New-Item -Path $resolvedRoot -ItemType Directory -Force -ErrorAction Stop
    }
    return $resolvedRoot
}
