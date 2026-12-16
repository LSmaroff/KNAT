function New-KNATCapabilityResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Name,
        [Parameter(Mandatory)]
        [ValidateSet('NotTested', 'Available', 'Unavailable', 'AccessDenied', 'AuthenticationFailed', 'TimedOut', 'Unsupported', 'ModuleUnavailable', 'NotRequired', 'InvalidTarget')]
        [string]$State,
        [AllowNull()][string]$Reason,
        [AllowNull()][object]$Evidence,
        [AllowNull()][object]$Error,
        [ValidateRange(0, [long]::MaxValue)][long]$DurationMs = 0,
        [datetimeoffset]$CheckedAt = [datetimeoffset]::Now
    )

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        Name          = $Name
        State         = $State
        Available     = ($State -eq 'Available')
        Reason        = $Reason
        Evidence      = $Evidence
        Error         = $Error
        DurationMs    = $DurationMs
        CheckedAt     = $CheckedAt
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.CapabilityResult')
    return $result
}
