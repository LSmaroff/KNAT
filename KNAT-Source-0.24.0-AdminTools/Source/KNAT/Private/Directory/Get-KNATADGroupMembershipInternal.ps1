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
    # Direct groups that could not be resolved: key -> index in $records and message.
    $placeholders=@{}
    $transitiveComplete=$true
    $primaryComplete=$true
    $directComplete=$true
    $searchTruncated=$false
    $primaryGroup=$null
    $props=@('distinguishedName','objectGUID','cn','displayName','sAMAccountName','groupType','mail','managedBy','description','whenCreated','whenChanged')
    $converter={param($row,$profile) ConvertTo-KNATADGroupSearchResult -Row $row -DomainProfile $profile}

    # Native LDAP returns only the first values of a memberOf that exceeds the server's MaxValRange.
    $partialAttributes=@(Get-KNATADAttributeValues $resolution.Row 'KNAT.PartialAttributes' | ForEach-Object {[string]$_})
    if ($partialAttributes -contains 'memberOf') {
        $directComplete=$false
        $warnings.Add('The directory returned only part of memberOf. Direct memberships are incomplete.')
    }

    if ($MembershipMode -in @('Direct','Both')) {
        $directResolution=Resolve-KNATADGroupDistinguishedNames -DomainProfile $resolution.DomainProfile -DistinguishedName $directDns -Provider $Provider -ResultLimit $ResultLimit
        foreach($group in @($directResolution.Records)) {
            $key=([string]$group.DistinguishedName).ToLowerInvariant()
            if (-not $seen.ContainsKey($key)) {
                $records.Add((ConvertTo-KNATADMembershipRecord $group 'Direct'))
                $seen[$key]=$true
            }
        }
        foreach($failure in @($directResolution.Failures)) {
            $failedDn=[string]$failure.DistinguishedName
            $key=$failedDn.ToLowerInvariant()
            if ($seen.ContainsKey($key)) { continue }
            # Keep the membership as a Direct row with the name from the DN's first RDN.
            $rdn=[regex]::Match($failedDn,'^[^=]+=((?:\\.|[^,\\])*)')
            $groupName=if($rdn.Success){$rdn.Groups[1].Value -replace '\\(.)','$1'}else{$failedDn}
            $placeholder=[pscustomobject]@{Name=$groupName; SamAccountName=$null; DistinguishedName=$failedDn; ObjectGuid=$null; Category=$null; Scope=$null}
            $placeholders[$key]=[pscustomobject]@{Index=$records.Count; Message=[string]$failure.Message}
            $records.Add((ConvertTo-KNATADMembershipRecord $placeholder 'Direct'))
            $seen[$key]=$true
        }
    }

    # Adds groups from an in-chain search and keeps its provider warnings. The result repeats
    # groups that are already listed (the direct groups, for example), so the search gets the
    # full limit and additions stop at ResultLimit. A transitive row replaces a placeholder for
    # an unresolved direct group. Returns $true when groups were left out.
    $addChainGroups={
        param($Response)
        $warningProperty=$Response.PSObject.Properties['Warnings']
        if ($null -ne $warningProperty) {
            foreach($warning in @($warningProperty.Value)) { $warnings.Add([string]$warning) }
        }
        foreach($group in @($Response.Items)) {
            $key=([string]$group.DistinguishedName).ToLowerInvariant()
            if ($placeholders.ContainsKey($key)) {
                $records[[int]$placeholders[$key].Index]=(ConvertTo-KNATADMembershipRecord $group 'Direct')
                $placeholders.Remove($key)
                continue
            }
            if ($seen.ContainsKey($key)) { continue }
            if ($records.Count -ge $ResultLimit) { return $true }
            $type=if(@($directDns | Where-Object {[string]::Equals([string]$_,[string]$group.DistinguishedName,[StringComparison]::OrdinalIgnoreCase)}).Count -gt 0){'Direct'}else{'Nested'}
            $records.Add((ConvertTo-KNATADMembershipRecord $group $type))
            $seen[$key]=$true
        }
        return [bool]$Response.Truncated
    }

    if ($MembershipMode -in @('Transitive','Both') -and $records.Count -lt $ResultLimit) {
        try {
            $filter=New-KNATADMembershipFilter -MemberDistinguishedName $objectDn -Mode Transitive
            $response=Invoke-KNATADSearch -DomainProfile $resolution.DomainProfile -LdapFilter $filter -Properties $props -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'Group'
            if (& $addChainGroups $response) { $searchTruncated=$true }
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
            $primaryGroup=$group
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

    # Primary-group membership is implied by primaryGroupID and is not a member link, so the
    # account-rooted in-chain search never returns the groups that contain the primary group
    # (for example BUILTIN\Users, which contains Domain Users). Search from the primary group.
    if ($MembershipMode -in @('Transitive','Both') -and $null -ne $primaryGroup) {
        $primaryDn=[string]$primaryGroup.DistinguishedName
        if ([string]::IsNullOrWhiteSpace($primaryDn)) {
            $transitiveComplete=$false
            $warnings.Add('Groups that contain the primary group could not be searched because its distinguished name was not returned.')
        }
        elseif ($records.Count -ge $ResultLimit) {
            $searchTruncated=$true
        }
        else {
            try {
                $filter=New-KNATADMembershipFilter -MemberDistinguishedName $primaryDn -Mode Transitive
                $response=Invoke-KNATADSearch -DomainProfile $resolution.DomainProfile -LdapFilter $filter -Properties $props -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'Group'
                if (& $addChainGroups $response) { $searchTruncated=$true }
            }
            catch {
                $transitiveComplete=$false
                $warnings.Add('Groups that contain the primary group could not be searched. Direct, transitive and primary memberships are returned. ' + $_.Exception.Message)
            }
        }
    }

    if ($placeholders.Count -gt 0) {
        $directComplete=$false
        $messages=@($placeholders.Values | Sort-Object Index | Select-Object -First 3 | ForEach-Object {$_.Message})
        $warnings.Add(('{0} direct group membership(s) could not be resolved and are listed with only their distinguished name. ' -f $placeholders.Count) + ($messages -join ' '))
    }
    if ($searchTruncated) {
        $warnings.Add("Transitive membership exceeded the result limit of $ResultLimit. Nested memberships are incomplete.")
    }
    $truncated=($records.Count -ge $ResultLimit) -or $searchTruncated
    $isComplete=(-not $truncated) -and $primaryComplete -and $directComplete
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
