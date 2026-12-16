function Get-KNATADGroupMembership {
    <# .SYNOPSIS Returns direct, nested, and primary group membership for a user or computer. #>
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory,ValueFromPipelineByPropertyName)][Alias('SamAccountName','DistinguishedName','Name')][string]$Identity,
        [ValidateSet('User','Computer')][string]$ObjectType='User',
        [string]$DomainProfile,
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [ValidateSet('Direct','Transitive','Both')][string]$MembershipMode='Both',
        [ValidateRange(1,500)][int]$ResultLimit=500,
        [AllowNull()][object]$Configuration
    )
    process { Get-KNATADGroupMembershipInternal -ObjectType $ObjectType -Identity $Identity -DomainProfile $DomainProfile -Provider $Provider -MembershipMode $MembershipMode -ResultLimit $ResultLimit -Configuration $Configuration }
}
