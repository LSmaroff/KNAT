#requires -Version 5.1

<#
FIDI - Fast Information Doodad Interface
Modern localhost browser edition.
Binds only to 127.0.0.1 and uses the current user's AD permissions.

This file is intentionally pure ASCII so Windows PowerShell 5.1 reads it
correctly with or without a UTF-8 BOM. Use HTML entities or \u escapes for
any special characters in the embedded page.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# --- AUTO-RELOCATE TO LOCAL DOCUMENTS FOLDER ---
# USERPROFILE\Documents is used on purpose instead of the MyDocuments special
# folder, which points at OneDrive when Known Folder Move is enabled.
$LocalDocsFolder = Join-Path $env:USERPROFILE 'Documents\FIDI'

# $PSCommandPath is empty when the code is pasted into a console or run from
# an unsaved editor tab; skip relocation in that case instead of failing.
if ($PSCommandPath) {
    $TargetScriptPath = Join-Path $LocalDocsFolder (Split-Path -Leaf $PSCommandPath)

    if ($PSCommandPath -ne $TargetScriptPath) {
        if (-not (Test-Path -LiteralPath $LocalDocsFolder)) {
            New-Item -ItemType Directory -Path $LocalDocsFolder -Force | Out-Null
        }

        # Copy script to the local Documents\FIDI folder and unblock it
        Copy-Item -LiteralPath $PSCommandPath -Destination $TargetScriptPath -Force
        Unblock-File -LiteralPath $TargetScriptPath -ErrorAction SilentlyContinue

        # Relaunch from the new local path. Both steps above throw on failure,
        # so the original is only removed after a successful copy and launch.
        Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$TargetScriptPath`""

        # Optional: Delete the original file from OneDrive so users don't keep clicking the old one
        Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue

        exit
    }
}
# -----------------------------------------------

$Port = 8765
$Area52Domain = 'AREA52.AFNOAPPS.USAF.MIL'
$MedDomain = 'MED.DS.OSD.MIL'
$Domains = @($Area52Domain, $MedDomain)
$QueryTypes = @('user', 'group', 'computer', 'organizational')

$Token = [Guid]::NewGuid().ToString('N')
$Prefix = "http://127.0.0.1:$Port/"
$ExpectedHost = "127.0.0.1:$Port"
$AdModuleAvailable = $false
$script:ShutdownRequested = $false

# Attributes stored as Windows FILETIME integers.
$FileTimeAttributes = @('lastLogon', 'lastLogonTimestamp', 'lockoutTime', 'pwdLastSet', 'accountExpires', 'badPasswordTime')

try {
    if (Get-Module -ListAvailable -Name ActiveDirectory) {
        Import-Module ActiveDirectory -ErrorAction Stop
        $AdModuleAvailable = $true
    }
}
catch {
    $AdModuleAvailable = $false
}

# Validation errors are returned to the browser as a clean 400 message
# instead of a 500 with script line details.
function New-InputError {
    param([Parameter(Mandatory)][string]$Message)

    $exception = New-Object System.ArgumentException($Message)
    $exception.Data['FidiInput'] = $true
    return $exception
}

function Escape-LdapValue {
    param([AllowNull()][string]$Value)

    if ($null -eq $Value) {
        return ''
    }

    $Value = $Value.Replace('\', '\5c')
    $Value = $Value.Replace('*', '\2a')
    $Value = $Value.Replace('(', '\28')
    $Value = $Value.Replace(')', '\29')
    return $Value.Replace([string][char]0, '\00')
}

function Get-DomainDn {
    param([Parameter(Mandatory)][string]$Domain)

    return (($Domain -split '\.') | ForEach-Object { "DC=$_" }) -join ','
}

function Get-DomainDnFromDistinguishedName {
    param([Parameter(Mandatory)][string]$DistinguishedName)

    $match = [regex]::Match($DistinguishedName, '(?i)(DC=[^,]+(?:,DC=[^,]+)*)$')
    if ($match.Success) {
        return $match.Groups[1].Value
    }
    return ''
}

function Get-SearchBase {
    param(
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Location
    )

    switch ($Location) {
        'Randolph AFB' {
            return 'OU=Randolph AFB,OU=AFCONUSWEST,OU=Bases,DC=AREA52,DC=AFNOAPPS,DC=USAF,DC=MIL'
        }
        'Lackland AFB' {
            return 'OU=Lackland AFB,OU=AFCONUSWEST,OU=Bases,DC=AREA52,DC=AFNOAPPS,DC=USAF,DC=MIL'
        }
        'Administration' {
            return 'OU=Administration,DC=AREA52,DC=AFNOAPPS,DC=USAF,DC=MIL'
        }
        default {
            return Get-DomainDn -Domain $Domain
        }
    }
}

function Get-Attribute {
    param(
        [Parameter(Mandatory)][object]$Object,
        [Parameter(Mandatory)][string]$Name
    )

    # A List avoids the quadratic cost of "+=" on large attributes such as member.
    $values = New-Object System.Collections.Generic.List[object]

    if ($Object -is [System.DirectoryServices.DirectoryEntry]) {
        foreach ($item in $Object.Properties[$Name]) {
            $values.Add($item)
        }
    }
    elseif ($null -ne $Object.PSObject.Properties[$Name]) {
        $value = $Object.PSObject.Properties[$Name].Value
        if ($null -ne $value) {
            if ($value -is [string] -or $value -isnot [System.Collections.IEnumerable]) {
                $values.Add($value)
            }
            else {
                foreach ($item in $value) {
                    $values.Add($item)
                }
            }
        }
    }

    return $values.ToArray()
}

function Get-FirstAttribute {
    param(
        [Parameter(Mandatory)][object]$Object,
        [Parameter(Mandatory)][string]$Name
    )

    # Force a collection even when Active Directory returns exactly one value.
    $values = @(Get-Attribute -Object $Object -Name $Name)
    if ($values.Count -gt 0) {
        return $values[0]
    }

    return $null
}

function ConvertTo-Int64Value {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) {
        return $null
    }

    if ($Value -is [Int64] -or $Value -is [Int32] -or $Value -is [UInt32] -or $Value -is [string]) {
        $parsed = [Int64]0
        if ([Int64]::TryParse([string]$Value, [ref]$parsed)) {
            return $parsed
        }
        return $null
    }

    # IADsLargeInteger COM objects (DirectoryEntry path). PowerShell 5.1 does not
    # always expose HighPart/LowPart as properties, so use late binding.
    try {
        if ($Value -is [System.__ComObject]) {
            $type = $Value.GetType()
            $high = [Int64]$type.InvokeMember('HighPart', [Reflection.BindingFlags]::GetProperty, $null, $Value, $null)
            $low = [UInt32]$type.InvokeMember('LowPart', [Reflection.BindingFlags]::GetProperty, $null, $Value, $null)
            return ($high -shl 32) -bor $low
        }
        if ($Value.PSObject.Properties['HighPart'] -and $Value.PSObject.Properties['LowPart']) {
            return ([Int64]$Value.HighPart -shl 32) -bor [UInt32]$Value.LowPart
        }
    }
    catch {
        # Not a large integer.
    }

    return $null
}

function Convert-AttributeValue {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) {
        return ''
    }

    if ($Value -is [byte[]]) {
        return "[Binary value: $($Value.Length) bytes]"
    }

    if ($Value -is [datetime]) {
        return $Value.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss UTC')
    }

    if ($Value -is [System.__ComObject]) {
        $fileTime = ConvertTo-Int64Value $Value
        if ($null -ne $fileTime -and $fileTime -gt 0) {
            try {
                return [datetime]::FromFileTimeUtc($fileTime).ToString('yyyy-MM-dd HH:mm:ss UTC')
            }
            catch {
                # Use the original string representation if this is not a file time.
            }
        }
    }

    return [string]$Value
}

function Format-UserAccountControl {
    param([AllowNull()][object]$Value)

    $uac = ConvertTo-Int64Value $Value
    if ($null -eq $uac) {
        return Convert-AttributeValue $Value
    }

    # Array of pairs, not [ordered]@{}: an OrderedDictionary treats integer
    # indexes as positions rather than keys.
    $flags = @(
        @(0x0002, 'Disabled'),
        @(0x0010, 'Locked out'),
        @(0x0020, 'Password not required'),
        @(0x0200, 'Normal account'),
        @(0x1000, 'Workstation account'),
        @(0x2000, 'Domain controller'),
        @(0x10000, 'Password never expires'),
        @(0x40000, 'Smart card required'),
        @(0x80000, 'Trusted for delegation'),
        @(0x100000, 'Not delegated'),
        @(0x800000, 'Password expired')
    )

    $names = foreach ($flag in $flags) {
        if (($uac -band $flag[0]) -ne 0) { $flag[1] }
    }

    if (@($names).Count -eq 0) {
        return [string]$uac
    }
    return "$uac ($(@($names) -join ', '))"
}

function Format-GroupType {
    param([AllowNull()][object]$Value)

    $groupType = ConvertTo-Int64Value $Value
    if ($null -eq $groupType) {
        return Convert-AttributeValue $Value
    }

    $category = if (($groupType -band 0x80000000L) -ne 0) { 'Security' } else { 'Distribution' }
    $scope = if (($groupType -band 0x2) -ne 0) { 'Global' }
    elseif (($groupType -band 0x4) -ne 0) { 'Domain local' }
    elseif (($groupType -band 0x8) -ne 0) { 'Universal' }
    else { 'Builtin' }

    return "$groupType ($category, $scope)"
}

function Format-AttributeValue {
    param(
        [Parameter(Mandatory)][string]$Name,
        [AllowNull()][object]$Value
    )

    switch ($Name) {
        'userAccountControl' { return Format-UserAccountControl $Value }
        'groupType' { return Format-GroupType $Value }
    }

    if ($FileTimeAttributes -contains $Name) {
        $fileTime = ConvertTo-Int64Value $Value
        if ($null -ne $fileTime) {
            if ($fileTime -le 0 -or $fileTime -eq [Int64]::MaxValue) {
                if ($Name -eq 'lockoutTime') { return 'Not locked out' }
                return 'Never'
            }
            try {
                return [datetime]::FromFileTimeUtc($fileTime).ToString('yyyy-MM-dd HH:mm:ss UTC')
            }
            catch {
                return [string]$fileTime
            }
        }
    }

    return Convert-AttributeValue $Value
}

function Get-DirectoryObject {
    param(
        [Parameter(Mandatory)][string]$DistinguishedName,
        [Parameter(Mandatory)][string]$Domain
    )

    if ($AdModuleAvailable) {
        try {
            return Get-ADObject -Identity $DistinguishedName -Server $Domain -Properties * -ErrorAction Stop
        }
        catch {
            # Continue to legacy native LDAP fallback.
        }
    }

    $entry = New-Object System.DirectoryServices.DirectoryEntry("LDAP://$DistinguishedName")
    $null = $entry.NativeObject
    return $entry
}

function Invoke-LdapSearch {
    param(
        [Parameter(Mandatory)][string]$SearchRoot,
        [Parameter(Mandatory)][string]$Filter,
        [Parameter(Mandatory)][string[]]$Properties,
        [int]$SizeLimit = 0,
        [int]$PageSize = 200
    )

    $root = $null
    $searcher = $null
    $results = $null
    $rows = New-Object System.Collections.Generic.List[hashtable]

    try {
        $root = New-Object System.DirectoryServices.DirectoryEntry("LDAP://$SearchRoot")
        $searcher = New-Object System.DirectoryServices.DirectorySearcher($root)
        $searcher.Filter = $Filter
        $searcher.SearchScope = [System.DirectoryServices.SearchScope]::Subtree
        $searcher.PageSize = $PageSize
        $searcher.SizeLimit = $SizeLimit
        $searcher.ServerTimeLimit = [TimeSpan]::FromSeconds(20)
        $searcher.ClientTimeout = [TimeSpan]::FromSeconds(25)
        $searcher.CacheResults = $false

        foreach ($property in $Properties) {
            $null = $searcher.PropertiesToLoad.Add($property)
        }

        $results = $searcher.FindAll()
        foreach ($result in $results) {
            $row = @{}
            foreach ($property in $Properties) {
                $key = $property.ToLowerInvariant()
                $row[$property] = if ($result.Properties.Contains($key) -and $result.Properties[$key].Count -gt 0) {
                    $result.Properties[$key][0]
                }
                else {
                    $null
                }
            }
            $rows.Add($row)
        }
    }
    finally {
        # SearchResultCollection holds unmanaged memory until disposed.
        if ($null -ne $results) { $results.Dispose() }
        if ($null -ne $searcher) { $searcher.Dispose() }
        if ($null -ne $root) { $root.Dispose() }
    }

    return $rows.ToArray()
}

function Search-Directory {
    param(
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Location,
        [Parameter(Mandatory)][string]$Filter
    )

    $searchBase = Get-SearchBase -Domain $Domain -Location $Location
    $rows = Invoke-LdapSearch -SearchRoot $searchBase -Filter $Filter -SizeLimit 50 -PageSize 50 -Properties @(
        'distinguishedName',
        'displayName',
        'cn',
        'sAMAccountName',
        'groupType'
    )

    $items = foreach ($row in $rows) {
        [pscustomobject]@{
            distinguishedName = if ($null -ne $row['distinguishedName']) { [string]$row['distinguishedName'] } else { '' }
            displayName = if ($null -ne $row['displayName']) { [string]$row['displayName'] } else { '' }
            commonName = if ($null -ne $row['cn']) { [string]$row['cn'] } else { '' }
            samAccountName = if ($null -ne $row['sAMAccountName']) { [string]$row['sAMAccountName'] } else { '' }
            groupType = if ($null -ne $row['groupType']) { [Int64]$row['groupType'] } else { $null }
        }
    }

    return @($items)
}

function Get-IpAddress {
    param([Parameter(Mandatory)][string]$ComputerName)

    $notFound = 'Could not find an IP address for this computer name.'

    # DNS is fast and still answers when ICMP is blocked by a host firewall.
    try {
        $addresses = @([System.Net.Dns]::GetHostAddresses($ComputerName) |
            Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } |
            ForEach-Object { $_.IPAddressToString })

        if ($addresses.Count -gt 0) {
            return ($addresses -join ', ')
        }
    }
    catch {
        # Fall back to ping below.
    }

    try {
        $result = Test-Connection -ComputerName $ComputerName -Count 1 -ErrorAction Stop |
            Select-Object -First 1

        if ($null -ne $result.PSObject.Properties['IPv4Address'] -and $null -ne $result.IPv4Address) {
            return [string]$result.IPv4Address
        }
        if ($null -ne $result.PSObject.Properties['Address'] -and $null -ne $result.Address) {
            return [string]$result.Address
        }
    }
    catch {
        return $notFound
    }

    return $notFound
}

function Get-CommonNameFromDistinguishedName {
    param([AllowNull()][string]$DistinguishedName)

    if ([string]::IsNullOrWhiteSpace($DistinguishedName)) {
        return ''
    }

    $match = [regex]::Match(
        $DistinguishedName,
        '^(?i:CN)=((?:\\.|[^,])*)'
    )

    if ($match.Success) {
        $commonName = $match.Groups[1].Value
        $commonName = $commonName.Replace('\,', ',')
        $commonName = $commonName.Replace('\\', '\')
        return $commonName
    }

    return $DistinguishedName
}

function Test-IsSecurityGroup {
    param([AllowNull()][object]$GroupType)

    if ($null -eq $GroupType) {
        return $false
    }

    try {
        return (([Int64]$GroupType -band 0x80000000L) -ne 0)
    }
    catch {
        return $false
    }
}

function Get-GroupTypeMap {
    <#
    Resolves groupType for many groups with one LDAP query per 100 groups per
    domain, instead of one bind and full object read per group.
    Returns a case-insensitive hashtable of DN -> groupType. Groups that
    cannot be found are left out so the caller treats them as unclassified.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$DistinguishedNames,
        [Parameter(Mandatory)][string]$Domain
    )

    $map = @{}
    $batchSize = 100
    $buckets = $DistinguishedNames | Group-Object { Get-DomainDnFromDistinguishedName $_ }

    foreach ($bucket in $buckets) {
        $names = @($bucket.Group)

        if ([string]::IsNullOrWhiteSpace($bucket.Name)) {
            continue
        }

        for ($start = 0; $start -lt $names.Count; $start += $batchSize) {
            $chunk = @($names[$start..([Math]::Min($start + $batchSize, $names.Count) - 1)])
            $clauses = foreach ($dn in $chunk) { "(distinguishedName=$(Escape-LdapValue $dn))" }
            $filter = "(&(objectClass=group)(|$($clauses -join '')))"

            try {
                $rows = Invoke-LdapSearch -SearchRoot $bucket.Name -Filter $filter -Properties @('distinguishedName', 'groupType')
                foreach ($row in $rows) {
                    if ($null -ne $row['distinguishedName']) {
                        $map[[string]$row['distinguishedName']] = $row['groupType']
                    }
                }
            }
            catch {
                # Batch failed (for example an unreachable domain): resolve this
                # chunk one group at a time, as the original version did.
                foreach ($dn in $chunk) {
                    $group = $null
                    try {
                        $group = Get-DirectoryObject -DistinguishedName $dn -Domain $Domain
                        $map[$dn] = Get-FirstAttribute -Object $group -Name 'groupType'
                    }
                    catch {
                        # Leave unresolved; reported as unclassified.
                    }
                    finally {
                        if ($group -is [System.DirectoryServices.DirectoryEntry]) { $group.Dispose() }
                    }
                }
            }
        }
    }

    return $map
}

function Get-FormattedGroupMembership {
    param(
        [Parameter(Mandatory)][object]$DirectoryObject,
        [Parameter(Mandatory)][string]$Domain
    )

    $securityGroups = New-Object System.Collections.Generic.List[string]
    $distributionGroups = New-Object System.Collections.Generic.List[string]
    $unclassifiedGroups = New-Object System.Collections.Generic.List[string]

    $memberOfValues = @(Get-Attribute -Object $DirectoryObject -Name 'memberOf' | ForEach-Object { [string]$_ })
    $groupTypes = Get-GroupTypeMap -DistinguishedNames $memberOfValues -Domain $Domain

    foreach ($distinguishedName in $memberOfValues) {
        $groupName = Get-CommonNameFromDistinguishedName -DistinguishedName $distinguishedName

        if ([string]::IsNullOrWhiteSpace($groupName)) {
            continue
        }

        $groupType = if ($groupTypes.ContainsKey($distinguishedName)) { $groupTypes[$distinguishedName] } else { $null }

        if (Test-IsSecurityGroup -GroupType $groupType) {
            $securityGroups.Add($groupName)
        }
        elseif ($null -ne $groupType) {
            $distributionGroups.Add($groupName)
        }
        else {
            $unclassifiedGroups.Add($groupName)
        }
    }

    return [pscustomobject]@{
        SecurityGroups = @($securityGroups | Sort-Object -Unique)
        DistributionGroups = @($distributionGroups | Sort-Object -Unique)
        UnclassifiedGroups = @($unclassifiedGroups | Sort-Object -Unique)
    }
}

function New-Field {
    param(
        [Parameter(Mandatory)][string]$Label,
        [AllowEmptyString()][string]$Value = '',
        [string]$Kind = 'attribute',
        [string]$GroupCategory = '',
        [AllowEmptyCollection()][object[]]$Items = @()
    )

    return [pscustomobject]@{
        label = $Label
        value = $Value
        kind = $Kind
        groupCategory = $GroupCategory
        items = @($Items)
    }
}

$CommonFieldDefinitions = @(
    @{ Label = 'Common Name'; Name = 'cn' },
    @{ Label = 'Display Name'; Name = 'displayName' },
    @{ Label = 'sAMAccountName'; Name = 'sAMAccountName' },
    @{ Label = 'User Principal Name'; Name = 'userPrincipalName' },
    @{ Label = 'Organization'; Name = 'o' },
    @{ Label = 'Base / City'; Name = 'l' },
    @{ Label = 'Telephone Number'; Name = 'telephoneNumber' },
    @{ Label = 'Description'; Name = 'description' },
    @{ Label = 'Comment'; Name = 'info' },
    @{ Label = 'Created On'; Name = 'whenCreated' },
    @{ Label = 'Last Modified'; Name = 'whenChanged' },
    @{ Label = 'Distinguished Name'; Name = 'distinguishedName' }
)

$TypeFieldDefinitions = @{
    'user' = @(
        @{ Label = 'Position Title'; Name = 'title' },
        @{ Label = 'Rank / Personal Title'; Name = 'personalTitle' },
        @{ Label = 'First Name'; Name = 'givenName' },
        @{ Label = 'Middle Initial'; Name = 'initials' },
        @{ Label = 'Last Name'; Name = 'sn' },
        @{ Label = 'PCC'; Name = 'employeeType' },
        @{ Label = 'Account Control'; Name = 'userAccountControl' },
        @{ Label = 'Account Lockout Time'; Name = 'lockoutTime' },
        @{ Label = 'Last Logon'; Name = 'lastLogon' },
        @{ Label = 'IA Training Date'; Name = 'iaTrainingDate' },
        @{ Label = 'VPN Capability'; Name = 'msNPAllowDialin' },
        @{ Label = 'Email Address'; Name = 'mail' },
        @{ Label = 'Email Alias'; Name = 'mailNickname' },
        @{ Label = 'Email Forwarding Address'; Name = 'targetAddress' },
        @{ Label = 'Exchange Server'; Name = 'msExchHomeServerName' },
        @{ Label = 'Exchange Store'; Name = 'homeMDB' },
        @{ Label = 'Profile Path'; Name = 'profilePath' },
        @{ Label = 'Proxy Addresses'; Name = 'proxyAddresses' },
        @{ Label = 'Managed Objects'; Name = 'managedObjects' },
        @{ Label = 'Organizational Box Membership'; Name = 'msExchDelegateListBL' },
        @{ Label = 'Can Send Emails To'; Name = 'authOrigBL' }
    )
    'group' = @(
        @{ Label = 'Group Type'; Name = 'groupType' },
        @{ Label = 'Email Address'; Name = 'mail' },
        @{ Label = 'Managed By'; Name = 'managedBy' },
        @{ Label = 'Members'; Name = 'member' },
        @{ Label = 'Can Receive Emails From'; Name = 'authOrig' }
    )
    'computer' = @(
        @{ Label = 'Location Information'; Name = 'location' },
        @{ Label = 'Operating System'; Name = 'operatingSystem' },
        @{ Label = 'OS Version'; Name = 'operatingSystemVersion' },
        @{ Label = 'OS Service Pack'; Name = 'operatingSystemServicePack' },
        @{ Label = 'Account Control'; Name = 'userAccountControl' },
        @{ Label = 'Account Lockout Time'; Name = 'lockoutTime' },
        @{ Label = 'Last Logon'; Name = 'lastLogon' }
    )
    'organizational' = @(
        @{ Label = 'Manager'; Name = 'manager' },
        @{ Label = 'Email Address'; Name = 'mail' },
        @{ Label = 'Email Forwarding Address'; Name = 'targetAddress' },
        @{ Label = 'Account Control'; Name = 'userAccountControl' },
        @{ Label = 'Account Lockout Time'; Name = 'lockoutTime' },
        @{ Label = 'Encryption Certificate'; Name = 'userCertificate' },
        @{ Label = 'Delegates'; Name = 'msExchDelegateListLink' },
        @{ Label = 'Public Delegates'; Name = 'publicDelegates' },
        @{ Label = 'Managed Objects'; Name = 'managedObjects' },
        @{ Label = 'Can Send Emails To'; Name = 'authOrigBL' }
    )
}

function Get-StatusBadges {
    param([Parameter(Mandatory)][object]$Object)

    $badges = New-Object System.Collections.Generic.List[object]

    $uac = ConvertTo-Int64Value (Get-FirstAttribute -Object $Object -Name 'userAccountControl')
    if ($null -ne $uac) {
        if (($uac -band 0x2) -ne 0) {
            $badges.Add([pscustomobject]@{ text = 'Disabled'; tone = 'danger' })
        }
        else {
            $badges.Add([pscustomobject]@{ text = 'Enabled'; tone = 'ok' })
        }
        if (($uac -band 0x10000) -ne 0) {
            $badges.Add([pscustomobject]@{ text = 'Password never expires'; tone = 'warn' })
        }
    }

    $lockout = ConvertTo-Int64Value (Get-FirstAttribute -Object $Object -Name 'lockoutTime')
    if ($null -ne $lockout -and $lockout -gt 0) {
        $badges.Add([pscustomobject]@{ text = 'Lockout recorded'; tone = 'warn' })
    }

    return $badges.ToArray()
}

function Get-DetailResponse {
    param(
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$DistinguishedName,
        [Parameter(Mandatory)][bool]$GetIp
    )

    $object = Get-DirectoryObject -DistinguishedName $DistinguishedName -Domain $Domain

    try {
        $fields = New-Object System.Collections.Generic.List[object]

        $displayName = Convert-AttributeValue (Get-FirstAttribute -Object $object -Name 'displayName')
        $commonName = Convert-AttributeValue (Get-FirstAttribute -Object $object -Name 'cn')
        $title = if ([string]::IsNullOrWhiteSpace($displayName)) { $commonName } else { $displayName }

        if ($Type -eq 'computer') {
            $ipValue = if ($GetIp) {
                Get-IpAddress -ComputerName $commonName
            }
            else {
                'Select "Get IP" before searching to query the IP address.'
            }
            $fields.Add((New-Field -Label 'IP Address' -Value $ipValue))
        }

        foreach ($definition in ($TypeFieldDefinitions[$Type] + $CommonFieldDefinitions)) {
            $text = @(
                foreach ($item in (Get-Attribute -Object $object -Name $definition.Name)) {
                    Format-AttributeValue -Name $definition.Name -Value $item
                }
            ) -join "`n"
            $fields.Add((New-Field -Label $definition.Label -Value $text))
        }

        $membership = Get-FormattedGroupMembership -DirectoryObject $object -Domain $Domain

        $sections = @(
            @{ Label = 'Security Groups'; Category = 'security'; Items = $membership.SecurityGroups; Empty = 'No security-group memberships found.'; Always = $true },
            @{ Label = 'Distribution Groups'; Category = 'distribution'; Items = $membership.DistributionGroups; Empty = 'No distribution-group memberships found.'; Always = $true },
            @{ Label = 'Other Group Membership'; Category = 'other'; Items = $membership.UnclassifiedGroups; Empty = ''; Always = $false }
        )

        foreach ($section in $sections) {
            $items = @($section.Items)
            if ($items.Count -gt 0) {
                $fields.Add((New-Field -Label $section.Label -Value ($items -join "`n") -Kind 'membership' -GroupCategory $section.Category -Items $items))
            }
            elseif ($section.Always) {
                $fields.Add((New-Field -Label $section.Label -Value $section.Empty -Kind 'membership' -GroupCategory $section.Category))
            }
        }

        return [pscustomobject]@{
            title = $title
            objectType = $Type
            distinguishedName = $DistinguishedName
            badges = @(Get-StatusBadges -Object $object)
            fields = $fields
        }
    }
    finally {
        if ($object -is [System.DirectoryServices.DirectoryEntry]) {
            $object.Dispose()
        }
    }
}

