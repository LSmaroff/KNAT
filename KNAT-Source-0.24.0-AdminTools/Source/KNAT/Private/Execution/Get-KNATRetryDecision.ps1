function Get-KNATRetryDecision {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [ValidateRange(1, [int]::MaxValue)][int]$Attempt,
        [ValidateRange(0, 10)][int]$MaximumRetries,
        [bool]$Retryable,
        [bool]$StateChanging,
        [bool]$Submitted,
        [ValidateRange(0, 60000)][int]$BaseDelayMilliseconds = 2000,
        [AllowNull()][string]$FailureState
    )

    $shouldRetry = $false
    $reason = 'The failure is not marked retryable.'

    if ($Retryable) {
        if ($Attempt -gt $MaximumRetries) {
            $reason = 'The configured retry count has been exhausted.'
        }
        elseif ($StateChanging -and $Submitted) {
            $reason = 'A submitted state-changing action is not retried automatically.'
        }
        else {
            $shouldRetry = $true
            $reason = 'The failure is retryable and another attempt is available.'
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion   = '1.0'
        Attempt         = $Attempt
        MaximumRetries  = $MaximumRetries
        ShouldRetry     = $shouldRetry
        NextAttempt     = if ($shouldRetry) { $Attempt + 1 } else { $null }
        DelayMilliseconds = if ($shouldRetry) { [int]($BaseDelayMilliseconds * $Attempt) } else { 0 }
        FailureState    = $FailureState
        Reason          = $reason
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.RetryDecision')
    return $result
}
