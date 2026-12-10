function Find-KNATADGroup {
    <#
    .SYNOPSIS
        Searches groups through a configured read-only Active Directory profile.
    #>
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [string]$DomainProfile, [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [string]$Name, [string]$SamAccountName,
        [ValidateSet('Any','Security','Distribution')][string]$Category='Any',
        [ValidateSet('Any','Global','DomainLocal','Universal')][string]$Scope='Any',
        [Nullable[bool]]$MailEnabled,
        [ValidateSet('Exact','StartsWith','Contains')][string]$MatchMode='StartsWith',
        [ValidateRange(1,500)][int]$ResultLimit=100, [AllowNull()][object]$Configuration
    )
    $profile=Get-KNATADDomainProfile -Name $DomainProfile -Configuration $Configuration
    $filter=New-KNATADGroupFilter -Name $Name -SamAccountName $SamAccountName -Category $Category -Scope $Scope -MailEnabled $MailEnabled -MatchMode $MatchMode
    $properties=@('distinguishedName','objectGUID','cn','displayName','sAMAccountName','groupType','mail','managedBy','description','whenCreated','whenChanged')
    $converter={ param($row,$domainProfile) ConvertTo-KNATADGroupSearchResult -Row $row -DomainProfile $domainProfile }
    return Invoke-KNATADSearch -DomainProfile $profile -LdapFilter $filter -Properties $properties -Converter $converter -Provider $Provider -ResultLimit $ResultLimit -ObjectType 'Group'
}
