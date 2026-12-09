function Show-KNATMainWindow {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Version,
        [Parameter(Mandatory)][object]$IdentityContext,
        [Parameter(Mandatory)][object]$Configuration,
        [string]$XamlPath = (Join-Path -Path $script:KNATModuleRoot -ChildPath 'UI\MainWindow.xaml')
    )

    $availability = Get-KNATGuiAvailability -XamlPath $XamlPath
    if (-not $availability.IsAvailable) {
        throw $availability.Message
    }

    $moduleManifest = Join-Path -Path $script:KNATModuleRoot -ChildPath 'KNAT.psd1'
    $versionText = 'KNAT {0}' -f $Version.Version
    $identityText = if ([string]::IsNullOrWhiteSpace([string]$IdentityContext.ProcessIdentity)) {
        'Current Windows identity'
    }
    else {
        [string]$IdentityContext.ProcessIdentity
    }

    $runspace = [RunspaceFactory]::CreateRunspace()
    $runspace.ApartmentState = 'STA'
    $runspace.ThreadOptions = 'ReuseThread'
    $powerShell = $null
    try {
        $runspace.Open()
        $powerShell = [PowerShell]::Create()
        $powerShell.Runspace = $runspace
        $scriptText = @'
param($ManifestPath, $WindowXamlPath, $WindowVersionText, $WindowIdentityText, $WindowConfiguration)
$importedModule = Import-Module -Name $ManifestPath -Force -PassThru -ErrorAction Stop
& $importedModule {
    param($PrivateXamlPath, $PrivateVersionText, $PrivateIdentityText, $PrivateConfiguration)
    Show-KNATMainWindowCore `
        -XamlPath $PrivateXamlPath `
        -VersionText $PrivateVersionText `
        -IdentityText $PrivateIdentityText `
        -Configuration $PrivateConfiguration
} $WindowXamlPath $WindowVersionText $WindowIdentityText $WindowConfiguration
'@
        [void]$powerShell.AddScript($scriptText)
        [void]$powerShell.AddArgument($moduleManifest)
        [void]$powerShell.AddArgument($XamlPath)
        [void]$powerShell.AddArgument($versionText)
        [void]$powerShell.AddArgument($identityText)
        [void]$powerShell.AddArgument($Configuration)
        $results = @($powerShell.Invoke())
        if ($powerShell.HadErrors) {
            $messages = @($powerShell.Streams.Error | ForEach-Object { $_.Exception.Message })
            throw ('The KNAT WPF shell failed. ' + ($messages -join ' '))
        }
        if ($results.Count -ne 1 -or $results[0].PSObject.TypeNames[0] -ne 'KNAT.GuiSessionResult') {
            throw 'The KNAT WPF shell did not return the expected session result.'
        }
        return $results[0]
    }
    finally {
        if ($null -ne $powerShell) {
            $powerShell.Dispose()
        }
        $runspace.Dispose()
    }
}
