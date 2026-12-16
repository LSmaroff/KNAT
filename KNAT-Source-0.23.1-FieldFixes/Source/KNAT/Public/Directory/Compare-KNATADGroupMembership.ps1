function Compare-KNATADGroupMembership {
    <# .SYNOPSIS Compares read-only Active Directory group membership for two users or computers. #>
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][string]$ReferenceIdentity,
        [Parameter(Mandatory)][string]$DifferenceIdentity,
        [ValidateSet('User','Computer')][string]$ObjectType='User',
        [string]$DomainProfile,
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [ValidateSet('Direct','Transitive','Both')][string]$MembershipMode='Both',
        [ValidateRange(1,500)][int]$ResultLimit=500,
        [AllowNull()][object]$Configuration
    )
    $reference=Get-KNATADGroupMembershipInternal -ObjectType $ObjectType -Identity $ReferenceIdentity -DomainProfile $DomainProfile -Provider $Provider -MembershipMode $MembershipMode -ResultLimit $ResultLimit -Configuration $Configuration
    $difference=Get-KNATADGroupMembershipInternal -ObjectType $ObjectType -Identity $DifferenceIdentity -DomainProfile $DomainProfile -Provider $Provider -MembershipMode $MembershipMode -ResultLimit $ResultLimit -Configuration $Configuration
    $comparisons=@(Compare-KNATADMembershipCollection -ReferenceMembership $reference.Memberships -DifferenceMembership $difference.Memberships)
    $warnings=@($reference.Warnings)+@($difference.Warnings)
    $result=[pscustomobject]@{
        SchemaVersion='1.1'; ObjectType=$ObjectType
        ReferenceIdentity=$ReferenceIdentity; DifferenceIdentity=$DifferenceIdentity
        DomainProfile=$reference.DomainProfile; Domain=$reference.Domain
        Provider=$reference.Provider; MembershipMode=$MembershipMode
        IsComplete=([bool]$reference.IsComplete -and [bool]$difference.IsComplete)
        Warnings=@($warnings | Select-Object -Unique)
        ComparisonCount=$comparisons.Count; Comparisons=$comparisons
        ReferenceCount=$reference.MembershipCount; DifferenceCount=$difference.MembershipCount
        CollectedAt=[datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.GroupMembershipComparison')
    return $result
}
