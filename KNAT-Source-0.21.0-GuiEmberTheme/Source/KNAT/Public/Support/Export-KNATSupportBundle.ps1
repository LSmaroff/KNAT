function Export-KNATSupportBundle {
    <#
    .SYNOPSIS
        Creates a local KNAT diagnostic support bundle.

    .DESCRIPTION
        Writes a ZIP containing a diagnostic snapshot and a content description.
        Effective configuration and bounded local application-log events are opt-in.
        Network, URI, provider-qualified, wildcard, and mapped-network paths are rejected.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([pscustomobject])]
    param (
        [string]$Path,
        [object]$Configuration,
        [switch]$IncludeConfiguration,
        [switch]$IncludeLogs,
        [ValidateRange(1, 5000)][int]$LogTail = 200,
        [switch]$CreateDirectory,
        [switch]$Force
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        $supportRoot = Join-Path -Path (Get-KNATDataRoot -EnsureExists) -ChildPath 'Support'
        $Path = Join-Path -Path $supportRoot -ChildPath ('KNAT-Support-{0}.zip' -f [datetime]::Now.ToString('yyyyMMdd-HHmmss'))
        $CreateDirectory = $true
    }
    $resolvedPath = Resolve-KNATLocalSupportBundlePath -Path $Path
    $parent = Split-Path -Path $resolvedPath -Parent
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
        if (-not $CreateDirectory) {
            throw "The support-bundle directory does not exist: $parent"
        }
        $null = New-Item -Path $parent -ItemType Directory -Force -ErrorAction Stop
    }
    if ((Test-Path -LiteralPath $resolvedPath -PathType Leaf) -and -not $Force) {
        throw "The support bundle already exists: $resolvedPath"
    }
    if (-not $PSCmdlet.ShouldProcess($resolvedPath, 'Create KNAT diagnostic support bundle')) {
        return
    }

    $configurationResult = $Configuration
    if ($null -eq $configurationResult) {
        $configurationResult = Get-KNATConfiguration -DoNotUpdateLastValid
    }
    $effectiveConfiguration = if ($null -ne $configurationResult.PSObject.Properties['EffectiveConfiguration']) {
        $configurationResult.EffectiveConfiguration
    }
    else {
        $configurationResult
    }

    $operationId = [guid]::NewGuid()
    $stagingRoot = Get-KNATTemporaryRoot -OperationId $operationId -EnsureExists
    $temporaryZip = Join-Path -Path $parent -ChildPath ('.' + [IO.Path]::GetFileName($resolvedPath) + '.' + $operationId.ToString('N') + '.tmp')
    $encoding = New-Object Text.UTF8Encoding($false)
    $fileCount = 0
    try {
        $snapshot = Get-KNATDiagnosticSnapshot -Configuration $configurationResult
        [IO.File]::WriteAllText(
            (Join-Path $stagingRoot 'diagnostics.json'),
            (($snapshot | ConvertTo-Json -Depth 16) + [Environment]::NewLine),
            $encoding
        )

        $description = @(
            'KNAT diagnostic support bundle'
            ('Generated: {0}' -f [datetimeoffset]::Now.ToString('o'))
            'diagnostics.json: local runtime, validation, GUI, path, and module-integrity information.'
            ('configuration.json included: {0}' -f [bool]$IncludeConfiguration)
            ('logs.json included: {0}' -f [bool]$IncludeLogs)
            'No remote inventory or DRA provider discovery was performed while creating this bundle.'
        ) -join [Environment]::NewLine
        [IO.File]::WriteAllText((Join-Path $stagingRoot 'README.txt'), ($description + [Environment]::NewLine), $encoding)

        if ($IncludeConfiguration) {
            $protectedConfiguration = Protect-KNATLogData -InputObject $effectiveConfiguration
            [IO.File]::WriteAllText(
                (Join-Path $stagingRoot 'configuration.json'),
                (($protectedConfiguration | ConvertTo-Json -Depth 16) + [Environment]::NewLine),
                $encoding
            )
        }
        if ($IncludeLogs) {
            $events = @(Get-KNATLog -Tail $LogTail)
            $protectedEvents = Protect-KNATLogData -InputObject $events
            [IO.File]::WriteAllText(
                (Join-Path $stagingRoot 'logs.json'),
                (($protectedEvents | ConvertTo-Json -Depth 16) + [Environment]::NewLine),
                $encoding
            )
        }

        $fileCount = @(Get-ChildItem -LiteralPath $stagingRoot -File -Recurse -ErrorAction Stop).Count
        Add-Type -AssemblyName System.IO.Compression -ErrorAction SilentlyContinue
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        if ($null -eq ('System.IO.Compression.ZipFile' -as [type])) {
            throw 'The .NET ZIP archive service is unavailable in this PowerShell runtime.'
        }
        [IO.Compression.ZipFile]::CreateFromDirectory(
            $stagingRoot,
            $temporaryZip,
            [IO.Compression.CompressionLevel]::Optimal,
            $false
        )
        if (Test-Path -LiteralPath $resolvedPath -PathType Leaf) {
            Remove-Item -LiteralPath $resolvedPath -Force -ErrorAction Stop
        }
        [IO.File]::Move($temporaryZip, $resolvedPath)
    }
    finally {
        if (Test-Path -LiteralPath $temporaryZip -PathType Leaf) {
            Remove-Item -LiteralPath $temporaryZip -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path -LiteralPath $stagingRoot -PathType Container) {
            Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $artifact = [pscustomobject]@{
        SchemaVersion         = '1.0'
        Path                  = $resolvedPath
        Sha256                = Get-KNATFileSha256 -Path $resolvedPath
        FileCount             = $fileCount
        IncludedConfiguration = [bool]$IncludeConfiguration
        IncludedLogs          = [bool]$IncludeLogs
        LogTail               = if ($IncludeLogs) { $LogTail } else { 0 }
        IsLocalPath           = $true
        CreatedAt             = [datetimeoffset]::Now
    }
    $artifact.PSObject.TypeNames.Insert(0, 'KNAT.SupportBundle')
    return $artifact
}
