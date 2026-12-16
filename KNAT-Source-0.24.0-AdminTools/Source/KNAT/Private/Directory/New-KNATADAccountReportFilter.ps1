function New-KNATADAccountReportFilter {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateSet('User', 'Computer')][string]$ObjectType,
        [Parameter(Mandatory)][ValidateSet('Disabled', 'Stale')][string]$ReportType,
        [AllowNull()][Nullable[datetime]]$Cutoff,
        [switch]$IncludeNeverLoggedOn,
        [switch]$IncludeDisabled
    )

    $clauses = New-Object System.Collections.Generic.List[string]
    if ($ObjectType -eq 'User') {
        $clauses.Add('(objectCategory=person)')
        $clauses.Add('(objectClass=user)')
        $clauses.Add('(!(objectClass=computer))')
    }
    else {
        $clauses.Add('(objectCategory=computer)')
    }

    if ($ReportType -eq 'Disabled') {
        $clauses.Add('(userAccountControl:1.2.840.113556.1.4.803:=2)')
    }
    else {
        if ($null -eq $Cutoff) {
            throw 'A cutoff date is required for a stale-account report.'
        }
        if (-not $IncludeDisabled) {
            $clauses.Add('(!(userAccountControl:1.2.840.113556.1.4.803:=2))')
        }
        $fileTime = ([datetime]$Cutoff).ToUniversalTime().ToFileTimeUtc()
        $staleClause = '(lastLogonTimestamp<={0})' -f $fileTime
        if ($IncludeNeverLoggedOn) {
            $clauses.Add('(|{0}(!(lastLogonTimestamp=*)))' -f $staleClause)
        }
        else {
            $clauses.Add($staleClause)
        }
    }

    return '(&{0})' -f ($clauses -join '')
}
