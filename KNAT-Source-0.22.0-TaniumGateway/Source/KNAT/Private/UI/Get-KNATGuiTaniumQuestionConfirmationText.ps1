function Get-KNATGuiTaniumQuestionConfirmationText {
    <#
    .SYNOPSIS
        Builds the warning the window shows before it asks a live Tanium question.

    .DESCRIPTION
        States the number of computers (and lists up to ten of them), the sensor, the Tanium
        Server, the longest time KNAT waits for answers, that the endpoints run the sensor, and
        that the question cannot be cancelled once it is issued. The window shows it in a Yes/No
        warning box whose default is No.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$ComputerName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Sensor,

        [Parameter(Mandatory)]
        [ValidateRange(1, 3600)]
        [int]$MaximumWaitSeconds,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$ServerHost
    )

    $count = $ComputerName.Count
    $shownCount = [Math]::Min($count, 10)
    $listText = ($ComputerName[0..($shownCount - 1)]) -join ', '
    if ($count -gt $shownCount) {
        $listText = '{0} and {1} more' -f $listText, ($count - $shownCount)
    }
    $computerWord = if ($count -eq 1) { 'computer' } else { 'computers' }
    $serverText = if ([string]::IsNullOrWhiteSpace($ServerHost)) { 'the configured Tanium Server' } else { $ServerHost }

    $lines = @(
        ("Ask a live Tanium question of {0} {1}?" -f $count, $computerWord),
        '',
        ("Sensor: {0}" -f $Sensor),
        ("Computers: {0}" -f $listText),
        ("Server: {0}" -f $serverText),
        '',
        ("The endpoints run the sensor and send their answers to the Tanium Server. KNAT waits at most {0} seconds for the answers." -f $MaximumWaitSeconds),
        '',
        'The question cannot be cancelled once it is issued. Cancel in KNAT only stops the wait; the question continues on the Tanium Server until it expires.',
        '',
        'Ask the question now?'
    )
    return ($lines -join [Environment]::NewLine)
}
