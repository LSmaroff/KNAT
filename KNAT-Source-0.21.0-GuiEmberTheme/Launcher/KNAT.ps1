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
            $current = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($currentPath)) -ErrorAction Stop
        }
        catch {
            throw "Failed to parse the KNAT active-version pointer '$currentPath'. $($_.Exception.Message)"
        }

        if ([string]$current.schemaVersion -ne '1.0') {
            throw "Unsupported KNAT active-version pointer schema in '$currentPath'."
        }

        $activeVersionText = [string]$current.activeVersion
        $activeVersion = [version]::new()
        if ($activeVersionText -notmatch '^\d+\.\d+\.\d+(?:\.\d+)?$' -or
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

$resolvedModulePath = Resolve-KNATLauncherModulePath `
    -RequestedModulePath $ModulePath `
    -LauncherRoot $PSScriptRoot

$manifest = Test-ModuleManifest -Path $resolvedModulePath -ErrorAction Stop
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
if ($null -eq $module -or $module.Name -ne 'KNAT') {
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
