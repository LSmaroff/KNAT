function Compare-KNATADMembershipCollection {
    [CmdletBinding()][OutputType([pscustomobject[]])]
    param (
        [AllowEmptyCollection()][object[]]$ReferenceMembership=@(),
        [AllowEmptyCollection()][object[]]$DifferenceMembership=@()
    )
    $reference=@{}; $difference=@{}
    foreach($item in $ReferenceMembership) {
        $key=if(-not [string]::IsNullOrWhiteSpace([string]$item.DistinguishedName)){[string]$item.DistinguishedName}else{[string]$item.GroupName}
        if(-not [string]::IsNullOrWhiteSpace($key)){$reference[$key.ToLowerInvariant()]=$item}
    }
    foreach($item in $DifferenceMembership) {
        $key=if(-not [string]::IsNullOrWhiteSpace([string]$item.DistinguishedName)){[string]$item.DistinguishedName}else{[string]$item.GroupName}
        if(-not [string]::IsNullOrWhiteSpace($key)){$difference[$key.ToLowerInvariant()]=$item}
    }
    $keys=@(@($reference.Keys)+@($difference.Keys) | Sort-Object -Unique)
    $records=foreach($key in $keys) {
        $r=if($reference.ContainsKey($key)){$reference[$key]}else{$null}
        $d=if($difference.ContainsKey($key)){$difference[$key]}else{$null}
        $source=if($null -ne $r){$r}else{$d}
        $record=[pscustomobject]@{
            GroupName=$source.GroupName; SamAccountName=$source.SamAccountName
            DistinguishedName=$source.DistinguishedName; ObjectGuid=$source.ObjectGuid
            Category=$source.Category; Scope=$source.Scope
            ComparisonState=if($null -ne $r -and $null -ne $d){'Both'}elseif($null -ne $r){'ReferenceOnly'}else{'DifferenceOnly'}
            ReferenceMembershipType=if($null -eq $r){$null}else{$r.MembershipType}
            DifferenceMembershipType=if($null -eq $d){$null}else{$d.MembershipType}
        }
        $record.PSObject.TypeNames.Insert(0,'KNAT.AD.GroupMembershipComparisonRecord'); $record
    }
    return @($records | Sort-Object ComparisonState,Category,GroupName)
}
