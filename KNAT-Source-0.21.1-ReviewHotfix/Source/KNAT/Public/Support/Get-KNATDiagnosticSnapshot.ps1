function Get-KNATDiagnosticSnapshot {
    <#
    .SYNOPSIS
        Returns a local KNAT diagnostic snapshot.

    .DESCRIPTION
        Collects runtime, configuration-validation, GUI-availability, path, and
        module-integrity information from the current computer. It performs no
        network queries, remote inventory, DRA discovery, or administrative action.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [object]$Configuration
    )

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
    $configurationValidation = Test-KNATConfigurationData -Configuration $effectiveConfiguration
    $configurationState = [pscustomobject]@{
        Source     = if ($null -ne $configurationResult.PSObject.Properties['Source']) { [string]$configurationResult.Source } else { 'ProvidedObject' }
        IsFallback = if ($null -ne $configurationResult.PSObject.Properties['IsFallback']) { [bool]$configurationResult.IsFallback } else { $false }
        IsValid    = [bool]$configurationValidation.IsValid
        Warnings   = if ($null -ne $configurationResult.PSObject.Properties['Warnings']) { @($configurationResult.Warnings) } else { @() }
        Errors     = @($configurationValidation.Errors)
    }
    # As in the DRA commands, only the Boolean value true counts as enabled: text such as
    # 'false' must not be reported as an enabled gate.
    $draSettings = $effectiveConfiguration.DRA
    $draEnabledSetting = if ($null -ne $draSettings) { $draSettings.enabled } else { $null }
    $groupMoveSetting = if ($null -ne $draSettings) { $draSettings.allowGroupMove } else { $null }
    $draEnabled = ($draEnabledSetting -is [bool] -and $draEnabledSetting)
    $groupMoveEnabled = ($groupMoveSetting -is [bool] -and $groupMoveSetting)

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        GeneratedAt   = [datetimeoffset]::Now
        Version       = (Get-KNATVersion)
        Runtime       = (Get-KNATRuntime)
        Environment   = [pscustomobject]@{
            ComputerName = [Environment]::MachineName
            OsVersion    = [Environment]::OSVersion.VersionString
            ClrVersion   = [Environment]::Version.ToString()
            Is64BitOS    = [Environment]::Is64BitOperatingSystem
        }
        Paths         = [pscustomobject]@{
            ApplicationRoot = (Get-KNATApplicationRoot)
            DataRoot        = (Get-KNATDataRoot)
            TemporaryRoot   = (Get-KNATTemporaryRoot)
        }
        Configuration = $configurationState
        Gui           = (Get-KNATGuiAvailability)
        DRA           = [pscustomobject]@{
            Enabled = $draEnabled
            GroupMoveEnabled = $groupMoveEnabled
            State   = if ($draEnabled) { 'Configured' } else { 'Parked' }
            ModuleDiscoveryPerformed = $false
        }
        ModuleIntegrity = (Get-KNATModuleIntegrity -IncludeHashes)
        NetworkActivityPerformed = $false
        RemoteActivityPerformed  = $false
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.DiagnosticSnapshot')
    return $result
}
