function Get-KNATGuiDriveType {
    <#
    .SYNOPSIS
        Returns the drive type of one local drive root for GUI path validation.

    .DESCRIPTION
        Kept as a separate private helper so path validation can be tested for
        mapped-network drives without a real network share.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.DriveType])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$DriveRoot
    )

    $driveInfo = New-Object -TypeName IO.DriveInfo -ArgumentList $DriveRoot -ErrorAction Stop
    return $driveInfo.DriveType
}
