function Get-KNATBitLockerStatus {
    <#
    .SYNOPSIS
        Returns BitLocker volume status without recovery secrets.

    .DESCRIPTION
        Retrieves volume, encryption, protection, lock, and key-protector type
        information. Recovery passwords, protector identifiers, and key material
        are never included in this status result.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [AllowEmptyCollection()][string[]]$MountPoint = @(),
        [ValidateRange(1, 64)][int]$ThrottleLimit = 5,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATBitLockerStatus' -CollectorName 'Get-KNATBitLockerStatusTarget' -InputObjects $items.ToArray() -CollectorParameters ([ordered]@{ MountPoint = @($MountPoint) }) -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
