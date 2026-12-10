function ConvertTo-KNATADOrganizationalMailboxResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Row,
        [Parameter(Mandatory)][object]$DomainProfile
    )

    $state = Get-KNATADAccountState (Get-KNATADFirstAttribute $Row 'userAccountControl')
    $delegates = @(Get-KNATADAttributeValues -InputObject $Row -Name 'msExchDelegateListLink')
    $publicDelegates = @(Get-KNATADAttributeValues -InputObject $Row -Name 'publicDelegates')
    $result = [pscustomobject]@{
        ObjectType          = 'OrganizationalMailbox'
        DomainProfile       = $DomainProfile.Name
        Domain              = $DomainProfile.Domain
        DisplayName         = [string](Get-KNATADFirstAttribute $Row 'displayName')
        CommonName          = [string](Get-KNATADFirstAttribute $Row 'cn')
        SamAccountName      = [string](Get-KNATADFirstAttribute $Row 'sAMAccountName')
        EmailAddress        = [string](Get-KNATADFirstAttribute $Row 'mail')
        TargetAddress       = [string](Get-KNATADFirstAttribute $Row 'targetAddress')
        Manager             = [string](Get-KNATADFirstAttribute $Row 'manager')
        Base                = [string](Get-KNATADFirstAttribute $Row 'l')
        EmployeeType        = [string](Get-KNATADFirstAttribute $Row 'employeeType')
        Enabled             = $state.Enabled
        DelegateCount       = $delegates.Count
        PublicDelegateCount = $publicDelegates.Count
        Created             = ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenCreated')
        Modified            = ConvertTo-KNATADDateTime (Get-KNATADFirstAttribute $Row 'whenChanged')
        DistinguishedName   = [string](Get-KNATADFirstAttribute $Row 'distinguishedName')
        ObjectGuid          = ConvertTo-KNATADGuid (Get-KNATADFirstAttribute $Row 'objectGUID')
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.AD.OrganizationalMailboxResult')
    return $result
}
