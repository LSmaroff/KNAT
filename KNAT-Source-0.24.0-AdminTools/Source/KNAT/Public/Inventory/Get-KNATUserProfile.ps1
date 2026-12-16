function Get-KNATUserProfile {
    <#
    .SYNOPSIS
        Returns the user profiles on one or more computers.
    .DESCRIPTION
        Reads Win32_UserProfile: account name (looked up from the SID), profile folder,
        whether the profile is loaded (the user is signed in or a process holds it), and the
        last time it was used, oldest first. System profiles are left out unless
        -IncludeSpecial is given. Folder sizes are not measured. The command makes no
        changes.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(ValueFromPipeline, Position = 0)][object[]]$InputObject = @('.'),
        [switch]$IncludeSpecial,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { foreach ($item in $InputObject) { $items.Add($item) } }
    end {
        return Invoke-KNATInventoryOperation -FunctionName 'Get-KNATUserProfile' -CollectorName 'Get-KNATUserProfileTarget' -InputObjects $items.ToArray() -CollectorParameters ([ordered]@{ IncludeSpecial = [bool]$IncludeSpecial }) -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds -MaximumTargets $MaximumTargets -OperationRoot $OperationRoot
    }
}
