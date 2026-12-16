function Get-KNATADObjectDetailInternal {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateSet('User','Computer','Group')][string]$ObjectType,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Identity,
        [string]$DomainProfile,
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider = 'Auto',
        [ValidateSet('Summary','Standard','Advanced')][string]$DetailLevel = 'Standard',
        [AllowEmptyCollection()][string[]]$Property = @(),
        [AllowNull()][object]$Configuration
    )
    $properties = @(Get-KNATADDetailPropertySet -ObjectType $ObjectType -DetailLevel $DetailLevel -Property $Property)
    $resolution = Get-KNATADObjectRow -ObjectType $ObjectType -Identity $Identity -Properties $properties -DomainProfile $DomainProfile -Provider $Provider -Configuration $Configuration
    return ConvertTo-KNATADObjectDetail -Resolution $resolution -DetailLevel $DetailLevel -Properties $properties
}
