function Get-KNATADUserDetail {
    <#
    .SYNOPSIS
        Returns a bounded read-only Active Directory user detail record.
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
        Get-KNATADObjectDetailInternal -ObjectType 'User' -Identity $Identity -DomainProfile $DomainProfile -Provider $Provider -DetailLevel $DetailLevel -Property $Property -Configuration $Configuration
    }
}
