function Get-KNATADGroupType {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ([AllowNull()][object]$Value)

    $groupType = [int64]0
    if (-not [int64]::TryParse([string]$Value, [ref]$groupType)) {
        return [pscustomobject]@{ Raw = $null; Category = $null; Scope = $null }
    }
    $category = if (($groupType -band 0x80000000L) -ne 0) { 'Security' } else { 'Distribution' }
    $scope = if (($groupType -band 2) -ne 0) { 'Global' }
        elseif (($groupType -band 4) -ne 0) { 'DomainLocal' }
        elseif (($groupType -band 8) -ne 0) { 'Universal' }
        else { 'Builtin' }
    return [pscustomobject]@{ Raw = $groupType; Category = $category; Scope = $scope }
}
