function Get-KNATDRACommandName {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('User', 'Computer', 'Group', 'OrganizationalUnit')]
        [string]$ObjectType
    )

    switch ($ObjectType) {
        'User' { return 'Get-DRAUser' }
        'Computer' { return 'Get-DRAComputer' }
        'Group' { return 'Get-DRAGroup' }
        'OrganizationalUnit' { return 'Get-DRAOU' }
    }
}
