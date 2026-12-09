function ConvertTo-KNATADAccountReportRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Row,
        [Parameter(Mandatory)][object]$DomainProfile,
        [Parameter(Mandatory)][ValidateSet('User', 'Computer')][string]$ObjectType,
        [Parameter(Mandatory)][ValidateSet('Disabled', 'Stale')][string]$ReportType,
        [Parameter(Mandatory)][datetime]$ReferenceTime
    )

    $state = Get-KNATADAccountState (Get-KNATADFirstAttribute $Row 'userAccountControl')
    $lastLogon = ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'lastLogonTimestamp')
    $daysSinceLastLogon = $null
    if ($null -ne $lastLogon) {
        $elapsed = $ReferenceTime.ToUniversalTime() - ([datetime]$lastLogon).ToUniversalTime()
        $daysSinceLastLogon = [int][math]::Floor([math]::Max(0, $elapsed.TotalDays))
    }

    $displayName = [string](Get-KNATADFirstAttribute $Row 'displayName')
    $name = [string](Get-KNATADFirstAttribute $Row 'name')
    if ([string]::IsNullOrWhiteSpace($displayName)) { $displayName = $name }

    $result = [pscustomobject]@{
        ObjectType        = $ObjectType
        ReportType        = $ReportType
        DomainProfile     = $DomainProfile.Name
        Domain            = $DomainProfile.Domain
        Name              = $name
        DisplayName       = $displayName
        SamAccountName    = [string](Get-KNATADFirstAttribute $Row 'sAMAccountName')
        DnsHostName       = [string](Get-KNATADFirstAttribute $Row 'dNSHostName')
        Enabled           = $state.Enabled
        PasswordNeverExpires = $state.PasswordNeverExpires
        SmartCardRequired = $state.SmartCardRequired
        LastLogonDate     = $lastLogon
        NeverLoggedOn     = ($null -eq $lastLogon)
        DaysSinceLastLogon = $daysSinceLastLogon
        Created           = ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenCreated')
        Modified          = ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenChanged')
        DistinguishedName = [string](Get-KNATADFirstAttribute $Row 'distinguishedName')
        ObjectGuid        = ConvertTo-KNATADGuid (Get-KNATADFirstAttribute $Row 'objectGUID')
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.AD.AccountReportRecord')
    return $result
}