function Get-Query {
    param([Parameter(Mandatory)][System.Net.HttpListenerRequest]$Request)

    $query = @{}
    foreach ($part in $Request.Url.Query.TrimStart('?').Split('&')) {
        if ([string]::IsNullOrWhiteSpace($part)) {
            continue
        }
        $pair = $part.Split('=', 2)
        $name = [Uri]::UnescapeDataString($pair[0].Replace('+', ' '))
        $value = if ($pair.Count -gt 1) {
            [Uri]::UnescapeDataString($pair[1].Replace('+', ' '))
        }
        else {
            ''
        }
        $query[$name] = $value
    }
    return $query
}

function Get-QueryValue {
    param(
        [Parameter(Mandatory)][hashtable]$Query,
        [Parameter(Mandatory)][string]$Name,
        [string]$Default = '',
        [switch]$Trim
    )

    if (-not $Query.ContainsKey($Name)) {
        return $Default
    }
    $value = [string]$Query[$Name]
    if ($Trim) {
        $value = $value.Trim()
    }
    return $value
}

function Write-Response {
    param(
        [Parameter(Mandatory)][System.Net.HttpListenerResponse]$Response,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Body,
        [Parameter(Mandatory)][string]$ContentType,
        [int]$StatusCode = 200
    )

    $bytes = [Text.Encoding]::UTF8.GetBytes($Body)
    $Response.StatusCode = $StatusCode
    $Response.ContentType = $ContentType
    $Response.ContentEncoding = [Text.Encoding]::UTF8
    $Response.ContentLength64 = $bytes.Length
    $Response.Headers['Cache-Control'] = 'no-store'
    $Response.Headers['X-Content-Type-Options'] = 'nosniff'
    $Response.Headers['Referrer-Policy'] = 'no-referrer'
    $Response.Headers['X-Frame-Options'] = 'DENY'
    $Response.Headers['Content-Security-Policy'] = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.OutputStream.Close()
}

