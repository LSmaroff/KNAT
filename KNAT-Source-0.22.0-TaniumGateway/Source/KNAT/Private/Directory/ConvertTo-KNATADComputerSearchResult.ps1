function ConvertTo-KNATADComputerSearchResult {
    [CmdletBinding()][OutputType([pscustomobject])]
    param ([Parameter(Mandatory)][object]$Row, [Parameter(Mandatory)][object]$DomainProfile)
    $state = Get-KNATADAccountState (Get-KNATADFirstAttribute $Row 'userAccountControl')
    $result=[pscustomobject]@{
        ObjectType='Computer'; DomainProfile=$DomainProfile.Name; Domain=$DomainProfile.Domain
        Name=[string](Get-KNATADFirstAttribute $Row 'name'); DnsHostName=[string](Get-KNATADFirstAttribute $Row 'dNSHostName')
        Enabled=$state.Enabled; OperatingSystem=[string](Get-KNATADFirstAttribute $Row 'operatingSystem')
        OperatingSystemVersion=[string](Get-KNATADFirstAttribute $Row 'operatingSystemVersion'); Location=[string](Get-KNATADFirstAttribute $Row 'location')
        Description=[string](Get-KNATADFirstAttribute $Row 'description'); LastLogonDate=ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'lastLogonTimestamp')
        Created=ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenCreated'); Modified=ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenChanged')
        DistinguishedName=[string](Get-KNATADFirstAttribute $Row 'distinguishedName'); ObjectGuid=ConvertTo-KNATADGuid (Get-KNATADFirstAttribute $Row 'objectGUID')
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.ComputerSearchResult'); return $result
}
