function ConvertTo-KNATADOrganizationalUnitResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Row,
        [Parameter(Mandatory)][object]$DomainProfile
    )

    $result = [pscustomobject]@{
        ObjectType        = 'OrganizationalUnit'
        DomainProfile     = $DomainProfile.Name
        Domain            = $DomainProfile.Domain
        Name              = [string](Get-KNATADFirstAttribute $Row 'name')
        OrganizationalUnit = [string](Get-KNATADFirstAttribute $Row 'ou')
        Description       = [string](Get-KNATADFirstAttribute $Row 'description')
        ManagedBy         = [string](Get-KNATADFirstAttribute $Row 'managedBy')
        Created           = ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenCreated')
        Modified          = ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenChanged')
        DistinguishedName = [string](Get-KNATADFirstAttribute $Row 'distinguishedName')
        ObjectGuid        = ConvertTo-KNATADGuid (Get-KNATADFirstAttribute $Row 'objectGUID')
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.AD.OrganizationalUnitResult')
    return $result
}
