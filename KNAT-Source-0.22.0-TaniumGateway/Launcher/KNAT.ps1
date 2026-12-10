#Requires -Version 5.1

[CmdletBinding()]
param (
    [string]$ModulePath,

    [ValidateSet('Auto', 'CommandLine', 'Gui')]
    [string]$Mode = 'Auto',

    [string]$UserConfigurationPath,
    [string]$LastValidConfigurationPath,
    [string]$LogPath,
    [switch]$NoGuiShow,
    [switch]$ValidateOnly,
    [switch]$PassThru
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Resolve-KNATLauncherModulePath {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [string]$RequestedModulePath,
        [Parameter(Mandatory)][string]$LauncherRoot
    )

    if (-not [string]::IsNullOrWhiteSpace($RequestedModulePath)) {
        $candidate = $RequestedModulePath
        if (Test-Path -LiteralPath $candidate -PathType Container) {
            $candidate = Join-Path -Path $candidate -ChildPath 'KNAT.psd1'
        }
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            throw "The requested KNAT module manifest was not found: $candidate"
        }
        return (Resolve-Path -LiteralPath $candidate -ErrorAction Stop).ProviderPath
    }

    $currentPath = Join-Path -Path $LauncherRoot -ChildPath 'Application\Current.json'
    if (Test-Path -LiteralPath $currentPath -PathType Leaf) {
        try {
            $currentText = [IO.File]::ReadAllText($currentPath)
            $current = ConvertFrom-Json -InputObject $currentText -ErrorAction Stop
        }
        catch {
            throw "Failed to parse the KNAT active-version pointer '$currentPath'. $($_.Exception.Message)"
        }

        # Read the pointer without strict-mode property access, so an empty, partial, or
        # hand-edited file gets the messages below. Only one top-level JSON object with text
        # values is accepted, the same in Windows PowerShell 5.1 and PowerShell 7.
        $schemaProperty = $null
        $versionProperty = $null
        if ($null -ne $current -and
            $currentText.TrimStart().StartsWith('{', [System.StringComparison]::Ordinal) -and
            $current.PSObject.BaseObject -is [System.Management.Automation.PSCustomObject]) {
            $schemaProperty = $current.PSObject.Properties['schemaVersion']
            $versionProperty = $current.PSObject.Properties['activeVersion']
        }
        if ($null -eq $schemaProperty -or $schemaProperty.Value -isnot [string] -or
            $schemaProperty.Value -ne '1.0') {
            throw "Unsupported KNAT active-version pointer schema in '$currentPath'."
        }

        $activeVersionText = if ($null -ne $versionProperty -and $versionProperty.Value -is [string]) {
            $versionProperty.Value
        }
        else {
            ''
        }
        $activeVersion = [version]::new()
        if ($activeVersionText -notmatch '^[0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?\z' -or
            -not [version]::TryParse($activeVersionText, [ref]$activeVersion)) {
            throw "Invalid KNAT active version in '$currentPath': $activeVersionText"
        }

        $candidate = Join-Path -Path $LauncherRoot -ChildPath (
            'Application\Versions\{0}\KNAT.psd1' -f $activeVersionText
        )
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            throw "The active KNAT module manifest was not found: $candidate"
        }
        return (Resolve-Path -LiteralPath $candidate -ErrorAction Stop).ProviderPath
    }

    $developmentCandidate = Join-Path -Path $LauncherRoot -ChildPath '..\Source\KNAT\KNAT.psd1'
    if (Test-Path -LiteralPath $developmentCandidate -PathType Leaf) {
        return (Resolve-Path -LiteralPath $developmentCandidate -ErrorAction Stop).ProviderPath
    }

    throw 'KNAT could not locate an installed or development module manifest.'
}

