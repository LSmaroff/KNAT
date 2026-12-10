function Get-KNATADAccountReport {
    <#
    .SYNOPSIS
        Returns a bounded disabled- or stale-account report for users or computers.
    .DESCRIPTION
        A stale report uses lastLogonTimestamp and therefore reflects replicated,
        approximate logon activity rather than an authoritative last-logon time.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateSet('User', 'Computer')][string]$ObjectType,
        [Parameter(Mandatory)][ValidateSet('Disabled', 'Stale')][string]$ReportType,
        [ValidateRange(1, 3650)][int]$InactiveDays = 90,
        [switch]$IncludeNeverLoggedOn,
        [switch]$IncludeDisabled,
        [string]$DomainProfile,
        [ValidateSet('Auto', 'ActiveDirectoryModule', 'NativeLdap')][string]$Provider = 'Auto',
        [ValidateRange(1, 500)][int]$ResultLimit = 100,
        [AllowNull()][object]$Configuration
    )

    $profile = Get-KNATADDomainProfile -Name $DomainProfile -Configuration $Configuration
    $referenceTime = [datetime]::UtcNow
    $cutoff = $null
    if ($ReportType -eq 'Stale') { $cutoff = $referenceTime.AddDays(-$InactiveDays) }
    $filter = New-KNATADAccountReportFilter -ObjectType $ObjectType -ReportType $ReportType -Cutoff $cutoff -IncludeNeverLoggedOn:$IncludeNeverLoggedOn -IncludeDisabled:$IncludeDisabled
    $properties = @('name', 'displayName', 'sAMAccountName', 'dNSHostName', 'userAccountControl', 'lastLogonTimestamp', 'whenCreated', 'whenChanged', 'distinguishedName', 'objectGUID')
    $converter = {
        param($row, $domainProfile, $objectTypeArgument, $reportTypeArgument, $referenceTimeArgument)
        ConvertTo-KNATADAccountReportRecord -Row $row -DomainProfile $domainProfile -ObjectType $objectTypeArgument -ReportType $reportTypeArgument -ReferenceTime $referenceTimeArgument
    }
    $converterArguments = @($ObjectType, $ReportType, $referenceTime)
    $response = Invoke-KNATADSearch -DomainProfile $profile -LdapFilter $filter -Properties $properties -Converter $converter -ConverterArguments $converterArguments -Provider $Provider -ResultLimit $ResultLimit -ObjectType ($ObjectType + 'AccountReport')
    $response | Add-Member -MemberType NoteProperty -Name ReportType -Value $ReportType
    $response | Add-Member -MemberType NoteProperty -Name InactiveDays -Value $(if ($ReportType -eq 'Stale') { $InactiveDays } else { $null })
    $response | Add-Member -MemberType NoteProperty -Name Cutoff -Value $cutoff
    $response | Add-Member -MemberType NoteProperty -Name ActivityBasis -Value 'lastLogonTimestamp (replicated approximate activity)'
    $response.PSObject.TypeNames.Insert(0, 'KNAT.AD.AccountReportResponse')
    return $response
}
