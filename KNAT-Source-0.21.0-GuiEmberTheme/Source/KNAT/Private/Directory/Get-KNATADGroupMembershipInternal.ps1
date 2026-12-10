function Get-KNATADGroupMembershipInternal {
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateSet('User','Computer')][string]$ObjectType,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Identity,
        [string]$DomainProfile,
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [ValidateSet('Direct','Transitive','Both')][string]$MembershipMode='Both',
        [ValidateRange(1,500)][int]$ResultLimit=500,
        [AllowNull()][object]$Configuration
    )
    $properties=@('distinguishedName','objectGUID','objectSid','cn','sAMAccountName','memberOf','primaryGroupID')
    $resolution=Get-KNATADObjectRow -ObjectType $ObjectType -Identity $Identity -Properties $properties -DomainProfile $DomainProfile -Provider $Provider -Configuration $Configuration
    $objectDn=[string](Get-KNATADFirstAttribute $resolution.Row 'distinguishedName')
    $directDns=@(Get-KNATADAttributeValues $resolution.Row 'memberOf' | ForEach-Object {[string]$_})
    $records=New-Object System.Collections.Generic.List[object]
    $warnings=New-Object System.Collections.Generic.List[string]
    $seen=@{}
    $transitiveComplete=$true
    $primaryComplete=$true

    if ($MembershipMode -in @('Direct','Both')) {
        foreach($group in @(Resolve-KNATADGroupDistinguishedNames -DomainProfile $resolution.DomainProfile -DistinguishedName $directDns -Provider $Provider -ResultLimit $ResultLimit)) {
            $key=([string]$group.DistinguishedName).ToLowerInvariant()
            if (-not $seen.ContainsKey($key)) {
                $records.Add((ConvertTo-KNATADMembershipRecord $group 'Direct'))
                $seen[$key]=$true
            }
        }
    }
    if ($MembershipMode -in @('Transitive','Both') -and $records.Count -lt $ResultLimit) {
        try {
            $filter=New-KNATADMembershipFilter -MemberDistinguishedName $objectDn -Mode Transitive
            $props=@('distinguishedName','objectGUID','cn','displayName','sAMAccountName','groupType','mail','managedBy','description','whenCreated','whenChanged')
            $converter={param($row,$profile) ConvertTo-KNATADGroupSearchResult -Row $row -DomainProfile $profile}
            $response=Invoke-KNATADSearch -DomainProfile $resolution.DomainProfile -LdapFilter $filter -Properties $props -Converter $converter -Provider $Provider -ResultLimit ($ResultLimit-$records.Count) -ObjectType 'Group'
            foreach($group in @($response.Items)) {
                $key=([string]$group.DistinguishedName).ToLowerInvariant()
                if (-not $seen.ContainsKey($key)) {
                    $type=if(@($directDns | Where-Object {[string]::Equals([string]$_,[string]$group.DistinguishedName,[StringComparison]::OrdinalIgnoreCase)}).Count -gt 0){'Direct'}else{'Nested'}
                    $records.Add((ConvertTo-KNATADMembershipRecord $group $type))
                    $seen[$key]=$true
                }
            }
        }
        catch {
            $transitiveComplete=$false
            if ($MembershipMode -eq 'Transitive') { throw }
            $warnings.Add('Transitive membership could not be completed. Direct and primary memberships are returned when available. ' + $_.Exception.Message)
        }
    }

    $primaryRid=Get-KNATADFirstAttribute $resolution.Row 'primaryGroupID'
    if ($null -eq $primaryRid) {
        $primaryComplete=$false
        $warnings.Add('Primary group could not be resolved because primaryGroupID was not returned.')
    }
    elseif ($records.Count -lt $ResultLimit) {
        try {
            $objectSid=Get-KNATADFirstAttribute $resolution.Row 'objectSid'
            if ($null -eq $objectSid) { throw 'objectSid was not returned.' }
            $primarySid=Get-KNATADPrimaryGroupSid -ObjectSid $objectSid -PrimaryGroupId ([uint32]$primaryRid)
            $group=Resolve-KNATADGroupSecurityIdentifier -DomainProfile $resolution.DomainProfile -SecurityIdentifier $primarySid -Provider $Provider
            $key=([string]$group.DistinguishedName).ToLowerInvariant()
            if (-not $seen.ContainsKey($key)) {
                $records.Add((ConvertTo-KNATADMembershipRecord $group 'Primary'))
                $seen[$key]=$true
            }
        }
        catch {
            $primaryComplete=$false
            $warnings.Add('Primary group could not be resolved by its security identifier. ' + $_.Exception.Message)
        }
    }
    else {
        $primaryComplete=$false
    }

    $truncated=($records.Count -ge $ResultLimit)
    $isComplete=(-not $truncated) -and $primaryComplete
    if ($MembershipMode -in @('Transitive','Both') -and -not $transitiveComplete) { $isComplete=$false }
    $result=[pscustomobject]@{
        SchemaVersion='1.2'; ObjectType=$ObjectType; Identity=$Identity
        DistinguishedName=$objectDn; DomainProfile=$resolution.DomainProfile.Name
        Domain=$resolution.DomainProfile.Domain; Provider=$resolution.Provider
        MembershipMode=$MembershipMode; ResultLimit=$ResultLimit
        MembershipCount=$records.Count; Truncated=$truncated
        IsComplete=$isComplete; Warnings=$warnings.ToArray()
        Memberships=@($records | Sort-Object Category,GroupName,MembershipType)
        CollectedAt=[datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0,'KNAT.AD.GroupMembershipResponse')
    return $result
}
