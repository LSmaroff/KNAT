function New-KNATApplicationSession {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][guid]$SessionId,
        [Parameter(Mandatory)][datetimeoffset]$StartTime,
        [Parameter(Mandatory)][datetimeoffset]$EndTime,
        [Parameter(Mandatory)][ValidateSet('Auto', 'CommandLine', 'Gui')][string]$RequestedMode,
        [Parameter(Mandatory)][ValidateSet('CommandLine', 'Gui')][string]$SelectedMode,
        [Parameter(Mandatory)][ValidateSet('Ready', 'Unavailable')][string]$ModeState,
        [Parameter(Mandatory)][string]$ModeMessage,
        [Parameter(Mandatory)][object]$Version,
        [Parameter(Mandatory)][object]$Runtime,
        [Parameter(Mandatory)][object]$Configuration,
        [Parameter(Mandatory)][object]$IdentityContext,
        [AllowEmptyCollection()][string[]]$LogPaths = @(),
        [Parameter(Mandatory)][ValidateSet('Initialized', 'Failed')][string]$Status
    )

    if ($SessionId -eq [guid]::Empty) {
        throw 'SessionId cannot be an empty GUID.'
    }
    if ($EndTime -lt $StartTime) {
        throw 'Application-session EndTime cannot be earlier than StartTime.'
    }

    $result = [pscustomobject]@{
        SchemaVersion      = '1.0'
        SessionId          = $SessionId
        StartTime          = $StartTime
        EndTime            = $EndTime
        Duration           = $EndTime - $StartTime
        RequestedMode      = $RequestedMode
        SelectedMode       = $SelectedMode
        ModeState          = $ModeState
        ModeMessage        = $ModeMessage
        ApplicationVersion = $Version.Version
        Runtime            = $Runtime
        ConfigurationSource = $Configuration.Source
        ConfigurationFallback = [bool]$Configuration.IsFallback
        ConfigurationWarnings = @($Configuration.Warnings)
        IdentityContext     = $IdentityContext
        LogPaths           = @($LogPaths | Select-Object -Unique)
        Status             = $Status
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ApplicationSession')
    return $result
}
