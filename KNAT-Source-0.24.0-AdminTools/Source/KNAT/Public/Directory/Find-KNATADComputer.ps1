function Find-KNATADComputer {
    <#
    .SYNOPSIS
        Searches computers through a configured read-only Active Directory profile.
    .PARAMETER ResolveIPAddress
        Adds IPAddress, looked up in DNS, to each computer found.
    #>
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [string]$DomainProfile, [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [string]$Name, [string]$OperatingSystem, [string]$OperatingSystemVersion,
        [string]$Location, [string]$Description,
        [ValidateSet('Exact','StartsWith','Contains')][string]$MatchMode='StartsWith',
        [Nullable[bool]]$Enabled, [ValidateRange(1,500)][int]$ResultLimit=100,
        [switch]$ResolveIPAddress,
        [AllowNull()][object]$Configuration
    )
    $profile=Get-KNATADDomainProfile -Name $DomainProfile -Configuration $Configuration
    $filter=New-KNATADComputerFilter -Name $Name -OperatingSystem $OperatingSystem -OperatingSystemVersion $OperatingSystemVersion -Location $Location -Description $Description -MatchMode $MatchMode -Enabled $Enabled
    $properties=@('distinguishedName','objectGUID','name','dNSHostName','operatingSystem','operatingSystemVersion','location','description','userAccountControl','whenCreated','whenChanged','lastLogonTimestamp')
    $converter={ param($row,$domainProfile) ConvertTo-KNATADComputerSearchResult -Row $row -DomainProfile $domainProfile }
    $response = Invoke-KNATADSearch -DomainProfile $profile -LdapFilter $filter -Properties $properties -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'Computer'
    if (-not $ResolveIPAddress) { return $response }
    # -ResolveIPAddress adds IPAddress, looked up in DNS, to each computer found.
    foreach ($result in @($response.Items)) {
        if ($null -eq $result -or $null -eq $result.PSObject.Properties['Name']) { continue }
        $hostName = [string]$result.DnsHostName
        if ([string]::IsNullOrWhiteSpace($hostName)) { $hostName = [string]$result.Name }
        $address = ''
        if (-not [string]::IsNullOrWhiteSpace($hostName)) { $address = [string](Resolve-KNATComputerIPAddress -HostName $hostName) }
        $result | Add-Member -NotePropertyName 'IPAddress' -NotePropertyValue $address -Force
    }
    return $response
}