function Write-Json {
    param(
        [Parameter(Mandatory)][System.Net.HttpListenerResponse]$Response,
        [Parameter(Mandatory)][object]$Object,
        [int]$StatusCode = 200
    )

    $body = ConvertTo-Json -InputObject $Object -Depth 8 -Compress
    Write-Response -Response $Response -Body $body -ContentType 'application/json; charset=utf-8' -StatusCode $StatusCode
}

function Get-SearchFilter {
    param(
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][hashtable]$Query,
        [Parameter(Mandatory)][string]$Location
    )

    switch ($Type) {
        'user' {
            $edipi = Get-QueryValue $Query 'edipi' -Trim
            $firstName = Get-QueryValue $Query 'firstName' -Trim
            $lastName = Get-QueryValue $Query 'lastName' -Trim
            $organization = Get-QueryValue $Query 'organization' -Trim
            $rank = Get-QueryValue $Query 'rank' -Default 'ALL Ranks'
            $customBase = Get-QueryValue $Query 'customBase' -Trim

            if ([string]::IsNullOrWhiteSpace($edipi) -and
                [string]::IsNullOrWhiteSpace($firstName) -and
                [string]::IsNullOrWhiteSpace($lastName) -and
                [string]::IsNullOrWhiteSpace($organization) -and
                $rank -eq 'ALL Ranks' -and
                $location -eq 'ALL Bases') {
                throw (New-InputError 'Enter at least one user search criterion.')
            }

            if (-not [string]::IsNullOrWhiteSpace($edipi) -and ($edipi -notmatch '^\d{1,10}$')) {
                throw (New-InputError 'EDIPI / sAMAccountName input must contain only one to ten digits.')
            }

            $filters = @('(objectCategory=person)', '(objectClass=user)')
            if ($edipi) { $filters += "(sAMAccountName=$(Escape-LdapValue $edipi)*)" }
            if ($firstName) { $filters += "(givenName=$(Escape-LdapValue $firstName)*)" }
            if ($lastName) { $filters += "(sn=$(Escape-LdapValue $lastName)*)" }
            if ($organization) { $filters += "(o=*$(Escape-LdapValue $organization)*)" }
            if ($rank -ne 'ALL Ranks') {
                $rankValue = if ($rank -eq 'Administrator') { 'Resource' } else { Escape-LdapValue $rank }
                $filters += "(personalTitle=$rankValue)"
            }
            if ($Location -eq 'Custom' -and $customBase) {
                $filters += "(l=$(Escape-LdapValue $customBase))"
            }

            return "(&$($filters -join ''))"
        }
        'group' {
            $name = Get-QueryValue $Query 'name' -Trim
            if ([string]::IsNullOrWhiteSpace($name)) {
                throw (New-InputError 'Enter a group name.')
            }

            # Group type is filtered on the server so the 50-result limit is
            # spent on matching groups only.
            $typeClause = switch (Get-QueryValue $Query 'groupType') {
                'Security Group' { '(groupType:1.2.840.113556.1.4.803:=2147483648)' }
                'Distribution Group' { '(|(groupType=2)(groupType=4)(groupType=8))' }
                default { '' }
            }
            return "(&(objectClass=group)(cn=$(Escape-LdapValue $name)*)$typeClause)"
        }
        'computer' {
            $name = Get-QueryValue $Query 'name' -Trim
            if ([string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 15) {
                throw (New-InputError 'Enter a valid computer name of no more than 15 characters.')
            }
            return "(&(objectClass=computer)(cn=$(Escape-LdapValue $name)*))"
        }
        'organizational' {
            $name = Get-QueryValue $Query 'name' -Trim
            if ([string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 35) {
                throw (New-InputError 'Enter a valid organizational display name of no more than 35 characters.')
            }
            return "(&(objectCategory=person)(objectClass=user)(employeeType=G)(displayName=$(Escape-LdapValue $name)*))"
        }
    }
}

function Invoke-FidiRequest {
    param(
        [Parameter(Mandatory)][System.Net.HttpListenerRequest]$Request,
        [Parameter(Mandatory)][System.Net.HttpListenerResponse]$Response
    )

    # Loopback address plus exact Host header (defense against DNS rebinding).
    if (-not [System.Net.IPAddress]::IsLoopback($Request.RemoteEndPoint.Address) -or
        $Request.UserHostName -ne $ExpectedHost) {
        Write-Response -Response $Response -Body 'Forbidden' -ContentType 'text/plain; charset=utf-8' -StatusCode 403
        return
    }

    $path = $Request.Url.AbsolutePath

    if ($path -eq '/') {
        Write-Response -Response $Response -Body $html -ContentType 'text/html; charset=utf-8'
        return
    }

    $query = Get-Query -Request $Request

    if (-not $query.ContainsKey('token') -or $query['token'] -cne $Token) {
        Write-Json -Response $Response -Object @{ error = 'Unauthorized request.' } -StatusCode 401
        return
    }

    if ($path -eq '/api/shutdown') {
        Write-Json -Response $Response -Object @{ status = 'FIDI shutdown requested.' }
        $script:ShutdownRequested = $true
        return
    }

    if (-not $query.ContainsKey('domain') -or $Domains -notcontains $query['domain']) {
        Write-Json -Response $Response -Object @{ error = 'Invalid domain.' } -StatusCode 400
        return
    }

    if (-not $query.ContainsKey('type') -or $QueryTypes -notcontains $query['type']) {
        Write-Json -Response $Response -Object @{ error = 'Invalid query type.' } -StatusCode 400
        return
    }

    $type = $query['type']
    $domain = $query['domain']

    if ($path -eq '/api/search') {
        $location = Get-QueryValue $query 'location' -Default 'ALL Bases'
        $filter = Get-SearchFilter -Type $type -Query $query -Location $location
        $items = @(Search-Directory -Domain $domain -Location $location -Filter $filter |
            Sort-Object displayName, commonName |
            Select-Object -First 50)

        Write-Json -Response $Response -Object @{ items = $items }
        return
    }

    if ($path -eq '/api/detail') {
        $dn = Get-QueryValue $query 'dn'
        if ([string]::IsNullOrWhiteSpace($dn)) {
            throw (New-InputError 'A distinguished name is required.')
        }

        $detail = Get-DetailResponse `
            -Type $type `
            -Domain $domain `
            -DistinguishedName $dn `
            -GetIp ((Get-QueryValue $query 'getIp') -eq 'true')

        Write-Json -Response $Response -Object $detail
        return
    }

    Write-Response -Response $Response -Body 'Not found' -ContentType 'text/plain; charset=utf-8' -StatusCode 404
}

$html = @'
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>FIDI</title>
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 32 32'%3E%3Crect width='32' height='32' rx='7' fill='%231E3A8A'/%3E%3Ctext x='16' y='22' font-family='Segoe UI,Arial' font-size='18' font-weight='700' fill='white' text-anchor='middle'%3EF%3C/text%3E%3C/svg%3E">
<style>
/* ===== Design tokens ===== */
:root{
  /* Brand */
  --brand:#1E3A8A;--brand-ink:#ffffff;
  /* Actions */
  --action:#2563EB;--action-hover:#1D4ED8;--action-ink:#ffffff;
  --action-soft:#EFF6FF;--action-soft-ink:#1E3A8A;
  /* Surfaces and text */
  --bg:#F6F8FB;--surface:#FFFFFF;--surface-2:#F8FAFC;--surface-3:#F1F5F9;
  --text:#0F172A;--text-2:#334155;--muted:#5B6B82;
  --border:#E2E8F0;--border-strong:#CBD5E1;
  /* Feedback */
  --success:#15803D;--success-bg:#F0FDF4;--success-border:#BBF7D0;
  --warning:#B45309;--warning-bg:#FFFBEB;--warning-border:#FDE68A;
  --danger:#B91C1C;--danger-bg:#FEF2F2;--danger-border:#FECACA;
  --info:#1D4ED8;--info-bg:#EFF6FF;--info-border:#BFDBFE;
  /* Group categories */
  --sec-bg:#EFF6FF;--sec-border:#BFDBFE;--sec-ink:#1E40AF;
  --dist-bg:#FFFBEB;--dist-border:#FCD34D;--dist-ink:#854D0E;
  --other-bg:#F1F5F9;--other-border:#CBD5E1;--other-ink:#334155;
  /* Typography */
  --font:"Inter","Segoe UI Variable Text","Segoe UI",system-ui,-apple-system,Roboto,Arial,sans-serif;
  --mono:"Cascadia Mono",Consolas,ui-monospace,"SF Mono",monospace;
  --fs-xs:.75rem;--fs-sm:.8125rem;--fs-md:.875rem;--fs-base:.9375rem;--fs-lg:1.125rem;--fs-xl:1.375rem;--fs-2xl:1.625rem;
  /* Spacing */
  --s1:4px;--s2:8px;--s3:12px;--s4:16px;--s5:20px;--s6:24px;--s8:32px;--s10:40px;
  /* Shape */
  --r-sm:6px;--r-md:8px;--r-lg:10px;--r-pill:999px;
  --shadow-sm:0 1px 2px rgb(15 23 42 / .06);
  --shadow-md:0 1px 3px rgb(15 23 42 / .08),0 4px 12px rgb(15 23 42 / .05);
  --shadow-lg:0 12px 32px rgb(15 23 42 / .18);
  --ring:0 0 0 3px rgb(37 99 235 / .45);
  --sidebar-w:248px;--topbar-h:60px;--control-h:42px;
  color-scheme:light;
}
@media (prefers-color-scheme:dark){
  :root:not([data-theme="light"]){
    --brand:#3B5BDB;--action:#2563EB;--action-hover:#3B82F6;--action-soft:#172554;--action-soft-ink:#BFDBFE;
    --bg:#0B1120;--surface:#111827;--surface-2:#151F32;--surface-3:#1C2840;
    --text:#E5EAF2;--text-2:#C3CCDA;--muted:#94A3B8;--border:#243049;--border-strong:#33415C;
    --success:#4ADE80;--success-bg:#052E16;--success-border:#166534;
    --warning:#FBBF24;--warning-bg:#2B1D05;--warning-border:#78350F;
    --danger:#F87171;--danger-bg:#2A0E0E;--danger-border:#7F1D1D;
    --info:#93C5FD;--info-bg:#0F1C3F;--info-border:#1E3A8A;
    --sec-bg:#13234A;--sec-border:#1E3A8A;--sec-ink:#BFDBFE;
    --dist-bg:#2A1F06;--dist-border:#78560F;--dist-ink:#FDE68A;
    --other-bg:#1C2840;--other-border:#33415C;--other-ink:#CBD5E1;
    --shadow-sm:none;--shadow-md:0 1px 0 rgb(255 255 255 / .03);--shadow-lg:0 16px 40px rgb(0 0 0 / .55);
    --ring:0 0 0 3px rgb(96 165 250 / .6);
    color-scheme:dark;
  }
}
:root[data-theme="dark"]{
  --brand:#3B5BDB;--action:#2563EB;--action-hover:#3B82F6;--action-soft:#172554;--action-soft-ink:#BFDBFE;
  --bg:#0B1120;--surface:#111827;--surface-2:#151F32;--surface-3:#1C2840;
  --text:#E5EAF2;--text-2:#C3CCDA;--muted:#94A3B8;--border:#243049;--border-strong:#33415C;
  --success:#4ADE80;--success-bg:#052E16;--success-border:#166534;
  --warning:#FBBF24;--warning-bg:#2B1D05;--warning-border:#78350F;
  --danger:#F87171;--danger-bg:#2A0E0E;--danger-border:#7F1D1D;
  --info:#93C5FD;--info-bg:#0F1C3F;--info-border:#1E3A8A;
  --sec-bg:#13234A;--sec-border:#1E3A8A;--sec-ink:#BFDBFE;
  --dist-bg:#2A1F06;--dist-border:#78560F;--dist-ink:#FDE68A;
  --other-bg:#1C2840;--other-border:#33415C;--other-ink:#CBD5E1;
  --shadow-sm:none;--shadow-md:0 1px 0 rgb(255 255 255 / .03);--shadow-lg:0 16px 40px rgb(0 0 0 / .55);
  --ring:0 0 0 3px rgb(96 165 250 / .6);
  color-scheme:dark;
}

/* ===== Base ===== */
*{box-sizing:border-box}
html,body{margin:0;background:var(--bg);color:var(--text);font-family:var(--font);font-size:var(--fs-base);line-height:1.5;-webkit-font-smoothing:antialiased;text-rendering:optimizeLegibility}
h1,h2,h3{margin:0;line-height:1.25;letter-spacing:-.011em}
button,input,select{font:inherit;color:inherit}
[hidden]{display:none!important}
.sr-only{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0);white-space:nowrap}
svg.i{width:18px;height:18px;flex:none;fill:none;stroke:currentColor;stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round}
:focus{outline:none}
:focus-visible{box-shadow:var(--ring)}
.skip{position:fixed;left:var(--s3);top:-80px;z-index:100;background:var(--action);color:var(--action-ink);padding:var(--s2) var(--s4);border-radius:var(--r-md);font-weight:600;text-decoration:none}
.skip:focus{top:var(--s3)}

