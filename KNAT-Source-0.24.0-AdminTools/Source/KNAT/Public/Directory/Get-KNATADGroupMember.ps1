function Get-KNATADGroupMember {
    <# .SYNOPSIS Returns bounded direct or transitive members of an Active Directory group. #>
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory,ValueFromPipelineByPropertyName)][Alias('SamAccountName','DistinguishedName','Name')][string]$Identity,
        [string]$DomainProfile,
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [ValidateSet('Direct','Transitive')][string]$MembershipMode='Direct',
        [ValidateRange(1,500)][int]$ResultLimit=500,
        [AllowNull()][object]$Configuration
    )
    process {
        $properties=@('distinguishedName','objectGUID','cn','sAMAccountName','primaryGroupToken')
        $resolution=Get-KNATADObjectRow -ObjectType Group -Identity $Identity -Properties $properties -DomainProfile $DomainProfile -Provider $Provider -Configuration $Configuration
        $groupDn=[string](Get-KNATADFirstAttribute $resolution.Row 'distinguishedName')
        $primaryToken=Get-KNATADFirstAttribute $resolution.Row 'primaryGroupToken'
        $filter=New-KNATADGroupMemberFilter -GroupDistinguishedName $groupDn -Mode $MembershipMode -PrimaryGroupToken $primaryToken
        $props=@('distinguishedName','objectGUID','objectClass','objectCategory','name','cn','displayName','sAMAccountName','userAccountControl','primaryGroupID')
        $converter={param($row,$profile) ConvertTo-KNATADGroupMemberRecord -Row $row -DomainProfile $profile}
        $response=Invoke-KNATADSearch -DomainProfile $resolution.DomainProfile -LdapFilter $filter -Properties $props -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'DirectoryPrincipal'
        $directDns=@()
        if ($MembershipMode -eq 'Transitive') {
            $directFilter=New-KNATADGroupMemberFilter -GroupDistinguishedName $groupDn -Mode Direct -PrimaryGroupToken $primaryToken
            $directResponse=Invoke-KNATADSearch -DomainProfile $resolution.DomainProfile -LdapFilter $directFilter -Properties $props -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'DirectoryPrincipal'
            $directDns=@($directResponse.Items | ForEach-Object {[string]$_.DistinguishedName})
        }
        $members=foreach($member in @($response.Items)) {
            $isPrimary=($null -ne $primaryToken -and $null -ne $member.PrimaryGroupId -and [int]$member.PrimaryGroupId -eq [int]$primaryToken)
            $type=if($isPrimary){'Primary'}elseif($MembershipMode -eq 'Direct'){'Direct'}elseif(@($directDns | Where-Object {[string]::Equals([string]$_,[string]$member.DistinguishedName,[StringComparison]::OrdinalIgnoreCase)}).Count -gt 0){'Direct'}else{'Nested'}
            $member.MembershipType=$type; $member
        }
        $result=[pscustomobject]@{
            SchemaVersion='1.0'; GroupIdentity=$Identity; GroupDistinguishedName=$groupDn
            DomainProfile=$resolution.DomainProfile.Name; Domain=$resolution.DomainProfile.Domain
            Provider=$response.Provider; MembershipMode=$MembershipMode; ResultLimit=$ResultLimit
            MemberCount=@($members).Count; Truncated=$response.Truncated; Members=@($members)
            CollectedAt=[datetimeoffset]::Now
        }
        $result.PSObject.TypeNames.Insert(0,'KNAT.AD.GroupMemberResponse')
        return $result
    }
}
