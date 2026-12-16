function Resolve-KNATTaniumQuestionRequest {
    <#
    .SYNOPSIS
        Checks a live-question request against the gates, the target cap, the sensor allow-list
        and the wait limits, and returns the values to use.

    .DESCRIPTION
        Used by Invoke-KNATTaniumQuestion before its confirmation and again by
        Start-KNATTaniumQuestion, so a caller that skips the public command (the GUI) cannot skip
        a check. In order, all before any network activity:
        1. API gate, live-question gate and server URL (Assert-KNATTaniumApiGate -LiveQuestion).
        2. Computer names: trimmed, de-duplicated, validated; at most
           Tanium.api.liveQuestion.maximumTargets and never more than 25.
        3. Sensor: must equal (case-insensitive) an entry of
           Tanium.api.liveQuestion.sensorAllowList; the allow-list spelling is used. An empty
           allow-list refuses every sensor (KNAT_TANIUM_SENSOR_NOT_ALLOWED).
        4. Waits: 0 means the configured value. An explicit value above the configured
           stableWaitSeconds or maximumWaitSeconds, or a stable wait that is not lower than the
           maximum wait, throws KNAT_TANIUM_WAIT_LIMIT.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$ComputerName,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$Sensor,

        [ValidateRange(0, 120)]
        [int]$StableWaitSeconds = 0,

        [ValidateRange(0, 600)]
        [int]$MaximumWaitSeconds = 0
    )

    Assert-KNATTaniumApiGate -Settings $Settings -LiveQuestion

    # The owner's cap of 25 holds even if a configuration object was changed after validation.
    $maximumTargets = [Math]::Min(25, [int]$Settings.LiveQuestionMaximumTargets)
    $targets = @(ConvertTo-KNATTaniumNameList -Name $ComputerName -Kind Computer -Maximum $maximumTargets `
            -LimitName 'Tanium.api.liveQuestion.maximumTargets')

    $sensorText = if ($null -eq $Sensor) { '' } else { $Sensor.Trim() }
    $allowed = $null
    foreach ($entry in @($Settings.SensorAllowList)) {
        if ([string]::Equals([string]$entry, $sensorText, [StringComparison]::OrdinalIgnoreCase)) {
            $allowed = [string]$entry
            break
        }
    }
    if ($null -eq $allowed) {
        $reason = if (@($Settings.SensorAllowList).Count -eq 0) {
            'Tanium.api.liveQuestion.sensorAllowList is empty, so no live question can be asked.'
        }
        else {
            'Allowed sensors: ' + (@($Settings.SensorAllowList) -join ', ') + '.'
        }
        $shown = if ($sensorText.Length -gt 128) { $sensorText.Substring(0, 128) + '...' } else { $sensorText }
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_SENSOR_NOT_ALLOWED' -Category 'Validation' `
                -Message ("The sensor '{0}' is not on the live-question allow-list. {1}" -f ($shown -replace '\p{Cc}', '?'), $reason))
    }

    $configuredStable = [int]$Settings.StableWaitSeconds
    $configuredMaximum = [int]$Settings.MaximumWaitSeconds
    if ($StableWaitSeconds -gt $configuredStable) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_WAIT_LIMIT' -Category 'Validation' `
                -Message ("StableWaitSeconds {0} is above the configured Tanium.api.liveQuestion.stableWaitSeconds ({1})." -f $StableWaitSeconds, $configuredStable))
    }
    if ($MaximumWaitSeconds -gt $configuredMaximum) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_WAIT_LIMIT' -Category 'Validation' `
                -Message ("MaximumWaitSeconds {0} is above the configured Tanium.api.liveQuestion.maximumWaitSeconds ({1})." -f $MaximumWaitSeconds, $configuredMaximum))
    }
    $stable = if ($StableWaitSeconds -gt 0) { $StableWaitSeconds } else { $configuredStable }
    $maximum = if ($MaximumWaitSeconds -gt 0) { $MaximumWaitSeconds } else { $configuredMaximum }
    if ($maximum -lt 10) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_WAIT_LIMIT' -Category 'Validation' `
                -Message 'MaximumWaitSeconds must be at least 10.')
    }
    if ($stable -ge $maximum) {
        throw (New-KNATTaniumFailure -Code 'KNAT_TANIUM_WAIT_LIMIT' -Category 'Validation' `
                -Message ("StableWaitSeconds ({0}) must be lower than MaximumWaitSeconds ({1})." -f $stable, $maximum))
    }

    $result = [pscustomobject]@{
        SchemaVersion       = '1.0'
        Targets             = $targets
        Sensor              = $allowed
        StableWaitSeconds   = $stable
        MaximumWaitSeconds  = $maximum
        PollIntervalSeconds = [int]$Settings.PollIntervalSeconds
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.QuestionRequest')
    return $result
}
