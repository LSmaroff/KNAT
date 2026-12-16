function Format-KNATSignedInUserText {
    <#
    .SYNOPSIS
        Formats one signed-in user for a confirmation question.

    .DESCRIPTION
        Returns "username (DisplayName, Title) - State". The name and title are left out when
        Active Directory did not supply them. A row of the quser.exe fallback is returned as
        its raw text.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][object]$User
    )

    $userName = [string](Get-KNATObjectPropertyValue -InputObject $User -Name 'UserName')
    if ([string]::IsNullOrWhiteSpace($userName)) {
        $rawText = [string](Get-KNATObjectPropertyValue -InputObject $User -Name 'RawText')
        if (-not [string]::IsNullOrWhiteSpace($rawText)) { return $rawText.Trim() }
        return 'unknown user'
    }
    $details = @(
        [string](Get-KNATObjectPropertyValue -InputObject $User -Name 'DisplayName')
        [string](Get-KNATObjectPropertyValue -InputObject $User -Name 'Title')
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    $state = [string](Get-KNATObjectPropertyValue -InputObject $User -Name 'State')
    if ([string]::IsNullOrWhiteSpace($state)) { $state = 'Unknown' }
    if (@($details).Count -gt 0) {
        return ('{0} ({1}) - {2}' -f $userName, (@($details) -join ', '), $state)
    }
    return ('{0} - {1}' -f $userName, $state)
}