/* ===== Buttons ===== */
.btn{display:inline-flex;align-items:center;justify-content:center;gap:var(--s2);min-height:var(--control-h);padding:0 var(--s4);border-radius:var(--r-md);border:1px solid var(--border-strong);background:var(--surface);color:var(--text);font-size:var(--fs-md);font-weight:600;cursor:pointer;white-space:nowrap;transition:background-color .15s,border-color .15s,color .15s}
.btn:hover{background:var(--surface-3)}
.btn:disabled{opacity:.6;cursor:not-allowed}
.btn.primary{background:var(--action);border-color:var(--action);color:var(--action-ink)}
.btn.primary:hover{background:var(--action-hover);border-color:var(--action-hover)}
.btn.ghost{border-color:transparent;background:transparent;color:var(--text-2)}
.btn.ghost:hover{background:var(--surface-3);color:var(--text)}
.btn.danger{background:var(--danger);border-color:var(--danger);color:#fff}
.btn.danger:hover{filter:brightness(.92)}
.btn.danger-outline{color:var(--danger);border-color:var(--danger-border);background:var(--surface)}
.btn.danger-outline:hover{background:var(--danger-bg)}
.btn.icon{width:var(--control-h);padding:0}
.btn.sm{min-height:36px;padding:0 var(--s3);font-size:var(--fs-sm)}
.btn.block{width:100%}
.btn .spinner{width:16px;height:16px;border-radius:50%;border:2px solid currentColor;border-right-color:transparent;animation:spin .7s linear infinite}
@keyframes spin{to{transform:rotate(360deg)}}

/* ===== App shell ===== */
.shell{display:grid;grid-template-columns:var(--sidebar-w) minmax(0,1fr);min-height:100vh}
.sidebar{position:sticky;top:0;height:100vh;display:flex;flex-direction:column;background:var(--surface);border-right:1px solid var(--border);z-index:40}
.brand{display:flex;align-items:center;gap:var(--s3);height:var(--topbar-h);padding:0 var(--s5);border-bottom:1px solid var(--border)}
.brand-mark{width:32px;height:32px;border-radius:var(--r-md);background:var(--brand);color:var(--brand-ink);display:grid;place-items:center;font-weight:800;font-size:var(--fs-md)}
.brand-name{font-weight:700;font-size:var(--fs-base);letter-spacing:-.01em}
.brand-sub{font-size:var(--fs-xs);color:var(--muted)}
.nav{flex:1;overflow:auto;padding:var(--s4) var(--s3)}
.nav-label{padding:var(--s2) var(--s3);font-size:var(--fs-xs);font-weight:600;color:var(--muted);text-transform:uppercase;letter-spacing:.06em}
.nav-item{position:relative;display:flex;align-items:center;gap:var(--s3);width:100%;min-height:42px;padding:0 var(--s3);margin-bottom:2px;border:0;border-radius:var(--r-md);background:transparent;color:var(--text-2);font-size:var(--fs-md);font-weight:550;text-align:left;cursor:pointer}
.nav-item:hover{background:var(--surface-3);color:var(--text)}
.nav-item[aria-current="page"]{background:var(--action-soft);color:var(--action-soft-ink);font-weight:650}
.nav-item[aria-current="page"]::before{content:"";position:absolute;left:-12px;top:8px;bottom:8px;width:3px;border-radius:0 3px 3px 0;background:var(--action)}
.nav-sep{height:1px;background:var(--border);margin:var(--s3) var(--s3)}
.sidebar-foot{padding:var(--s4);border-top:1px solid var(--border);display:grid;gap:var(--s3)}
.identity{display:flex;align-items:center;gap:var(--s3);min-width:0}
.avatar{width:34px;height:34px;flex:none;border-radius:50%;background:var(--surface-3);color:var(--text-2);display:grid;place-items:center;font-size:var(--fs-xs);font-weight:700;border:1px solid var(--border)}
.identity .k{font-size:var(--fs-xs);color:var(--muted)}
.identity .v{font-size:var(--fs-sm);font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.server{display:flex;align-items:center;gap:var(--s2);font-size:var(--fs-xs);color:var(--muted)}
.server .dot{width:8px;height:8px;border-radius:50%;background:var(--success)}
.server.off .dot{background:var(--danger)}

.main-col{min-width:0;display:flex;flex-direction:column}
.topbar{position:sticky;top:0;z-index:30;display:flex;align-items:center;gap:var(--s3);height:var(--topbar-h);padding:0 var(--s6);background:var(--surface);border-bottom:1px solid var(--border)}
.menu-btn{display:none}
.crumbs ol{display:flex;align-items:center;gap:var(--s2);list-style:none;margin:0;padding:0;font-size:var(--fs-md);color:var(--muted);min-width:0}
.crumbs li{display:flex;align-items:center;gap:var(--s2);min-width:0}
.crumbs li+li::before{content:"/";color:var(--border-strong)}
.crumbs button{border:0;background:none;padding:2px 4px;border-radius:var(--r-sm);color:var(--muted);cursor:pointer;font-size:var(--fs-md)}
.crumbs button:hover{color:var(--text);text-decoration:underline}
.crumbs [aria-current="page"]{color:var(--text);font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;max-width:40vw}
.top-actions{margin-left:auto;display:flex;align-items:center;gap:var(--s1)}
.content{width:100%;max-width:1280px;margin:0 auto;padding:var(--s6) var(--s6) var(--s10)}
.scrim{display:none}

/* ===== Page header ===== */
.page-head{display:flex;justify-content:space-between;align-items:flex-end;gap:var(--s4);flex-wrap:wrap;margin-bottom:var(--s5)}
.page-head h1{font-size:var(--fs-2xl);font-weight:700}
.page-head p{margin:var(--s1) 0 0;color:var(--muted);font-size:var(--fs-md);max-width:65ch}

/* ===== Card ===== */
.card{background:var(--surface);border:1px solid var(--border);border-radius:var(--r-lg);box-shadow:var(--shadow-sm)}
.card+.card,.card+.alert,.alert+.card{margin-top:var(--s4)}
.card-head{display:flex;align-items:center;gap:var(--s3);flex-wrap:wrap;padding:var(--s4) var(--s5);border-bottom:1px solid var(--border)}
.card-head h2{font-size:var(--fs-base);font-weight:650}
.card-body{padding:var(--s5)}
.card-foot{display:flex;align-items:center;justify-content:space-between;gap:var(--s3);flex-wrap:wrap;padding:var(--s3) var(--s5);border-top:1px solid var(--border);background:var(--surface-2);border-radius:0 0 var(--r-lg) var(--r-lg)}
.hint{font-size:var(--fs-sm);color:var(--muted)}
.foot-actions{display:flex;gap:var(--s2);margin-left:auto}

/* ===== Form ===== */
.form-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:var(--s4)}
.field{display:flex;flex-direction:column;gap:6px;min-width:0}
.field label{font-size:var(--fs-sm);font-weight:600;color:var(--text-2)}
.field .help{font-size:var(--fs-xs);color:var(--muted)}
.input,.select{width:100%;min-height:var(--control-h);padding:0 var(--s3);border:1px solid var(--border-strong);border-radius:var(--r-md);background:var(--surface);color:var(--text);font-size:var(--fs-md);transition:border-color .15s,box-shadow .15s}
.select{padding-right:var(--s2)}
.input::placeholder{color:var(--muted)}
.input:hover,.select:hover{border-color:var(--muted)}
.input:focus,.select:focus{border-color:var(--action);box-shadow:var(--ring)}
.input[aria-invalid="true"]{border-color:var(--danger)}
.field-error{display:flex;gap:6px;align-items:center;font-size:var(--fs-xs);color:var(--danger);font-weight:600}
.form-sep{grid-column:1/-1;height:1px;background:var(--border);margin:var(--s1) 0}
.input-icon{position:relative}
.input-icon svg{position:absolute;left:10px;top:50%;transform:translateY(-50%);color:var(--muted);width:16px;height:16px;pointer-events:none}
.input-icon .input{padding-left:34px}
.switch{display:inline-flex;align-items:center;gap:var(--s2);min-height:var(--control-h);font-size:var(--fs-sm);font-weight:550;color:var(--text-2);cursor:pointer;user-select:none}
.switch input{appearance:none;flex:none;width:36px;height:20px;margin:0;border-radius:var(--r-pill);background:var(--border-strong);position:relative;cursor:pointer;transition:background .15s}
.switch input::after{content:"";position:absolute;top:2px;left:2px;width:16px;height:16px;border-radius:50%;background:#fff;box-shadow:0 1px 2px rgb(0 0 0 / .25);transition:transform .15s}
.switch input:checked{background:var(--action)}
.switch input:checked::after{transform:translateX(16px)}

/* ===== Alerts ===== */
.alert{display:flex;gap:var(--s3);align-items:flex-start;padding:var(--s3) var(--s4);border-radius:var(--r-md);border:1px solid var(--info-border);background:var(--info-bg);color:var(--text);font-size:var(--fs-md);margin-top:var(--s4)}
.alert svg{color:var(--info);margin-top:2px}
.alert .a-title{font-weight:650}
.alert.error{border-color:var(--danger-border);background:var(--danger-bg)}
.alert.error svg,.alert.error .a-title{color:var(--danger)}
.alert.loading svg{display:none}
.alert .spinner{width:16px;height:16px;margin-top:3px;flex:none;border-radius:50%;border:2px solid var(--info);border-right-color:transparent;animation:spin .7s linear infinite}

/* ===== Badges ===== */
.badge{display:inline-flex;align-items:center;gap:5px;height:24px;padding:0 var(--s2);border-radius:var(--r-sm);border:1px solid var(--border);background:var(--surface-3);color:var(--text-2);font-size:var(--fs-xs);font-weight:600;white-space:nowrap}
.badge svg{width:13px;height:13px;stroke-width:2.4}
.badge.ok{background:var(--success-bg);border-color:var(--success-border);color:var(--success)}
.badge.warn{background:var(--warning-bg);border-color:var(--warning-border);color:var(--warning)}
.badge.danger{background:var(--danger-bg);border-color:var(--danger-border);color:var(--danger)}
.badge.info{background:var(--info-bg);border-color:var(--info-border);color:var(--info)}
.count{display:inline-grid;place-items:center;min-width:22px;height:20px;padding:0 6px;border-radius:var(--r-pill);background:var(--surface-3);color:var(--text-2);font-size:var(--fs-xs);font-weight:650}

/* ===== Table ===== */
.table-wrap{overflow:auto;max-height:min(60vh,560px)}
.table{width:100%;border-collapse:separate;border-spacing:0;font-size:var(--fs-md)}
.table th{position:sticky;top:0;z-index:1;background:var(--surface-2);text-align:left;font-size:var(--fs-xs);font-weight:650;color:var(--muted);text-transform:uppercase;letter-spacing:.05em;padding:0 var(--s5);height:40px;border-bottom:1px solid var(--border)}
.table th button{display:inline-flex;align-items:center;gap:4px;border:0;background:none;padding:4px 0;font:inherit;color:inherit;text-transform:inherit;letter-spacing:inherit;cursor:pointer}
.table th button:hover{color:var(--text)}
.table th .arrow{opacity:.35}
.table th[aria-sort] .arrow{opacity:1;color:var(--action)}
.table td{padding:var(--s3) var(--s5);border-bottom:1px solid var(--border);vertical-align:middle}
.table tbody tr:last-child td{border-bottom:0}
.table tbody tr{cursor:pointer;transition:background-color .1s}
.table tbody tr:hover{background:var(--surface-2)}
.table tbody tr.selected{background:var(--action-soft)}
.row-link{border:0;background:none;padding:0;font:inherit;font-weight:600;color:var(--text);text-align:left;cursor:pointer;border-radius:var(--r-sm)}
.row-link:hover{color:var(--action);text-decoration:underline}
.mono{font-family:var(--mono);font-size:var(--fs-sm);color:var(--text-2)}
.cell-muted{color:var(--muted);font-size:var(--fs-sm)}
.chev{color:var(--muted);width:16px;height:16px}
.result-filter{margin-left:auto;flex:0 1 280px;min-width:200px}
.td-end{width:40px;text-align:right}

/* ===== Detail ===== */
.back{margin-bottom:var(--s3);margin-left:calc(var(--s3) * -1)}
.compare{display:flex;align-items:center;justify-content:space-between;gap:var(--s3);flex-wrap:wrap;padding:var(--s3) var(--s4);margin-bottom:var(--s4);border:1px solid var(--info-border);background:var(--info-bg);border-radius:var(--r-md);font-size:var(--fs-md)}
.compare .c-text{display:flex;align-items:center;gap:var(--s2)}
.compare svg{color:var(--info)}
.d-head{padding:var(--s5)}
.d-badges{display:flex;flex-wrap:wrap;gap:6px;margin-bottom:var(--s3)}
.d-title-row{display:flex;justify-content:space-between;align-items:flex-start;gap:var(--s4);flex-wrap:wrap}
.d-title-row h1{font-size:var(--fs-xl);font-weight:700;word-break:break-word}
.d-actions{display:flex;gap:var(--s2);flex-wrap:wrap}
.dn{display:flex;align-items:center;gap:var(--s1);margin-top:var(--s2);font-family:var(--mono);font-size:var(--fs-sm);color:var(--muted);word-break:break-all}
.tabs{display:flex;gap:var(--s1);padding:0 var(--s5);border-top:1px solid var(--border);overflow-x:auto}
.tab{display:inline-flex;align-items:center;gap:var(--s2);min-height:46px;padding:0 var(--s3);border:0;border-bottom:2px solid transparent;margin-bottom:-1px;background:none;color:var(--muted);font-size:var(--fs-md);font-weight:600;cursor:pointer;white-space:nowrap}
.tab:hover{color:var(--text)}
.tab[aria-selected="true"]{color:var(--action-soft-ink);border-bottom-color:var(--action)}
[data-theme="dark"] .tab[aria-selected="true"]{color:var(--text)}
.toolbar{display:flex;align-items:center;gap:var(--s3);flex-wrap:wrap;padding:var(--s3) var(--s5);border-bottom:1px solid var(--border);background:var(--surface-2)}
.toolbar .input-icon{flex:1;min-width:200px;max-width:360px}
.toolbar .meta{margin-left:auto;font-size:var(--fs-sm);color:var(--muted)}
.attrs{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));margin:0}
.attr{display:grid;gap:2px;align-content:start;padding:var(--s3) var(--s5);border-bottom:1px solid var(--border);min-width:0}
.attr dt{display:flex;align-items:center;justify-content:space-between;gap:var(--s2);font-size:var(--fs-xs);font-weight:600;color:var(--muted);text-transform:uppercase;letter-spacing:.04em}
.attr dd{margin:0;min-width:0}
.value{margin:0;white-space:pre-wrap;word-break:break-word;font-family:var(--mono);font-size:var(--fs-sm);line-height:1.55;max-height:220px;overflow:auto;color:var(--text)}
.value.none{font-family:var(--font);color:var(--muted);font-style:italic}
.icon-btn{display:inline-grid;place-items:center;width:32px;height:32px;border:1px solid transparent;border-radius:var(--r-sm);background:transparent;color:var(--muted);cursor:pointer;flex:none}
.icon-btn:hover{background:var(--surface-3);color:var(--text);border-color:var(--border)}
.icon-btn svg{width:16px;height:16px}
mark{background:#FDE68A;color:#111827;border-radius:2px;padding:0 1px}
.groups{display:grid;gap:var(--s4);padding:var(--s5)}
.group{border:1px solid var(--border);border-radius:var(--r-md);overflow:hidden}
.group-head{display:flex;align-items:center;gap:var(--s3);flex-wrap:wrap;padding:var(--s3) var(--s4);background:var(--surface-2);border-bottom:1px solid var(--border)}
.group-head h2{display:flex;align-items:center;gap:var(--s2);font-size:var(--fs-md);font-weight:650}
.swatch{width:10px;height:10px;border-radius:3px;border:1px solid var(--sec-border);background:var(--sec-bg)}
.swatch.distribution{border-color:var(--dist-border);background:var(--dist-bg)}
.swatch.other{border-color:var(--other-border);background:var(--other-bg)}
.group-tools{display:flex;align-items:center;gap:var(--s2);margin-left:auto;flex-wrap:wrap}
.group-tools .input{min-height:34px;width:200px;font-size:var(--fs-sm)}
.chips{display:flex;flex-wrap:wrap;gap:6px;padding:var(--s4);max-height:280px;overflow:auto}
.chip{display:inline-flex;align-items:center;gap:5px;min-height:32px;padding:0 var(--s3);border-radius:var(--r-sm);border:1px solid var(--sec-border);background:var(--sec-bg);color:var(--sec-ink);font-size:var(--fs-sm);font-weight:500;cursor:pointer}
.chip:hover{filter:brightness(.97)}
.chip.distribution{border-color:var(--dist-border);background:var(--dist-bg);color:var(--dist-ink)}
.chip.other{border-color:var(--other-border);background:var(--other-bg);color:var(--other-ink)}
.chip.added{border-color:var(--success-border);background:var(--success-bg);color:var(--success)}
.chip.missing{border-color:var(--danger-border);background:var(--danger-bg);color:var(--danger);text-decoration:line-through}
.chip .mark{font-weight:800;text-decoration:none;display:inline-block}
.legend{display:flex;gap:var(--s4);flex-wrap:wrap;padding:0 var(--s4) var(--s3);font-size:var(--fs-xs);color:var(--muted)}
.empty-note{color:var(--muted);font-size:var(--fs-md);font-style:italic}
.empty{padding:var(--s10) var(--s5);text-align:center;color:var(--muted)}
.empty h3{color:var(--text);font-size:var(--fs-base);margin-bottom:var(--s1)}
.empty p{margin:0;font-size:var(--fs-md)}

/* ===== Skeleton ===== */
.sk{border-radius:var(--r-sm);background:var(--surface-3);position:relative;overflow:hidden}
.sk::after{content:"";position:absolute;inset:0;transform:translateX(-100%);background:linear-gradient(90deg,transparent,rgb(255 255 255 / .35),transparent);animation:shimmer 1.3s infinite}
[data-theme="dark"] .sk::after{background:linear-gradient(90deg,transparent,rgb(255 255 255 / .05),transparent)}
@keyframes shimmer{to{transform:translateX(100%)}}

/* ===== Toast ===== */
.toasts{position:fixed;right:var(--s5);bottom:var(--s5);z-index:90;display:grid;gap:var(--s2);pointer-events:none}
.toast{display:flex;align-items:center;gap:var(--s2);max-width:min(92vw,420px);padding:var(--s3) var(--s4);border-radius:var(--r-md);background:var(--text);color:var(--surface);font-size:var(--fs-md);box-shadow:var(--shadow-lg);animation:toast .18s ease-out}
.toast svg{color:#4ADE80}
@keyframes toast{from{opacity:0;transform:translateY(6px)}}

/* ===== Dialog ===== */
dialog{width:min(92vw,480px);padding:0;border:1px solid var(--border);border-radius:var(--r-lg);background:var(--surface);color:var(--text);box-shadow:var(--shadow-lg)}
dialog[open]{animation:dlg .16s ease-out}
@keyframes dlg{from{opacity:0;transform:translateY(8px) scale(.98)}}
dialog::backdrop{background:rgb(15 23 42 / .5)}
.dlg-body{padding:var(--s6)}
.dlg-body h2{font-size:var(--fs-lg);margin-bottom:var(--s2)}
.dlg-body p{margin:0 0 var(--s2);color:var(--text-2);font-size:var(--fs-md)}
.dlg-foot{display:flex;justify-content:flex-end;gap:var(--s2);padding:var(--s4) var(--s6);border-top:1px solid var(--border);background:var(--surface-2);border-radius:0 0 var(--r-lg) var(--r-lg)}
.kbd-list{display:grid;grid-template-columns:auto 1fr;gap:var(--s2) var(--s4);margin-top:var(--s4);font-size:var(--fs-md);color:var(--text-2)}
kbd{font-family:var(--mono);font-size:var(--fs-xs);padding:2px 6px;border:1px solid var(--border-strong);border-bottom-width:2px;border-radius:4px;background:var(--surface-2);color:var(--text-2);white-space:nowrap}

.stopped{position:fixed;inset:0;z-index:95;display:grid;place-items:center;padding:var(--s6);background:var(--bg);text-align:center}
.stopped h1{font-size:var(--fs-xl);margin-bottom:var(--s2)}
.stopped p{margin:0;color:var(--muted)}

/* ===== Responsive ===== */
@media (max-width:1024px){
  .shell{grid-template-columns:1fr}
  .sidebar{position:fixed;left:0;top:0;bottom:0;width:min(86vw,var(--sidebar-w));transform:translateX(-102%);transition:transform .2s ease;box-shadow:var(--shadow-lg)}
  .shell.nav-open .sidebar{transform:none}
  .shell.nav-open .scrim{display:block;position:fixed;inset:0;z-index:35;background:rgb(15 23 42 / .45)}
  .menu-btn{display:inline-flex}
  .topbar{padding:0 var(--s4)}
  .content{padding:var(--s5) var(--s4) var(--s8)}
}
@media (max-width:640px){
  .page-head h1{font-size:var(--fs-xl)}
  .card-body,.d-head{padding:var(--s4)}
  .card-foot{padding:var(--s3) var(--s4)}
  .foot-actions{width:100%}
  .foot-actions .btn{flex:1}
  .crumbs .c-root{display:none}
  .crumbs li+li::before{content:none}
  .crumbs .c-type+li::before{content:"/"}
  /* Table rows become cards */
  .result-filter{flex:1 1 100%;margin-left:0}
  .table-wrap{max-height:none}
  .table thead{display:none}
  .table,.table tbody,.table tr,.table td{display:block;width:100%}
  .table tr{padding:var(--s3) var(--s4);border-bottom:1px solid var(--border)}
  .table td{padding:2px 0;border:0}
  .table td[data-label]:not(:first-child)::before{content:attr(data-label) ": ";color:var(--muted);font-size:var(--fs-xs);font-weight:600}
  .td-end{display:none!important}
  .attrs{grid-template-columns:1fr}
  .attr{padding:var(--s3) var(--s4)}
  .toolbar{padding:var(--s3) var(--s4)}
  .toolbar .meta{margin-left:0}
  .tabs{padding:0 var(--s2)}
  .groups{padding:var(--s4)}
  .group-tools .input{width:100%}
  .d-actions{width:100%}
  .d-actions .btn{flex:1}
  .toasts{left:var(--s4);right:var(--s4)}
}
@media (prefers-reduced-motion:reduce){
  *,*::before,*::after{animation-duration:.01ms!important;animation-iteration-count:1!important;transition-duration:.01ms!important;scroll-behavior:auto!important}
}
</style>
</head>
<body>
<a class="skip" href="#main">Skip to main content</a>

<svg width="0" height="0" style="position:absolute" aria-hidden="true">
  <symbol id="i-user" viewBox="0 0 24 24"><circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/></symbol>
  <symbol id="i-group" viewBox="0 0 24 24"><circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0"/><path d="M16 4.5a3.5 3.5 0 0 1 0 7M18 14a6.5 6.5 0 0 1 3.5 6"/></symbol>
  <symbol id="i-computer" viewBox="0 0 24 24"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/></symbol>
  <symbol id="i-org" viewBox="0 0 24 24"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 7 9 6 9-6"/></symbol>
  <symbol id="i-search" viewBox="0 0 24 24"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></symbol>
  <symbol id="i-copy" viewBox="0 0 24 24"><rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/></symbol>
  <symbol id="i-sun" viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></symbol>
  <symbol id="i-moon" viewBox="0 0 24 24"><path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/></symbol>
  <symbol id="i-auto" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M12 3a9 9 0 0 1 0 18z" fill="currentColor"/></symbol>
  <symbol id="i-help" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M9.5 9a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .9-1 1.6v.6M12 17h.01"/></symbol>
  <symbol id="i-info" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></symbol>
  <symbol id="i-alert" viewBox="0 0 24 24"><path d="M12 3 2 20h20z"/><path d="M12 10v4M12 17h.01"/></symbol>
  <symbol id="i-check" viewBox="0 0 24 24"><path d="m5 12 5 5 9-10"/></symbol>
  <symbol id="i-x" viewBox="0 0 24 24"><path d="M6 6l12 12M18 6 6 18"/></symbol>
  <symbol id="i-power" viewBox="0 0 24 24"><path d="M12 3v9"/><path d="M6.3 7.5a8 8 0 1 0 11.4 0"/></symbol>
  <symbol id="i-compare" viewBox="0 0 24 24"><path d="M8 3v18M16 3v18M3 8h5M16 16h5"/></symbol>
  <symbol id="i-menu" viewBox="0 0 24 24"><path d="M4 6h16M4 12h16M4 18h16"/></symbol>
  <symbol id="i-left" viewBox="0 0 24 24"><path d="m15 18-6-6 6-6"/></symbol>
  <symbol id="i-right" viewBox="0 0 24 24"><path d="m9 18 6-6-6-6"/></symbol>
  <symbol id="i-sort" viewBox="0 0 24 24"><path d="m8 9 4-4 4 4M16 15l-4 4-4-4"/></symbol>
  <symbol id="i-up" viewBox="0 0 24 24"><path d="m6 15 6-6 6 6"/></symbol>
  <symbol id="i-down" viewBox="0 0 24 24"><path d="m6 9 6 6 6-6"/></symbol>
</svg>

<div id="shell" class="shell">
  <aside id="sidebar" class="sidebar" aria-label="Primary">
    <div class="brand">
      <div class="brand-mark" aria-hidden="true">F</div>
      <div><div class="brand-name">FIDI</div><div class="brand-sub">Directory lookup</div></div>
    </div>
    <nav class="nav" aria-label="Directory">
      <div class="nav-label" id="navDirLabel">Directory</div>
      <button class="nav-item" type="button" data-type="user" aria-current="page"><svg class="i"><use href="#i-user"/></svg>Users</button>
      <button class="nav-item" type="button" data-type="group"><svg class="i"><use href="#i-group"/></svg>Groups</button>
      <button class="nav-item" type="button" data-type="computer"><svg class="i"><use href="#i-computer"/></svg>Computers</button>
      <button class="nav-item" type="button" data-type="organizational"><svg class="i"><use href="#i-org"/></svg>Organizational boxes</button>
      <div class="nav-sep"></div>
      <button class="nav-item" type="button" id="about"><svg class="i"><use href="#i-help"/></svg>Help &amp; shortcuts</button>
    </nav>
    <div class="sidebar-foot">
      <div class="identity" title="FIDI queries Active Directory with this Windows account's permissions">
        <div class="avatar" aria-hidden="true" id="avatar"></div>
        <div style="min-width:0"><div class="k">Running as</div><div class="v" id="runAs">__RUNAS__</div></div>
      </div>
      <div id="serverState" class="server" role="status"><span class="dot" aria-hidden="true"></span><span id="serverText">Local server running on 127.0.0.1</span></div>
      <button id="stopServer" class="btn danger-outline block" type="button"><svg class="i"><use href="#i-power"/></svg>Stop server</button>
    </div>
  </aside>
  <div class="scrim" id="scrim"></div>

  <div class="main-col">
    <header class="topbar">
      <button id="menuBtn" class="btn ghost icon menu-btn" type="button" aria-controls="sidebar" aria-expanded="false" aria-label="Open navigation"><svg class="i"><use href="#i-menu"/></svg></button>
      <nav class="crumbs" aria-label="Breadcrumb">
        <ol>
          <li class="c-root">Directory</li>
          <li class="c-type"><button id="crumbType" type="button">Users</button></li>
          <li id="crumbDetail" hidden><span aria-current="page" id="crumbDetailText"></span></li>
        </ol>
      </nav>
      <div class="top-actions">
        <button id="theme" class="btn ghost icon" type="button" aria-label="Theme"><svg class="i"><use href="#i-auto"/></svg></button>
      </div>
    </header>

    <main id="main" class="content" tabindex="-1">
      <!-- Search view -->
      <section id="searchView" aria-labelledby="pageTitle">
        <div class="page-head">
          <div><h1 id="pageTitle">Users</h1><p id="pageDesc"></p></div>
        </div>

        <form id="queryForm" class="card" autocomplete="off" novalidate>
          <div class="card-body">
            <div class="form-grid" id="userFields">
              <div class="field"><label for="edipi">EDIPI / sAMAccountName</label><input class="input" id="edipi" maxlength="10" inputmode="numeric" aria-describedby="edipiHelp edipiErr"><span class="help" id="edipiHelp">Up to 10 digits. Matches the start of the value.</span><span class="field-error" id="edipiErr" hidden></span></div>
              <div class="field"><label for="firstName">First name</label><input class="input" id="firstName" autocapitalize="characters"></div>
              <div class="field"><label for="lastName">Last name</label><input class="input" id="lastName" autocapitalize="characters"></div>
              <div class="field"><label for="organization">Organization</label><input class="input" id="organization" aria-describedby="orgHelp"><span class="help" id="orgHelp">Matches anywhere in the value.</span></div>
              <div class="field"><label for="rank">Rank</label><select class="select" id="rank"></select></div>
            </div>
            <div class="form-grid" id="nameFields" hidden>
              <div class="field"><label id="nameLabel" for="name">Name</label><input class="input" id="name" aria-describedby="nameHelp nameErr"><span class="help" id="nameHelp">Matches the start of the name.</span><span class="field-error" id="nameErr" hidden></span></div>
            </div>
            <div class="form-grid" style="margin-top:var(--s4)">
              <div class="form-sep"></div>
              <div class="field"><label for="location">Location</label><select class="select" id="location"></select></div>
              <div class="field"><label for="domain">Domain</label><select class="select" id="domain"></select></div>
              <div class="field" id="customBaseField" hidden><label for="customBase">Custom base</label><input class="input" id="customBase" aria-describedby="cbHelp"><span class="help" id="cbHelp">Exact match on the city / base (l) attribute.</span></div>
              <div class="field" id="groupTypeField" hidden><label for="groupType">Group type</label><select class="select" id="groupType"><option>ALL Groups</option><option>Security Group</option><option>Distribution Group</option></select></div>
              <div class="field" id="ipField" hidden><label for="getIp">IP lookup</label><select class="select" id="getIp" aria-describedby="ipHelp"><option value="false">Do Not Get IP</option><option value="true">Get IP</option></select><span class="help" id="ipHelp">Resolves the IP when you open a computer.</span></div>
            </div>
          </div>
          <div class="card-foot">
            <span class="hint">Press <kbd>Enter</kbd> to search. Up to 50 results are returned.</span>
            <div class="foot-actions">
              <button id="clear" class="btn" type="button">Clear</button>
              <button id="search" class="btn primary" type="submit"><svg class="i"><use href="#i-search"/></svg><span>Search</span></button>
            </div>
          </div>
        </form>

        <div id="alert" class="alert" role="status" aria-live="polite" hidden></div>

        <section id="results" class="card" aria-labelledby="resultsTitle" hidden>
          <div class="card-head">
            <h2 id="resultsTitle">Results</h2><span id="resultCount" class="count"></span>
            <div class="input-icon result-filter"><svg class="i"><use href="#i-search"/></svg><input class="input" id="resultFilter" placeholder="Filter results" aria-label="Filter results"></div>
          </div>
          <div class="table-wrap">
            <table class="table" aria-labelledby="resultsTitle">
              <thead><tr>
                <th scope="col" data-sort="name"><button type="button">Name <svg class="i arrow"><use href="#i-sort"/></svg></button></th>
                <th scope="col" data-sort="account"><button type="button">Account <svg class="i arrow"><use href="#i-sort"/></svg></button></th>
                <th scope="col" data-sort="where"><button type="button" id="whereHead">Organizational unit <svg class="i arrow"><use href="#i-sort"/></svg></button></th>
                <th scope="col" class="td-end"><span class="sr-only">Open</span></th>
              </tr></thead>
              <tbody id="resultBody"></tbody>
            </table>
            <div id="resultEmpty" class="empty" hidden><h3>No results match this filter</h3><p>Clear the filter to see all results.</p></div>
          </div>
        </section>
      </section>

      <!-- Detail view -->
      <section id="detailView" aria-labelledby="detailTitle" hidden>
        <button id="back" class="btn ghost sm back" type="button"><svg class="i"><use href="#i-left"/></svg>Back to results</button>

        <div id="compareBanner" class="compare" hidden>
          <span class="c-text"><svg class="i"><use href="#i-compare"/></svg><span id="compareText"></span></span>
          <button id="clearComparison" class="btn sm" type="button">Clear comparison</button>
        </div>

        <div id="detailLoading" class="card" aria-hidden="true" hidden>
          <div class="d-head">
            <div class="sk" style="width:180px;height:22px"></div>
            <div class="sk" style="width:55%;height:28px;margin-top:14px"></div>
            <div class="sk" style="width:75%;height:14px;margin-top:12px"></div>
          </div>
          <div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:12px;padding:20px;border-top:1px solid var(--border)">
            <div class="sk" style="height:52px"></div><div class="sk" style="height:52px"></div><div class="sk" style="height:52px"></div><div class="sk" style="height:52px"></div><div class="sk" style="height:52px"></div><div class="sk" style="height:52px"></div>
          </div>
        </div>

        <article id="detailCard" class="card" hidden>
          <div class="d-head">
            <div class="d-badges" id="detailBadges"></div>
            <div class="d-title-row">
              <h1 id="detailTitle" tabindex="-1"></h1>
              <div class="d-actions">
                <button id="setComparison" class="btn sm" type="button"><svg class="i"><use href="#i-compare"/></svg>Set as comparison baseline</button>
                <button id="copyAll" class="btn sm" type="button"><svg class="i"><use href="#i-copy"/></svg>Copy all details</button>
              </div>
            </div>
            <div class="dn"><span id="detailDn"></span><button id="copyDn" class="icon-btn" type="button" aria-label="Copy distinguished name" title="Copy distinguished name"><svg class="i"><use href="#i-copy"/></svg></button></div>
          </div>
          <div class="tabs" role="tablist" aria-label="Detail sections">
            <button class="tab" role="tab" id="tabAttrs" aria-controls="panelAttrs" aria-selected="true" type="button">Attributes <span class="count" id="attrCount"></span></button>
            <button class="tab" role="tab" id="tabGroups" aria-controls="panelGroups" aria-selected="false" tabindex="-1" type="button">Group membership <span class="count" id="groupCount"></span></button>
          </div>
          <div id="panelAttrs" role="tabpanel" aria-labelledby="tabAttrs">
            <div class="toolbar">
              <div class="input-icon"><svg class="i"><use href="#i-search"/></svg><input class="input" id="fieldFilter" placeholder="Filter attributes and values" aria-label="Filter attributes and values"></div>
              <label class="switch"><input id="hideEmpty" type="checkbox">Hide empty attributes</label>
              <span id="fieldMeta" class="meta" aria-live="polite"></span>
            </div>
            <dl id="attrGrid" class="attrs"></dl>
            <div id="attrEmpty" class="empty" hidden><h3>No attributes match</h3><p>Change the filter or show empty attributes.</p></div>
          </div>
          <div id="panelGroups" role="tabpanel" aria-labelledby="tabGroups" hidden>
            <div id="groupGrid" class="groups"></div>
          </div>
        </article>

        <div id="detailAlert" class="alert error" role="alert" hidden></div>
      </section>
    </main>
  </div>
</div>

<div id="toasts" class="toasts" role="status" aria-live="polite"></div>

<dialog id="aboutDialog" aria-labelledby="aboutTitle">
  <div class="dlg-body">
    <h2 id="aboutTitle">Fast Information Doodad Interface (FIDI)</h2>
    <p>Modern Browser Edition. Uses the current Windows user context and listens only on localhost.</p>
    <p>FIDI is read-only: it looks up users, groups, computers and organizational boxes and never changes the directory.</p>
    <div class="kbd-list">
      <kbd>/</kbd><span>Focus the first search field</span>
      <kbd>Enter</kbd><span>Run the search</span>
      <kbd>&uarr; &darr;</kbd><span>Move through results</span>
      <kbd>Esc</kbd><span>Clear a filter, close a dialog or the menu</span>
    </div>
  </div>
  <div class="dlg-foot"><form method="dialog"><button class="btn primary" value="close">Close</button></form></div>
</dialog>

<dialog id="stopDialog" aria-labelledby="stopTitle" aria-describedby="stopDesc">
  <div class="dlg-body">
    <h2 id="stopTitle">Stop the FIDI server?</h2>
    <p id="stopDesc">This page stops working until you run FIDI again. Any comparison baseline you set will be lost.</p>
  </div>
  <div class="dlg-foot">
    <form method="dialog" style="display:flex;gap:8px"><button class="btn" value="cancel" autofocus>Cancel</button><button class="btn danger" value="stop" id="confirmStop">Stop server</button></form>
  </div>
</dialog>

<div id="stopped" class="stopped" role="alert" hidden><div><h1>FIDI server stopped</h1><p>You may close this window.</p></div></div>

<script>
'use strict';
const token='__TOKEN__';
const domains=__DOMAINS__;
const ranks=['ALL Ranks','AB','Amn','A1C','SrA','SSgt','TSgt','MSgt','SMSgt','CMSgt','2d Lt','1st Lt','Capt','Maj','Lt Col','Col','Brig Gen','Maj Gen','Lt Gen','Gen','CTR','CIV','GS','GG','WG','Administrator'];

/* All type-specific UI text lives here. */
const TYPES={
  user:{title:'Users',singular:'User',desc:'Find people by EDIPI, name, organization, rank or base.',locations:['ALL Bases','Administration','Custom','Lackland AFB','Randolph AFB','Barksdale AFB'],where:'Organizational unit'},
  group:{title:'Groups',singular:'Group',desc:'Find security and distribution groups by name.',nameLabel:'Group name',nameMax:null,locations:['ALL Bases','Lackland AFB','Randolph AFB'],where:'Group type'},
  computer:{title:'Computers',singular:'Computer',desc:'Find computer accounts by name and optionally resolve their IP address.',nameLabel:'Computer name',nameMax:15,locations:['ALL Bases','Lackland AFB','Randolph AFB'],where:'Organizational unit'},
  organizational:{title:'Organizational boxes',singular:'Organizational box',desc:'Find organizational mailboxes by display name.',nameLabel:'Organizational display name',nameMax:35,locations:['ALL Bases','Lackland AFB','Randolph AFB'],where:'Organizational unit'}
};
const BADGE_ICON={ok:'check',danger:'x',warn:'alert',info:'info'};

let type='user',results=[],sort={key:null,dir:1},currentDetail=null,baseline=null,lastSearch=null,controller=null,activeTab='attrs';
const $=id=>document.getElementById(id);
const toArray=v=>Array.isArray(v)?v:(v==null?[]:[v]);
const store={
  get(k,d){try{const v=localStorage.getItem('fidi.'+k);return v==null?d:JSON.parse(v)}catch(e){return d}},
  set(k,v){try{localStorage.setItem('fidi.'+k,JSON.stringify(v))}catch(e){}}
};

function el(tag,props,...kids){
  const n=document.createElement(tag);
  for(const [k,v] of Object.entries(props||{})){
    if(v==null||v===false)continue;
    if(k==='class')n.className=v;
    else if(k==='text')n.textContent=v;
    else if(k.startsWith('on'))n.addEventListener(k.slice(2),v);
    else n.setAttribute(k,v===true?'':v);
  }
  n.append(...kids.filter(k=>k!=null&&k!==''));
  return n;
}
function icon(name,cls){
  const ns='http://www.w3.org/2000/svg',s=document.createElementNS(ns,'svg'),u=document.createElementNS(ns,'use');
  s.setAttribute('class','i'+(cls?' '+cls:''));s.setAttribute('aria-hidden','true');u.setAttribute('href','#i-'+name);s.append(u);return s;
}
function options(id,list){$(id).replaceChildren(...list.map(v=>el('option',{text:v})))}

/* ---------- Feedback ---------- */
function toast(text){
  const t=el('div',{class:'toast'},icon('check'),el('span',{text}));
  $('toasts').append(t);setTimeout(()=>t.remove(),2200);
}
function alertBox(id,{title,text,kind}){
  const a=$(id);
  a.className='alert'+(kind==='error'?' error':kind==='loading'?' loading':'');
  a.replaceChildren(
    kind==='loading'?el('span',{class:'spinner','aria-hidden':'true'}):icon(kind==='error'?'alert':'info'),
    el('div',null,title?el('div',{class:'a-title',text:title}):null,text?el('div',{text}):null));
  a.hidden=false;
}
function hideAlert(id){$(id).hidden=true;$(id).replaceChildren()}

async function copy(text,label){
  text=text||'';
  try{await navigator.clipboard.writeText(text)}
  catch(e){
    const ta=el('textarea',{style:'position:fixed;opacity:0'});ta.value=text;document.body.append(ta);ta.select();
    try{document.execCommand('copy')}catch(_){}
    ta.remove();
  }
  toast(label?'Copied '+label:'Copied to clipboard');
}

/* ---------- Theme ---------- */
const THEMES=['auto','light','dark'];
function applyTheme(t){
  if(t==='auto')document.documentElement.removeAttribute('data-theme');else document.documentElement.setAttribute('data-theme',t);
  const b=$('theme');b.replaceChildren(icon(t==='light'?'sun':t==='dark'?'moon':'auto'));
  const label='Theme: '+(t==='auto'?'match Windows':t)+'. Select to change.';
  b.setAttribute('aria-label',label);b.title=label;
}

/* ---------- Navigation ---------- */
function setNav(open){
  $('shell').classList.toggle('nav-open',open);
  $('menuBtn').setAttribute('aria-expanded',String(open));
  if(open)document.querySelector('.nav-item[aria-current="page"]').focus();
}
function showView(view){
  $('searchView').hidden=view!=='search';
  $('detailView').hidden=view!=='detail';
  $('crumbDetail').hidden=view!=='detail';
}
function setType(v){
  type=v;const cfg=TYPES[v];
  document.querySelectorAll('.nav-item[data-type]').forEach(b=>{if(b.dataset.type===v)b.setAttribute('aria-current','page');else b.removeAttribute('aria-current')});
  $('pageTitle').textContent=cfg.title;$('pageDesc').textContent=cfg.desc;$('crumbType').textContent=cfg.title;
  document.title=cfg.title+' \u00b7 FIDI';
  const u=v==='user';
  $('userFields').hidden=!u;$('nameFields').hidden=u;
  $('groupTypeField').hidden=v!=='group';$('ipField').hidden=v!=='computer';
  if(!u){
    $('nameLabel').textContent=cfg.nameLabel;
    if(cfg.nameMax){$('name').maxLength=cfg.nameMax;$('nameHelp').textContent='Matches the start of the name. Up to '+cfg.nameMax+' characters.'}
    else{$('name').removeAttribute('maxlength');$('nameHelp').textContent='Matches the start of the name.'}
  }
  $('whereHead').firstChild.textContent=cfg.where+' ';
  options('location',cfg.locations);syncCustomBase();
  clearErrors();hideAlert('alert');$('results').hidden=true;results=[];
  showView('search');
}
function syncCustomBase(){$('customBaseField').hidden=!(type==='user'&&$('location').value==='Custom')}

/* ---------- Validation (mirrors server rules for instant feedback) ---------- */
function fieldError(input,errId,text){
  input.setAttribute('aria-invalid','true');
  const e=$(errId);e.replaceChildren(icon('alert'),el('span',{text}));e.hidden=false;
}
function clearErrors(){
  ['edipi','name'].forEach(id=>$(id).removeAttribute('aria-invalid'));
  ['edipiErr','nameErr'].forEach(id=>{$(id).hidden=true;$(id).replaceChildren()});
}
function validate(){
  clearErrors();
  if(type==='user'){
    const v=$('edipi').value.trim();
    if(v&&!/^\d{1,10}$/.test(v)){fieldError($('edipi'),'edipiErr','Use digits only, up to 10.');$('edipi').focus();return false}
  }else{
    const v=$('name').value.trim(),max=TYPES[type].nameMax;
    if(!v){fieldError($('name'),'nameErr','Enter a '+TYPES[type].nameLabel.toLowerCase()+'.');$('name').focus();return false}
    if(max&&v.length>max){fieldError($('name'),'nameErr','Use '+max+' characters or fewer.');$('name').focus();return false}
  }
  return true;
}

/* ---------- API ---------- */
function formParams(){
  const p={type,domain:$('domain').value,location:$('location').value};
  if(type==='user')Object.assign(p,{edipi:$('edipi').value,firstName:$('firstName').value,lastName:$('lastName').value,organization:$('organization').value,rank:$('rank').value,customBase:$('customBase').value});
  else Object.assign(p,{name:$('name').value,groupType:$('groupType').value,getIp:$('getIp').value});
  return p;
}
async function api(path,params){
  if(controller)controller.abort();
  controller=new AbortController();
  const r=await fetch(path+'?'+new URLSearchParams({token,...params}),{signal:controller.signal});
  let d;
  try{d=await r.json()}catch(e){throw new Error('FIDI returned an unexpected response (HTTP '+r.status+').')}
  if(!r.ok)throw new Error(d&&d.error?d.error:'The request failed.');
  return d;
}
function setSearching(on){
  const b=$('search');b.disabled=on;b.setAttribute('aria-busy',String(on));
  b.replaceChildren(on?el('span',{class:'spinner','aria-hidden':'true'}):icon('search'),el('span',{text:on?'Searching\u2026':'Search'}));
}

/* ---------- Search ---------- */
async function search(){
  if(!validate())return;
  const params=formParams();
  setSearching(true);alertBox('alert',{kind:'loading',text:'Searching Active Directory\u2026'});
  try{
    const d=await api('/api/search',params);
    lastSearch=params;
    results=toArray(d.items).map(x=>({...x,
      name:x.displayName||x.commonName||x.samAccountName||x.distinguishedName,
      where:type==='group'?groupKind(x.groupType):ouOf(x.distinguishedName)}));
    sort={key:null,dir:1};$('resultFilter').value='';
    if(!results.length){
      $('results').hidden=true;
      alertBox('alert',{title:'No matching objects found',text:'Check the spelling, try fewer criteria, or choose a different location or domain.'});
      return;
    }
    hideAlert('alert');renderResults();$('results').hidden=false;
    if(results.length===1)detail(results[0].distinguishedName);
  }catch(e){
    if(e.name==='AbortError')return;
    $('results').hidden=true;
    alertBox('alert',{kind:'error',title:'Search failed',text:e.message});
  }finally{setSearching(false)}
}
function groupKind(gt){if(gt==null)return '';return (gt & 0x80000000)?'Security':'Distribution'}
function ouOf(dn){const ous=[...(dn||'').matchAll(/,OU=((?:\\.|[^,])+)/gi)].map(m=>m[1].replace(/\\,/g,','));return ous.slice(0,2).reverse().join(' / ')}

function renderResults(){
  const q=$('resultFilter').value.trim().toLowerCase();
  let rows=results.filter(r=>!q||[r.name,r.samAccountName,r.where].some(v=>(v||'').toLowerCase().includes(q)));
  if(sort.key){
    const k=sort.key==='account'?'samAccountName':sort.key;
    rows=[...rows].sort((a,b)=>(a[k]||'').localeCompare(b[k]||'',undefined,{numeric:true,sensitivity:'base'})*sort.dir);
  }
  document.querySelectorAll('.table th[data-sort]').forEach(th=>{
    const on=th.dataset.sort===sort.key;
    if(on)th.setAttribute('aria-sort',sort.dir>0?'ascending':'descending');else th.removeAttribute('aria-sort');
    const svg=th.querySelector('svg use');svg.setAttribute('href','#i-'+(on?(sort.dir>0?'up':'down'):'sort'));
  });
  const cfg=TYPES[type];
  $('resultBody').replaceChildren(...rows.map(r=>{
    const open=()=>detail(r.distinguishedName);
    const tr=el('tr',{'data-dn':r.distinguishedName,onclick:e=>{if(!e.target.closest('button'))open()}},
      el('td',{'data-label':'Name'},el('button',{type:'button',class:'row-link',onclick:open,title:r.distinguishedName},r.name)),
      el('td',{'data-label':'Account',class:'mono'},r.samAccountName||'\u2014'),
      el('td',{'data-label':cfg.where,class:'cell-muted'},r.where||'\u2014'),
      el('td',{class:'td-end','aria-hidden':'true'},icon('right','chev')));
    if(currentDetail&&currentDetail.distinguishedName===r.distinguishedName)tr.classList.add('selected');
    return tr;
  }));
  $('resultCount').textContent=String(results.length)+(results.length===50?'+':'');
  $('resultCount').title=results.length===50?'Showing the first 50 matches. Narrow the search to see others.':results.length+' results';
  $('resultEmpty').hidden=rows.length>0;
}
function moveRow(delta){
  const links=[...document.querySelectorAll('#resultBody .row-link')];if(!links.length)return;
  let i=links.indexOf(document.activeElement);
  i=Math.max(0,Math.min(links.length-1,(i<0?-1:i)+delta));links[i].focus();
}

/* ---------- Detail ---------- */
async function detail(dn){
  showView('detail');
  hideAlert('detailAlert');$('detailCard').hidden=true;$('detailLoading').hidden=false;
  $('crumbDetailText').textContent='Loading\u2026';
  $('back').hidden=!results.length;
  try{
    const params={...(lastSearch||formParams()),dn};
    const d=await api('/api/detail',params);
    d.fields=toArray(d.fields).map(f=>({...f,items:toArray(f.items)}));
    d.badges=toArray(d.badges);
    currentDetail=d;
    $('detailLoading').hidden=true;renderDetail();$('detailCard').hidden=false;
    $('crumbDetailText').textContent=d.title;
    document.title=d.title+' \u00b7 FIDI';
    $('detailTitle').focus({preventScroll:true});window.scrollTo({top:0});
  }catch(e){
    if(e.name==='AbortError')return;
    $('detailLoading').hidden=true;$('crumbDetailText').textContent='Error';
    alertBox('detailAlert',{kind:'error',title:'Could not load details',text:e.message});
  }
}
function highlight(text,q){
  if(!q)return [text];
  const out=[],lower=text.toLowerCase();let i=0,j;
  while((j=lower.indexOf(q,i))!==-1){out.push(text.slice(i,j),el('mark',{text:text.slice(j,j+q.length)}));i=j+q.length}
  out.push(text.slice(i));return out;
}
function membershipItems(d,category){
  if(!d||!d.fields)return [];
  const f=d.fields.find(x=>x.kind==='membership'&&x.groupCategory===category);
  return f?toArray(f.items):[];
}
function setTab(name,focus){
  activeTab=name;
  [['attrs','tabAttrs','panelAttrs'],['groups','tabGroups','panelGroups']].forEach(([n,t,p])=>{
    const on=n===name;$(t).setAttribute('aria-selected',String(on));$(t).tabIndex=on?0:-1;$(p).hidden=!on;
    if(on&&focus)$(t).focus();
  });
}
function renderDetail(){
  const d=currentDetail;if(!d)return;
  const cfg=TYPES[d.objectType]||{singular:'Directory object'};
  $('detailTitle').textContent=d.title||'(no name)';
  $('detailDn').textContent=d.distinguishedName||'';
  $('detailBadges').replaceChildren(
    el('span',{class:'badge info'},icon(d.objectType==='group'?'group':d.objectType==='computer'?'computer':d.objectType==='organizational'?'org':'user'),cfg.singular),
    ...d.badges.map(b=>el('span',{class:'badge '+(b.tone||'')},icon(BADGE_ICON[b.tone]||'info'),b.text)));

  if(baseline){$('compareText').textContent='Comparing group membership with '+baseline.title;$('compareBanner').hidden=false}
  else $('compareBanner').hidden=true;

  renderAttributes();
  const groups=d.fields.filter(f=>f.kind==='membership');
  const total=groups.reduce((n,f)=>n+toArray(f.items).length,0);
  $('groupCount').textContent=String(total);
  $('groupGrid').replaceChildren(...groups.map(renderMembership));
  setTab(activeTab);
}
function renderAttributes(){
  const d=currentDetail;if(!d)return;
  const q=$('fieldFilter').value.trim().toLowerCase(),hideEmpty=$('hideEmpty').checked;
  const attrs=d.fields.filter(f=>f.kind!=='membership');
  const shown=attrs.filter(f=>{
    const v=f.value||'';
    if(hideEmpty&&!v.trim())return false;
    return !q||f.label.toLowerCase().includes(q)||v.toLowerCase().includes(q);
  });
  $('attrGrid').replaceChildren(...shown.map(f=>{
    const v=f.value||'';
    return el('div',{class:'attr'},
      el('dt',null,el('span',null,...highlight(f.label,q)),
        el('button',{type:'button',class:'icon-btn','aria-label':'Copy '+f.label,title:'Copy '+f.label,onclick:()=>copy(v,f.label)},icon('copy'))),
      el('dd',null,v?el('pre',{class:'value'},...highlight(v,q)):el('span',{class:'value none',text:'Not set'})));
  }));
  $('attrGrid').hidden=!shown.length;$('attrEmpty').hidden=shown.length>0;
  $('attrCount').textContent=String(attrs.length);
  $('fieldMeta').textContent='Showing '+shown.length+' of '+attrs.length;
}
function renderMembership(field){
  const category=field.groupCategory||'other';
  const current=toArray(field.items);
  const base=membershipItems(baseline,category);
  const curSet=new Set(current.map(x=>x.toLowerCase())),baseSet=new Set(base.map(x=>x.toLowerCase()));
  const added=baseline?current.filter(x=>!baseSet.has(x.toLowerCase())):[];
  const missing=baseline?base.filter(x=>!curSet.has(x.toLowerCase())):[];

  const filter=el('input',{class:'input',placeholder:'Filter groups','aria-label':'Filter '+field.label});
  const list=el('div',{class:'chips'});
  const chip=(name,change)=>el('button',{type:'button',class:'chip '+category+(change?' '+change:''),
      title:'Copy "'+name+'"','aria-label':name+(change==='added'?' (not in baseline)':change==='missing'?' (only in baseline)':'')+'. Select to copy.',
      onclick:()=>copy(name,'group name: '+name)},
    change==='added'?el('span',{class:'mark','aria-hidden':'true',text:'+'}):change==='missing'?el('span',{class:'mark','aria-hidden':'true',text:'\u2212'}):null,name);
  function draw(){
    const s=filter.value.toLowerCase().trim();
    const kids=current.filter(n=>n.toLowerCase().includes(s)).map(n=>chip(n,baseline&&!baseSet.has(n.toLowerCase())?'added':''));
    missing.filter(n=>n.toLowerCase().includes(s)).forEach(n=>kids.push(chip(n,'missing')));
    if(kids.length)list.replaceChildren(...kids);
    else list.replaceChildren(el('span',{class:'empty-note',text:s?'No matching groups.':(field.value||'No group memberships found.')}));
  }
  filter.addEventListener('input',draw);
  filter.addEventListener('keydown',e=>{if(e.key==='Escape'){filter.value='';draw()}});
  draw();

  const sec=el('section',{class:'group','aria-label':field.label},
    el('div',{class:'group-head'},
      el('h2',null,el('span',{class:'swatch '+category,'aria-hidden':'true'}),field.label,el('span',{class:'count',text:String(current.length)})),
      el('div',{class:'group-tools'},
        added.length?el('span',{class:'badge ok'},icon('check'),added.length+' not in baseline'):null,
        missing.length?el('span',{class:'badge danger'},icon('x'),missing.length+' only in baseline'):null,
        current.length+missing.length>8?filter:null,
        el('button',{type:'button',class:'icon-btn','aria-label':'Copy '+field.label,title:'Copy '+field.label,onclick:()=>copy(field.value,field.label)},icon('copy')))),
    list);
  if(baseline)sec.append(el('div',{class:'legend'},
    el('span',null,el('strong',{text:'+ '}),'Only on this account'),
    el('span',null,el('strong',{text:'\u2212 '}),'Only on the baseline (struck through)')));
  return sec;
}

/* ---------- Setup ---------- */
function setup(){
  options('rank',ranks);options('domain',domains);
  const who=($('runAs').textContent||'').split('\\').pop();
  $('avatar').textContent=(who.replace(/[^A-Za-z0-9]/g,'').slice(0,2)||'?').toUpperCase();
  setType('user');

  let theme=store.get('theme','auto');applyTheme(theme);
  $('theme').addEventListener('click',()=>{theme=THEMES[(THEMES.indexOf(theme)+1)%THEMES.length];applyTheme(theme);store.set('theme',theme)});

  document.querySelectorAll('.nav-item[data-type]').forEach(b=>b.addEventListener('click',()=>{setType(b.dataset.type);setNav(false);$('main').focus()}));
  $('menuBtn').addEventListener('click',()=>setNav(!$('shell').classList.contains('nav-open')));
  $('scrim').addEventListener('click',()=>setNav(false));
  $('crumbType').addEventListener('click',()=>showView('search'));
  $('back').addEventListener('click',()=>{showView('search');document.title=TYPES[type].title+' \u00b7 FIDI';renderResults();
    const row=currentDetail&&document.querySelector('#resultBody tr.selected .row-link');if(row)row.focus()});

  $('location').addEventListener('change',syncCustomBase);
  $('queryForm').addEventListener('submit',e=>{e.preventDefault();search()});
  ['edipi','name'].forEach(id=>$(id).addEventListener('input',()=>{if($(id).getAttribute('aria-invalid'))clearErrors()}));
  $('clear').addEventListener('click',()=>{
    document.querySelectorAll('#queryForm input').forEach(i=>i.value='');
    clearErrors();hideAlert('alert');$('results').hidden=true;results=[];
  });

  $('resultFilter').addEventListener('input',renderResults);
  $('resultFilter').addEventListener('keydown',e=>{if(e.key==='Escape'){$('resultFilter').value='';renderResults()}});
  document.querySelectorAll('.table th[data-sort] button').forEach(b=>b.addEventListener('click',()=>{
    const k=b.parentElement.dataset.sort;sort=sort.key===k?{key:k,dir:-sort.dir}:{key:k,dir:1};renderResults();
  }));
  $('resultBody').addEventListener('keydown',e=>{
    if(e.key==='ArrowDown'){e.preventDefault();moveRow(1)}else if(e.key==='ArrowUp'){e.preventDefault();moveRow(-1)}
  });

  $('fieldFilter').addEventListener('input',renderAttributes);
  $('fieldFilter').addEventListener('keydown',e=>{if(e.key==='Escape'){$('fieldFilter').value='';renderAttributes()}});
  $('hideEmpty').checked=store.get('hideEmpty',false);
  $('hideEmpty').addEventListener('change',()=>{store.set('hideEmpty',$('hideEmpty').checked);renderAttributes()});
  $('tabAttrs').addEventListener('click',()=>setTab('attrs'));
  $('tabGroups').addEventListener('click',()=>setTab('groups'));
  document.querySelector('.tabs').addEventListener('keydown',e=>{
    if(e.key==='ArrowRight'||e.key==='ArrowLeft'){e.preventDefault();setTab(activeTab==='attrs'?'groups':'attrs',true)}
  });

  document.addEventListener('keydown',e=>{
    const t=e.target,typing=t instanceof HTMLInputElement||t instanceof HTMLSelectElement||t instanceof HTMLTextAreaElement;
    if(e.key==='Escape'&&$('shell').classList.contains('nav-open')){setNav(false);$('menuBtn').focus()}
    if(e.key==='/'&&!typing&&!document.querySelector('dialog[open]')){e.preventDefault();showView('search');(type==='user'?$('edipi'):$('name')).focus()}
  });

  $('about').addEventListener('click',()=>{setNav(false);$('aboutDialog').showModal()});
  $('stopServer').addEventListener('click',()=>{setNav(false);$('stopDialog').showModal()});
  $('stopDialog').addEventListener('close',async()=>{
    if($('stopDialog').returnValue!=='stop')return;
    try{await fetch('/api/shutdown?token='+encodeURIComponent(token))}catch(e){}
    $('serverState').classList.add('off');$('serverText').textContent='Server stopped';
    $('stopped').hidden=false;
  });

  $('copyDn').addEventListener('click',()=>currentDetail&&copy(currentDetail.distinguishedName,'distinguished name'));
  $('copyAll').addEventListener('click',()=>{
    if(!currentDetail)return;
    copy(currentDetail.title+'\n\n'+currentDetail.fields.map(f=>f.label+'\n'+(f.value||'')).join('\n\n'),'all details');
  });
  $('setComparison').addEventListener('click',()=>{
    if(!currentDetail)return;
    baseline=JSON.parse(JSON.stringify(currentDetail));
    renderDetail();toast('Baseline set. Open another account to compare group membership.');
  });
  $('clearComparison').addEventListener('click',()=>{baseline=null;renderDetail();toast('Comparison cleared')});
}
setup();
</script>
</body>
</html>
'@

# Shown in the sidebar so it is clear whose AD permissions are in use.
$RunAsName = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name

$html = $html.Replace('__TOKEN__', $Token)
$html = $html.Replace('__DOMAINS__', (ConvertTo-Json -InputObject @($Domains) -Compress))
$html = $html.Replace('__RUNAS__', [System.Net.WebUtility]::HtmlEncode($RunAsName))

try {
    $listener = New-Object System.Net.HttpListener
    $listener.Prefixes.Add($Prefix)

    try {
        $listener.Start()
    }
    catch {
        throw "Could not start the localhost server at $Prefix. Ensure port $Port is available (is FIDI already running?). $($_.Exception.Message)"
    }

    Write-Host ''
    Write-Host 'FIDI is running.' -ForegroundColor Green
    Write-Host "Open: $Prefix" -ForegroundColor Cyan
    Write-Host 'Press Ctrl+C in this PowerShell window or click "Stop Server" in the browser to stop the service.' -ForegroundColor Yellow
    Write-Host "ActiveDirectory module available: $AdModuleAvailable" -ForegroundColor DarkGray
    Write-Host ''

    # Prefer Edge, then Chrome, in app mode; fall back to the default browser.
    $browserPath = @(
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
        "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
        "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe"
    ) | Where-Object { -not $_.StartsWith('\') -and (Test-Path -LiteralPath $_) } | Select-Object -First 1

    if ($browserPath) {
        Start-Process -FilePath $browserPath -ArgumentList "--app=$Prefix", '--new-window'
    }
    else {
        Start-Process $Prefix
    }

    try {
        $pendingContext = $listener.BeginGetContext($null, $null)
        while ($listener.IsListening -and -not $script:ShutdownRequested) {
            # Wake every 250 ms so Ctrl+C can interrupt the PowerShell pipeline.
            if (-not $pendingContext.AsyncWaitHandle.WaitOne(250)) {
                continue
            }

            $context = $listener.EndGetContext($pendingContext)
            # Begin waiting for the next localhost request before processing this one.
            $pendingContext = $listener.BeginGetContext($null, $null)

            $response = $context.Response

            try {
                Invoke-FidiRequest -Request $context.Request -Response $response
            }
            catch {
                $isInputError = $_.Exception.Data.Contains('FidiInput')

                if ($isInputError) {
                    $errorBody = @{ error = $_.Exception.Message }
                    $statusCode = 400
                }
                else {
                    $lineNumber = $_.InvocationInfo.ScriptLineNumber
                    $lineText = $_.InvocationInfo.Line.Trim()

                    Write-Host ''
                    Write-Host 'FIDI request error:' -ForegroundColor Red
                    Write-Host $_.Exception.Message -ForegroundColor Red
                    Write-Host "Line $lineNumber : $lineText" -ForegroundColor Yellow
                    Write-Host $_.ScriptStackTrace -ForegroundColor DarkYellow
                    Write-Host ''

                    $errorBody = @{ error = "$($_.Exception.Message) Line $lineNumber : $lineText" }
                    $statusCode = 500
                }

                # The browser may have closed the connection already; never let
                # a failed error response take the whole server down.
                try {
                    Write-Json -Response $response -Object $errorBody -StatusCode $statusCode
                }
                catch {
                    try { $response.Abort() } catch { }
                }
            }
        }
    }
    finally {
        if ($listener.IsListening) {
            $listener.Stop()
        }
        $listener.Close()
    }
}
catch {
    Write-Host ''
    Write-Host 'FATAL STARTUP ERROR:' -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host "Line $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line.Trim())" -ForegroundColor Yellow
    Write-Host ''
    Read-Host 'Press Enter to exit'
}
