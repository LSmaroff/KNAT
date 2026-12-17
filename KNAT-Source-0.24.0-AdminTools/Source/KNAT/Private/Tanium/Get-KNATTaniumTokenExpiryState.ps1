function Get-KNATTaniumTokenExpiryState {
    <#
    .SYNOPSIS
        Says whether a Tanium API token is valid, about to expire, or expired, from its expiry date.

    .DESCRIPTION
        The token counts as usable through the whole expiry day. State:
        - Unknown: no expiry date is recorded.
        - Valid: more than -WarningDays days are left.
        - ExpiringSoon: -WarningDays days or fewer are left (the expiry day itself included).
        - Expired: the expiry day has passed.
        Message is one sentence for the operator. Nothing is read or written here.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [object]$ExpiresOn,

        [datetime]$Now = [datetime]::Now,

        [ValidateRange(0, 30)]
        [int]$WarningDays = 2
    )

    $state = 'Unknown'
    $daysRemaining = $null
    $expiryDate = $null
    $message = 'No expiry date is recorded for the Tanium API key.'
    if ($ExpiresOn -is [datetime]) {
        $expiryDate = ([datetime]$ExpiresOn).Date
        $daysRemaining = [int]($expiryDate - $Now.Date).TotalDays
        $dateText = $expiryDate.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        if ($daysRemaining -lt 0) {
            $state = 'Expired'
            $ago = -$daysRemaining
            $agoText = if ($ago -eq 1) { '1 day ago' } else { '{0} days ago' -f $ago }
            $message = 'The Tanium API key expired on {0} ({1}). Create a new key in the Tanium Console and enter it here.' -f $dateText, $agoText
        }
        elseif ($daysRemaining -eq 0) {
            $state = 'ExpiringSoon'
            $message = 'The Tanium API key expires today ({0}). Create a new key in the Tanium Console and enter it here.' -f $dateText
        }
        else {
            $leftText = if ($daysRemaining -eq 1) { 'tomorrow' } else { 'in {0} days' -f $daysRemaining }
            if ($daysRemaining -le $WarningDays) {
                $state = 'ExpiringSoon'
                $message = 'The Tanium API key expires {0} ({1}). Create a new key in the Tanium Console before then.' -f $leftText, $dateText
            }
            else {
                $state = 'Valid'
                $message = 'The Tanium API key expires {0} ({1}).' -f $leftText, $dateText
            }
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        State         = $state
        ExpiresOn     = $expiryDate
        DaysRemaining = $daysRemaining
        WarningDays   = $WarningDays
        Message       = $message
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.TokenExpiryState')
    return $result
}
