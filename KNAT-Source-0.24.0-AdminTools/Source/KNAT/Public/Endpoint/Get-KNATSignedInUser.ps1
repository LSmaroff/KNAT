function Get-KNATSignedInUser {
    <#
    .SYNOPSIS
        Reports who is signed in to one computer.

    .DESCRIPTION
        Returns one KNAT.SignedInUserReport for the computer. Sessions holds one
        KNAT.SignedInUser for each session that has a user, active or disconnected, because a
        disconnected user also loses work when the computer restarts. The sessions come from
        the same collector as Get-KNATSession (Terminal Services API, with the quser.exe
        fallback). DisplayName and Title are looked up in Active Directory by sAMAccountName
        from the computer that runs KNAT, through the default Active Directory domain profile;
        they are $null when Active Directory is unavailable or the account is a local account.

        DirectoryLookup is Resolved (every domain account was found), Partial (some were not),
        Unavailable (Active Directory could not be searched), or Skipped (-SkipDirectoryLookup,
        or there was no domain account to look up).

        The command is read-only and writes no operation record. It does not throw for a
        computer that does not answer: the report then has Reachable set to $false, unknown
        ($null) counts, and a warning. A computer name that is not a valid target is an error.

    .PARAMETER ComputerName
        One computer. The same rules as for the inventory commands apply; '.' is the local
        computer.

    .PARAMETER TimeoutSeconds
        The longest time to wait for the session list of the computer.

    .PARAMETER SkipDirectoryLookup
        Does not search Active Directory; DisplayName and Title stay $null.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName = '.',
        [AllowNull()][object]$Configuration,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 60,
        [switch]$SkipDirectoryLookup
    )

    $target = @(Resolve-KNATTarget -InputObject @($ComputerName) -MaximumTargets 1)[0]
    if ($target.ValidationStatus -ne 'Valid' -or -not $target.EligibleForExecution) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name. {1}" -f $ComputerName, [string]$target.ValidationMessage).Trim())
    }

    if ($null -eq $Configuration -and -not $SkipDirectoryLookup) {
        $Configuration = Get-KNATConfiguration
    }
    $directorySeconds = [int][Math]::Max(1, [Math]::Min(30, $TimeoutSeconds))
    return Get-KNATSignedInUserReport -Target $target -Configuration $Configuration -TimeoutSeconds $TimeoutSeconds `
        -DirectoryTimeoutSeconds $directorySeconds -SkipDirectoryLookup ([bool]$SkipDirectoryLookup)
}