function Get-KNATLauncherManifest {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][string]$ManifestPath
    )

    # Test-ModuleManifest has no -LiteralPath and reads '[' and ']' as wildcard characters,
    # so a manifest below a folder such as 'KNAT [Prod]' is checked from its data instead.
    if ($ManifestPath.IndexOfAny([char[]]@('[', ']')) -lt 0) {
        $tested = Test-ModuleManifest -Path $ManifestPath -ErrorAction Stop
        return [pscustomobject]@{
            Name    = [string]$tested.Name
            Version = $tested.Version
        }
    }

    # Only a '[' with no closing ']' after it (an empty '[]' included) makes the wildcard
    # invalid; a lone ']' is read literally and is accepted.
    try {
        [void][System.Management.Automation.WildcardPattern]::new($ManifestPath).IsMatch($ManifestPath)
    }
    catch {
        throw "KNAT cannot start from a folder whose path contains an unmatched '[' (a '[' with no closing ']' after it). Move or rename the folder: $ManifestPath"
    }

    $data = Import-PowerShellDataFile -LiteralPath $ManifestPath -ErrorAction Stop
    $rootModule = [string]$data['RootModule']
    $moduleDirectory = [IO.Path]::GetDirectoryName($ManifestPath)
    if ([string]::IsNullOrWhiteSpace($rootModule) -or
        -not (Test-Path -LiteralPath (Join-Path -Path $moduleDirectory -ChildPath $rootModule) -PathType Leaf)) {
        throw "The KNAT module manifest root module was not found: $ManifestPath"
    }
    # Import-Module reads the same path as a wildcard pattern and would load a folder that the
    # pattern matches (for example 'KNAT P' for 'KNAT [Prod]') instead of this one.
    foreach ($pattern in @($ManifestPath, (Join-Path -Path $moduleDirectory -ChildPath $rootModule))) {
        $conflicts = @(Resolve-Path -Path $pattern -ErrorAction SilentlyContinue | Where-Object {
            -not [string]::Equals($_.ProviderPath, $pattern, [System.StringComparison]::OrdinalIgnoreCase)
        })
        if ($conflicts.Count -gt 0) {
            throw "KNAT cannot start from '$ManifestPath' because PowerShell reads its square brackets as a wildcard that also matches '$($conflicts[0].ProviderPath)'. Rename the folder so its path has no square brackets."
        }
    }
    $manifestVersion = [version]::new()
    if (-not [version]::TryParse([string]$data['ModuleVersion'], [ref]$manifestVersion)) {
        throw "The KNAT module manifest version is not valid: $ManifestPath"
    }
    return [pscustomobject]@{
        Name    = [IO.Path]::GetFileNameWithoutExtension($ManifestPath)
        Version = $manifestVersion
    }
}

function ConvertTo-KNATLauncherComparablePath {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][AllowEmptyString()][string]$Path
    )

    if ([string]::IsNullOrEmpty($Path)) {
        return ''
    }
    # PowerShell reports ModuleBase in long form even when the manifest was given in 8.3 form
    # (for example C:\PROGRA~1\...). GetFullPath expands existing 8.3 names in Windows
    # PowerShell 5.1 and PowerShell 7 without Add-Type or COM. If it fails, the path is
    # compared as given.
    $comparable = $Path
    try {
        $comparable = [IO.Path]::GetFullPath($Path)
    }
    catch {
        $comparable = $Path
    }
    return $comparable.TrimEnd('\')
}

$resolvedModulePath = Resolve-KNATLauncherModulePath `
    -RequestedModulePath $ModulePath `
    -LauncherRoot $PSScriptRoot

$manifest = Get-KNATLauncherManifest -ManifestPath $resolvedModulePath
if ([string]$manifest.Name -ne 'KNAT') {
    throw "The selected module manifest is not KNAT: $resolvedModulePath"
}

if ($ValidateOnly) {
    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        ModulePath    = $resolvedModulePath
        ModuleName    = $manifest.Name
        ModuleVersion = $manifest.Version
        IsValid       = $true
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.LauncherValidation')
    return $result
}

$module = Import-Module -Name $resolvedModulePath -Force -PassThru -ErrorAction Stop
# Fail closed when the imported module or its root module came from any folder other than
# the validated one.
$expectedModuleBase = ConvertTo-KNATLauncherComparablePath -Path ([IO.Path]::GetDirectoryName($resolvedModulePath))
if ($null -eq $module -or $module.Name -ne 'KNAT' -or
    -not [string]::Equals((ConvertTo-KNATLauncherComparablePath -Path ([string]$module.ModuleBase)), $expectedModuleBase, [System.StringComparison]::OrdinalIgnoreCase) -or
    -not [string]::Equals((ConvertTo-KNATLauncherComparablePath -Path ([IO.Path]::GetDirectoryName([string]$module.Path))), $expectedModuleBase, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "KNAT did not import from the selected manifest: $resolvedModulePath"
}

$startParameters = @{
    Mode     = $Mode
    PassThru = $true
}
if (-not [string]::IsNullOrWhiteSpace($UserConfigurationPath)) {
    $startParameters.UserConfigurationPath = $UserConfigurationPath
}
if (-not [string]::IsNullOrWhiteSpace($LastValidConfigurationPath)) {
    $startParameters.LastValidConfigurationPath = $LastValidConfigurationPath
}
if (-not [string]::IsNullOrWhiteSpace($LogPath)) {
    $startParameters.LogPath = $LogPath
}
if ($NoGuiShow) {
    $startParameters.NoGuiShow = $true
}

$session = Start-KNAT @startParameters
if ($PassThru) {
    return $session
}

Write-Host ('KNAT {0} initialized in {1} mode.' -f $session.ApplicationVersion, $session.SelectedMode)
if ($session.ModeState -ne 'Ready') {
    Write-Warning $session.ModeMessage
}
