function ConvertFrom-KNATProfileCleanupLog {
    <#
    .SYNOPSIS
        Reads the log of Remove-InactiveUserProfiles.ps1 into one row per profile.
    .DESCRIPTION
        Uses the script's own log lines: "Skipping <folder> (<SID>): <reason>.",
        "Profile meets removal criteria: Profile: ...; Path: ...; SID: ...",
        "Successfully removed profile: <folder> (<SID>)", and "Failed to remove profile
        <folder> (<SID>). <error>". With -Preview, a profile that meets the criteria is
        "Would remove"; otherwise one that was not removed or failed is "Not removed".
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()][AllowEmptyString()][string]$Text,
        [switch]$Preview
    )
    $rows = [ordered]@{}
    $add = {
        param ([string]$Profile, [string]$Sid, [string]$Action, [string]$Reason)
        $key = if ([string]::IsNullOrWhiteSpace($Sid)) { $Profile } else { $Sid }
        $rows[$key] = [pscustomobject]@{ Profile = $Profile; Sid = $Sid; Action = $Action; Reason = $Reason }
    }
    foreach ($line in @(([string]$Text) -split "`r?`n")) {
        $message = ($line -replace '^\[[^\]]*\]\s*\[[A-Z]+\]\s*', '').Trim()
        if ($message -match '^Skipping (?<p>.+?) \((?<s>S-[0-9-]+)\): (?<r>.+?)\.?$') {
            & $add $Matches.p $Matches.s 'Skipped' $Matches.r
        }
        elseif ($message -match '^Profile meets removal criteria: Profile: (?<p>.*?); Path: .*?; SID: (?<s>S-[0-9-]+)') {
            $action = if ($Preview) { 'Would remove' } else { 'Not removed' }
            & $add $Matches.p $Matches.s $action $(if ($Preview) { 'Meets the removal rules.' } else { 'Meets the removal rules but was not removed.' })
        }
        elseif ($message -match '^Successfully removed profile: (?<p>.+?) \((?<s>S-[0-9-]+)\)') {
            & $add $Matches.p $Matches.s 'Removed' ''
        }
        elseif ($message -match '^Failed to remove profile (?<p>.+?) \((?<s>S-[0-9-]+)\)\.\s*(?<r>.*)$') {
            & $add $Matches.p $Matches.s 'Failed' $Matches.r
        }
    }
    foreach ($row in $rows.Values) {
        $row.PSObject.TypeNames.Insert(0, 'KNAT.ProfileCleanupRecord')
        $row
    }
}
