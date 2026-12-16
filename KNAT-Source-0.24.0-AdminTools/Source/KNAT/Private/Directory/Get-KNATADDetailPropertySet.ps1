function Get-KNATADDetailPropertySet {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory)][ValidateSet('User','Computer','Group')][string]$ObjectType,
        [ValidateSet('Summary','Standard','Advanced')][string]$DetailLevel = 'Standard',
        [AllowEmptyCollection()][string[]]$Property = @()
    )

    $common = @('distinguishedName','objectGUID','objectClass','cn','displayName','sAMAccountName','description','whenCreated','whenChanged')
    $standard = switch ($ObjectType) {
        'User' { @('userPrincipalName','givenName','initials','sn','personalTitle','title','o','physicalDeliveryOfficeName','telephoneNumber','mail','l','manager','userAccountControl','lockoutTime','pwdLastSet','accountExpires','lastLogonTimestamp','lastLogon','employeeType','iaTrainingDate','msNPAllowDialin','primaryGroupID','objectSid','memberOf') }
        'Computer' { @('dNSHostName','operatingSystem','operatingSystemVersion','operatingSystemServicePack','location','managedBy','userAccountControl','lockoutTime','pwdLastSet','lastLogonTimestamp','lastLogon','primaryGroupID','objectSid','memberOf') }
        'Group' { @('groupType','mail','managedBy','primaryGroupToken','memberOf') }
    }
    $advanced = switch ($ObjectType) {
        'User' { @('mailNickname','targetAddress','proxyAddresses','msExchHomeServerName','homeMDB','msExchDelegateListBL','authOrigBL','managedObjects','profilePath','company','department','streetAddress','roomNumber','buildingName') }
        'Computer' { @('servicePrincipalName','msDS-SupportedEncryptionTypes') }
        'Group' { @('authOrig','authOrigBL','member') }
    }

    $result = New-Object System.Collections.Generic.List[string]
    foreach ($name in $common) { if (-not $result.Contains($name)) { $result.Add($name) } }
    if ($DetailLevel -ne 'Summary') {
        foreach ($name in $standard) { if (-not $result.Contains($name)) { $result.Add($name) } }
    }
    if ($DetailLevel -eq 'Advanced') {
        foreach ($name in $advanced) { if (-not $result.Contains($name)) { $result.Add($name) } }
    }
    foreach ($name in $Property) {
        if ($name -notmatch '^[A-Za-z][A-Za-z0-9-]*$') { throw "Invalid Active Directory attribute name: $name" }
        if (-not $result.Contains($name)) { $result.Add($name) }
    }
    return $result.ToArray()
}
