function Test-KNATGuiDRAGroupMoveConfirmation {
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)][ValidateNotNull()][object]$Plan,
        [AllowNull()][string]$ConfirmationText
    )

    $expected = Get-KNATGuiDRAGroupMoveConfirmationText -Plan $Plan
    if ([string]::IsNullOrWhiteSpace($expected) -or [string]::IsNullOrWhiteSpace($ConfirmationText)) {
        return $false
    }
    return [string]::Equals($ConfirmationText.Trim(), $expected, [StringComparison]::Ordinal)
}
