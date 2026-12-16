function Get-KNATADGroupDetail {
    <#
    .SYNOPSIS
        Returns a bounded read-only Active Directory group detail record.
    #>
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory,ValueFromPipelineByPropertyName)][Alias('DistinguishedName','SamAccountName','Name')][ValidateNotNullOrEmpty()][string]$Identity,
        [string]$DomainProfile,
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [ValidateSet('Summary','Standard','Advanced')][string]$DetailLevel='Standard',
        [AllowEmptyCollection()][string[]]$Property=@(),
        [AllowNull()][object]$Configuration
    )
    process {
        Get-KNATADObjectDetailInternal -ObjectType 'Group' -Identity $Identity -DomainProfile $DomainProfile -Provider $Provider -DetailLevel $DetailLevel -Property $Property -Configuration $Configuration
    }
}
