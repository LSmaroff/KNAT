#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

# Account-state clauses. The enabled clause contains the disabled clause, so polarity checks
# compare whole filters instead of a fragment that both forms share.
$disabledClause = '(userAccountControl:1.2.840.113556.1.4.803:=2)'
$enabledClause = '(!(userAccountControl:1.2.840.113556.1.4.803:=2))'
$testUserDn = 'CN=Test User,OU=Users,DC=example,DC=mil'
$testDomainUsersDn = 'CN=Domain Users,CN=Users,DC=example,DC=mil'

# Synthetic System.DirectoryServices.Protocols results, shaped the way LdapConnection builds
# them: every value is stored as byte[] and each attribute is flagged as a search result.
# Nothing here contacts a directory, a domain controller or the network.
function New-KNATTestLdapAttribute {
    param ([string]$Name, [object[]]$Values)
    Add-Type -AssemblyName System.DirectoryServices.Protocols
    $attribute = New-Object System.DirectoryServices.Protocols.DirectoryAttribute
    $attribute.Name = $Name
    foreach ($value in $Values) {
        if ($value -is [byte[]]) { $null = $attribute.Add([byte[]]$value) }
        else { $null = $attribute.Add([System.Text.Encoding]::UTF8.GetBytes([string]$value)) }
    }
    $flags = [System.Reflection.BindingFlags]'Instance,NonPublic,Public'
    $field = @([System.DirectoryServices.Protocols.DirectoryAttribute].GetFields($flags) | Where-Object { $_.Name -match '^_?isSearchResult$' })[0]
    $field.SetValue($attribute, $true)
    return ,$attribute
}

function New-KNATTestLdapEntry {
    # Give a binary value as @(, $bytes); a bare byte[] would become one value per byte.
    param ([string]$DistinguishedName, [System.Collections.IDictionary]$Attributes)
    Add-Type -AssemblyName System.DirectoryServices.Protocols
    $flags = [System.Reflection.BindingFlags]'Instance,NonPublic,Public'
    $collectionType = [System.DirectoryServices.Protocols.SearchResultAttributeCollection]
    $collection = $collectionType.GetConstructor($flags, $null, [type[]]@(), $null).Invoke(@())
    $add = $collectionType.GetMethod('Add', $flags, $null, [type[]]@([string], [System.DirectoryServices.Protocols.DirectoryAttribute]), $null)
    foreach ($key in @($Attributes.Keys)) {
        $attribute = New-KNATTestLdapAttribute -Name ([string]$key) -Values @($Attributes[$key])
        $arguments = New-Object 'object[]' 2
        $arguments[0] = [string]$key
        $arguments[1] = $attribute.PSObject.BaseObject
        $null = $add.Invoke($collection, $arguments)
    }
    $constructor = [System.DirectoryServices.Protocols.SearchResultEntry].GetConstructor($flags, $null, [type[]]@([string], $collectionType), $null)
    $arguments = New-Object 'object[]' 2
    $arguments[0] = $DistinguishedName
    $arguments[1] = $collection.PSObject.BaseObject
    return ,($constructor.Invoke($arguments))
}

function New-KNATTestLdapResponse {
    param ([object[]]$Entries = @())
    Add-Type -AssemblyName System.DirectoryServices.Protocols
    $flags = [System.Reflection.BindingFlags]'Instance,NonPublic,Public'
    $types = [type[]]@([string], [System.DirectoryServices.Protocols.DirectoryControl[]], [System.DirectoryServices.Protocols.ResultCode], [string], [uri[]])
    $constructor = [System.DirectoryServices.Protocols.SearchResponse].GetConstructor($flags, $null, $types, $null)
    $arguments = New-Object 'object[]' 5
    $arguments[0] = ''
    $arguments[1] = [System.DirectoryServices.Protocols.DirectoryControl[]]@()
    $arguments[2] = [System.DirectoryServices.Protocols.ResultCode]::Success
    $arguments[3] = ''
    $arguments[4] = [uri[]]@()
    $response = $constructor.Invoke($arguments)
    $addEntry = [System.DirectoryServices.Protocols.SearchResultEntryCollection].GetMethod('Add', $flags, $null, [type[]]@([System.DirectoryServices.Protocols.SearchResultEntry]), $null)
    foreach ($entry in $Entries) {
        if ($null -eq $entry) { continue }
        $entryArguments = New-Object 'object[]' 1
        $entryArguments[0] = $entry.PSObject.BaseObject
        $null = $addEntry.Invoke($response.Entries, $entryArguments)
    }
    return ,$response
}

function Set-KNATTestLdapConnection {
    # Stores a fake LdapConnection in the module; the New-Object mock hands it to
    # Invoke-KNATNativeLdapSearch. SendRequest records the request and returns Response.
    param ([Parameter(Mandatory)][object]$Response)
    $connection = [pscustomobject]@{
        AuthType = $null; AutoBind = $true; Timeout = [timespan]::Zero
        SessionOptions = [pscustomobject]@{ ProtocolVersion = 2; ReferralChasing = $null }
        Response = $Response; Requests = (New-Object System.Collections.Generic.List[object]); Disposed = $false
    }
    $connection | Add-Member -MemberType ScriptMethod -Name Bind -Value { }
    $connection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.Disposed = $true }
    $connection | Add-Member -MemberType ScriptMethod -Name SendRequest -Value {
        param ($Request, $Timeout)
        $this.Requests.Add($Request)
        return ,$this.Response
    }
    & (Get-Module KNAT) { param ($value) $script:KNATTestLdapConnection = $value } $connection
    return $connection
}

function New-KNATTestDirectoryConfiguration {
    [pscustomobject]@{
        ActiveDirectory = [pscustomobject]@{
            defaultDomainProfile = 'Test'; defaultProvider = 'Auto'; defaultResultLimit = 100
            maximumResultLimit = 500; serverTimeLimitSeconds = 20; clientTimeoutSeconds = 30
            domainProfiles = @([pscustomobject]@{ name = 'Test'; domain = 'example.mil'; server = 'dc.example.invalid'; searchBase = 'DC=example,DC=mil'; enabled = $true; preferredProvider = 'NativeLdap' })
        }
    }
}

function Set-KNATTestMembershipScenario {
    # Chains maps an in-chain search root DN to the groups that contain it, in server order.
    param (
        [string[]]$Direct = @(),
        [hashtable]$Chains = @{},
        [string[]]$Unresolvable = @(),
        [string[]]$FailingSearches = @(),
        [switch]$PartialMemberOf
    )
    $scenario = [pscustomobject]@{
        Direct = @($Direct); Chains = $Chains; Unresolvable = @($Unresolvable)
        FailingSearches = @($FailingSearches); PartialMemberOf = [bool]$PartialMemberOf
    }
    & (Get-Module KNAT) { param ($value) $script:KNATTestMembership = $value } $scenario
}

Describe 'KNAT Active Directory search foundation' {
    BeforeAll { $script:Module = Import-Module $moduleManifest -Force -PassThru }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    It 'discovers providers without a directory query' {
        $providers = @(Get-KNATADProvider)
        $providers.Count | Should Be 2
        (@($providers.Name) -contains 'NativeLdap') | Should Be $true
    }
    It 'escapes LDAP filter metacharacters' {
        $value = & $script:Module { Escape-KNATLdapFilterValue 'A*(B)\C' }
        $value | Should Be 'A\2a\28B\29\5cC'
    }
    It 'builds a safe user filter' {
        $filter = & $script:Module { New-KNATADUserFilter -DisplayName 'A*(B)' -Enabled $true }
        ($filter -match '\\2a\\28B\\29') | Should Be $true
        $filter.Contains($enabledClause) | Should Be $true
        $filter.Replace($enabledClause, '').Contains('userAccountControl') | Should Be $false
    }
    It 'supports single and status-only criteria under strict mode' {
        $state = & $script:Module {
            [pscustomobject]@{
                UserSingle        = New-KNATADUserFilter -DisplayName 'One User'
                UserEnabledOnly   = New-KNATADUserFilter -Enabled $true
                UserDisabledOnly  = New-KNATADUserFilter -Enabled $false
                ComputerSingle    = New-KNATADComputerFilter -Name 'PC-01'
                ComputerEnabled   = New-KNATADComputerFilter -Enabled $true
                ComputerDisabled  = New-KNATADComputerFilter -Enabled $false
                GroupMailEnabled  = New-KNATADGroupFilter -Name 'Mail Group' -MailEnabled $true
                GroupMailDisabled = New-KNATADGroupFilter -Name 'Nonmail Group' -MailEnabled $false
            }
        }
        ($state.UserSingle -match 'displayName') | Should Be $true
        ($state.ComputerSingle -match '\(cn=PC-01\*\)') | Should Be $true
        # Whole-filter comparisons: an inverted true/false value cannot pass.
        $state.UserEnabledOnly | Should BeExactly '(&(objectCategory=person)(objectClass=user)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))'
        $state.UserDisabledOnly | Should BeExactly '(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=2))'
        $state.ComputerEnabled | Should BeExactly '(&(objectClass=computer)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))'
        $state.ComputerDisabled | Should BeExactly '(&(objectClass=computer)(userAccountControl:1.2.840.113556.1.4.803:=2))'
        $state.GroupMailEnabled | Should BeExactly '(&(objectClass=group)(cn=Mail Group*)(mail=*))'
        $state.GroupMailDisabled | Should BeExactly '(&(objectClass=group)(cn=Nonmail Group*)(!(mail=*)))'
    }
    It 'keeps enabled and disabled polarity in administrative and mailbox filters' {
        $state = & $script:Module {
            [pscustomobject]@{
                AdminEnabled    = New-KNATADAdministrativeAccountFilter -DetectionMode Suffix -AdministrativeSuffix '.adw' -Enabled $true
                AdminDisabled   = New-KNATADAdministrativeAccountFilter -DetectionMode Suffix -AdministrativeSuffix '.adw' -Enabled $false
                AdminAny        = New-KNATADAdministrativeAccountFilter -DetectionMode Suffix -AdministrativeSuffix '.adw'
                MailboxEnabled  = New-KNATADOrganizationalMailboxFilter -Enabled $true
                MailboxDisabled = New-KNATADOrganizationalMailboxFilter -Enabled $false
            }
        }
        $state.AdminEnabled | Should BeExactly '(&(objectCategory=person)(objectClass=user)(!(objectClass=computer))(sAMAccountName=*.adw)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))'
        $state.AdminDisabled | Should BeExactly '(&(objectCategory=person)(objectClass=user)(!(objectClass=computer))(sAMAccountName=*.adw)(userAccountControl:1.2.840.113556.1.4.803:=2))'
        $state.AdminAny.Contains('userAccountControl') | Should Be $false
        $state.MailboxEnabled | Should BeExactly '(&(objectCategory=person)(objectClass=user)(employeeType=G)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))'
        $state.MailboxDisabled | Should BeExactly '(&(objectCategory=person)(objectClass=user)(employeeType=G)(userAccountControl:1.2.840.113556.1.4.803:=2))'
    }
    It 'rejects an unbounded user search' {
        $rejected=$false
        try { $null=& $script:Module { New-KNATADUserFilter } } catch { $rejected=$true }
        $rejected | Should Be $true
    }
    It 'builds computer and group filters' {
        $computer=& $script:Module { New-KNATADComputerFilter -Name 'PC-01' -MatchMode Exact }
        $group=& $script:Module { New-KNATADGroupFilter -Name 'Admins' -Category Security -Scope Global }
        ($computer -match '\(cn=PC-01\)') | Should Be $true
        ($group -match '2147483648') | Should Be $true
    }
    It 'converts synthetic directory rows' {
        $state=& $script:Module {
            $p=[pscustomobject]@{Name='Test';Domain='example.mil'}
            $guid=[guid]::NewGuid()
            $u=ConvertTo-KNATADUserSearchResult -Row ([ordered]@{displayName=@('Test User');sAMAccountName=@('1a');userAccountControl=@([int64]512);objectGUID=@($guid.ToByteArray())}) -DomainProfile $p
            $g=ConvertTo-KNATADGroupSearchResult -Row ([ordered]@{cn=@('Test Group');groupType=@([int64]-2147483646);objectGUID=@($guid.ToByteArray())}) -DomainProfile $p
            [pscustomobject]@{User=$u;Group=$g;ExpectedGuid=$guid}
        }
        $state.User.Enabled | Should Be $true
        $state.User.ObjectGuid | Should Be $state.ExpectedGuid
        $state.Group.Category | Should Be 'Security'
        $state.Group.Scope | Should Be 'Global'
        $state.Group.ObjectGuid | Should Be $state.ExpectedGuid
    }

    It 'preserves object GUIDs from direct and flattened byte representations' {
        $state=& $script:Module {
            $guid=[guid]::NewGuid()
            $bytes=$guid.ToByteArray()
            [pscustomobject]@{
                Direct=ConvertTo-KNATADGuid -Value $bytes
                Flattened=ConvertTo-KNATADGuid -Value @($bytes)
                Expected=$guid
            }
        }
        $state.Direct | Should Be $state.Expected
        $state.Flattened | Should Be $state.Expected
    }
    It 'validates and resolves a configured domain profile' {
        $path=Join-Path $TestDrive 'ad.json'
        Set-Content -LiteralPath $path -Encoding UTF8 -Value '{"ActiveDirectory":{"defaultDomainProfile":"Test","domainProfiles":[{"name":"Test","domain":"example.mil","server":"dc.example.mil","searchBase":"DC=example,DC=mil","enabled":true,"preferredProvider":"NativeLdap"}]}}'
        (Test-KNATConfiguration -Path $path).IsValid | Should Be $true
        $configuration=Get-KNATConfiguration -UserConfigurationPath $path -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
        $profile=& $script:Module { param($c) Get-KNATADDomainProfile -Configuration $c } $configuration
        $profile.Name | Should Be 'Test'
        $profile.Server | Should BeExactly 'dc.example.mil'
        $profile.PreferredProvider | Should BeExactly 'NativeLdap'
    }
    It 'uses the signed-in user''s domain when no domain profile is configured' {
        Mock -ModuleName KNAT Get-KNATAutomaticADDomain { 'Corp.Example.Test.' }
        $configuration = [pscustomobject]@{ ActiveDirectory = [pscustomobject]@{
                defaultDomainProfile = ''; defaultProvider = 'Auto'; defaultResultLimit = 100; maximumResultLimit = 500
                serverTimeLimitSeconds = 20; clientTimeoutSeconds = 30; domainProfiles = @() } }
        $domainProfile = & $script:Module { param($c) Get-KNATADDomainProfile -Configuration $c } $configuration
        $domainProfile.Name | Should BeExactly 'Automatic'
        $domainProfile.Domain | Should BeExactly 'corp.example.test'
        $domainProfile.Server | Should BeExactly 'corp.example.test'
        $domainProfile.SearchBase | Should BeExactly 'DC=corp,DC=example,DC=test'
        $domainProfile.PreferredProvider | Should BeExactly 'Auto'
        $domainProfile.PSObject.TypeNames[0] | Should Be 'KNAT.AD.DomainProfile'
    }
    It 'refuses without a profile when the user has no domain, and never guesses when profiles exist' {
        $noProfiles = [pscustomobject]@{ ActiveDirectory = [pscustomobject]@{
                defaultDomainProfile = ''; defaultProvider = 'Auto'; defaultResultLimit = 100; maximumResultLimit = 500
                serverTimeLimitSeconds = 20; clientTimeoutSeconds = 30; domainProfiles = @() } }
        Mock -ModuleName KNAT Get-KNATAutomaticADDomain { $null }
        { & $script:Module { param($c) Get-KNATADDomainProfile -Configuration $c } $noProfiles } | Should Throw 'not in a domain'
        Mock -ModuleName KNAT Get-KNATAutomaticADDomain { 'bad domain!' }
        { & $script:Module { param($c) Get-KNATADDomainProfile -Configuration $c } $noProfiles } | Should Throw 'cannot be used'
        Mock -ModuleName KNAT Get-KNATAutomaticADDomain { 'corp.example.test' }
        $withProfiles = [pscustomobject]@{ ActiveDirectory = [pscustomobject]@{
                defaultDomainProfile = ''; defaultProvider = 'Auto'; defaultResultLimit = 100; maximumResultLimit = 500
                serverTimeLimitSeconds = 20; clientTimeoutSeconds = 30
                domainProfiles = @([ordered]@{ name = 'Test'; domain = 'example.mil'; searchBase = 'DC=example,DC=mil'; enabled = $true }) } }
        { & $script:Module { param($c) Get-KNATADDomainProfile -Configuration $c } $withProfiles } | Should Throw 'No Active Directory domain profile was specified or configured as the default.'
    }
    It 'resolves a configured domain profile without the optional server and provider' {
        $path = Join-Path $TestDrive 'ad-minimal.json'
        Set-Content -LiteralPath $path -Encoding UTF8 -Value '{"ActiveDirectory":{"defaultDomainProfile":"Minimal","domainProfiles":[{"name":"Minimal","domain":"example.mil","searchBase":"DC=example,DC=mil","enabled":true}]}}'
        $configuration = Get-KNATConfiguration -UserConfigurationPath $path -LastValidConfigurationPath (Join-Path $TestDrive 'last-minimal.json')
        $domainProfile = & $script:Module { param($c) Get-KNATADDomainProfile -Name 'Minimal' -Configuration $c } $configuration
        $domainProfile.Server | Should BeExactly 'example.mil'
        $domainProfile.PreferredProvider | Should BeExactly 'Auto'
        $domainProfile.SearchBase | Should BeExactly 'DC=example,DC=mil'
    }
    It 'reads each optional domain profile key from dictionaries and objects under strict mode' {
        $state = & $script:Module {
            $newConfiguration = {
                param ($DomainProfile)
                [pscustomobject]@{
                    ActiveDirectory = [pscustomobject]@{
                        defaultDomainProfile = 'Test'; defaultProvider = 'Auto'; defaultResultLimit = 100; maximumResultLimit = 500
                        serverTimeLimitSeconds = 20; clientTimeoutSeconds = 30; domainProfiles = @($DomainProfile)
                    }
                }
            }
            [pscustomobject]@{
                ServerOnly    = Get-KNATADDomainProfile -Configuration (& $newConfiguration ([ordered]@{ name = 'Test'; domain = 'example.mil'; server = 'dc.example.mil'; searchBase = 'DC=example,DC=mil'; enabled = $true }))
                ProviderOnly  = Get-KNATADDomainProfile -Configuration (& $newConfiguration ([ordered]@{ name = 'Test'; domain = 'example.mil'; searchBase = 'DC=example,DC=mil'; enabled = $true; preferredProvider = 'NativeLdap' }))
                ObjectProfile = Get-KNATADDomainProfile -Configuration (& $newConfiguration ([pscustomobject]@{ name = 'Test'; domain = 'example.mil'; searchBase = 'DC=example,DC=mil'; enabled = $true }))
            }
        }
        $state.ServerOnly.Server | Should BeExactly 'dc.example.mil'
        $state.ServerOnly.PreferredProvider | Should BeExactly 'Auto'
        $state.ProviderOnly.Server | Should BeExactly 'example.mil'
        $state.ProviderOnly.PreferredProvider | Should BeExactly 'NativeLdap'
        $state.ObjectProfile.Server | Should BeExactly 'example.mil'
        $state.ObjectProfile.PreferredProvider | Should BeExactly 'Auto'
    }
    It 'does not export private LDAP helpers' {
        Get-Command Escape-KNATLdapFilterValue -ErrorAction SilentlyContinue | Should BeNullOrEmpty
    }

    It 'builds exact identity and transitive membership filters' {
        $state=& $script:Module {
            [pscustomobject]@{
                Identity=New-KNATADIdentityFilter -ObjectType User -Identity 'A*(B)'
                Transitive=New-KNATADMembershipFilter -MemberDistinguishedName 'CN=Test,DC=example,DC=mil' -Mode Transitive
                Members=New-KNATADGroupMemberFilter -GroupDistinguishedName 'CN=Group,DC=example,DC=mil' -Mode Direct -PrimaryGroupToken 513
            }
        }
        ($state.Identity -match '\\2a\\28B\\29') | Should Be $true
        ($state.Transitive -match '1\.2\.840\.113556\.1\.4\.1941') | Should Be $true
        ($state.Members -match 'primaryGroupID=513') | Should Be $true
    }
    It 'matches group members by membership alone so contacts and foreign principals are listed' {
        $state = & $script:Module {
            [pscustomobject]@{
                Direct            = New-KNATADGroupMemberFilter -GroupDistinguishedName 'CN=Group,DC=example,DC=mil' -Mode Direct
                DirectWithPrimary = New-KNATADGroupMemberFilter -GroupDistinguishedName 'CN=Group,DC=example,DC=mil' -Mode Direct -PrimaryGroupToken 513
                Transitive        = New-KNATADGroupMemberFilter -GroupDistinguishedName 'CN=Group,DC=example,DC=mil' -Mode Transitive -PrimaryGroupToken 513
            }
        }
        $state.Direct | Should BeExactly '(memberOf=CN=Group,DC=example,DC=mil)'
        $state.DirectWithPrimary | Should BeExactly '(|(memberOf=CN=Group,DC=example,DC=mil)(primaryGroupID=513))'
        $state.Transitive | Should BeExactly '(|(memberOf:1.2.840.113556.1.4.1941:=CN=Group,DC=example,DC=mil)(primaryGroupID=513))'
    }
    It 'converts a synthetic object detail with bounded attributes' {
        $state=& $script:Module {
            $guid=[guid]::NewGuid(); $profile=[pscustomobject]@{Name='Test';Domain='example.mil'}
            $row=[ordered]@{cn=@('Test User');displayName=@('Test User');sAMAccountName=@('test.user');distinguishedName=@('CN=Test User,DC=example,DC=mil');objectGUID=@($guid.ToByteArray());userAccountControl=@([int64]512);memberOf=@('CN=A,DC=example,DC=mil','CN=B,DC=example,DC=mil')}
            $resolution=[pscustomobject]@{ObjectType='User';Identity='test.user';Row=$row;DomainProfile=$profile;Provider='Synthetic'}
            $detail=ConvertTo-KNATADObjectDetail -Resolution $resolution -DetailLevel Standard -Properties @('cn','objectGUID','memberOf','userAccountControl')
            [pscustomobject]@{Detail=$detail;Guid=$guid}
        }
        $state.Detail.PSObject.TypeNames[0] | Should Be 'KNAT.AD.ObjectDetail'
        $state.Detail.SchemaVersion | Should BeExactly '1.1'
        $state.Detail.ObjectGuid | Should Be $state.Guid
        @($state.Detail.Attributes.memberOf).Count | Should Be 2
        @($state.Detail.TruncatedAttributes).Count | Should Be 0
        @($state.Detail.Warnings).Count | Should Be 0
    }
    It 'bounds multi-valued detail attributes and reports the ones that are incomplete' {
        $state = & $script:Module {
            $bounded = [pscustomobject]@{ Name = 'Test'; Domain = 'example.mil'; MaximumResultLimit = 3 }
            $members = @(1..5 | ForEach-Object { 'CN=User{0},OU=Users,DC=example,DC=mil' -f $_ })
            $toDetail = {
                param ($Row)
                $resolution = [pscustomobject]@{ ObjectType = 'Group'; Identity = 'Test'; Row = $Row; DomainProfile = $bounded; Provider = 'Synthetic' }
                ConvertTo-KNATADObjectDetail -Resolution $resolution -DetailLevel Advanced -Properties @('cn', 'member')
            }
            [pscustomobject]@{
                # The AD module returns every value of a large attribute.
                Capped = & $toDetail ([pscustomobject]@{ cn = 'Big Group'; groupType = -2147483646; member = $members })
                # Native LDAP returns only the first range and marks the attribute partial.
                Ranged = & $toDetail ([ordered]@{ cn = @('Range Group'); member = @($members[0], $members[1]); 'KNAT.PartialAttributes' = @('member') })
                Small  = & $toDetail ([ordered]@{ cn = @('Small Group'); member = @($members[0]) })
            }
        }
        @($state.Capped.Attributes['member']).Count | Should Be 3
        (@($state.Capped.TruncatedAttributes) -join ',') | Should BeExactly 'member'
        @($state.Capped.Warnings).Count | Should Be 1
        ((@($state.Capped.Warnings) -join ' ') -match 'only the first 3') | Should Be $true
        @($state.Ranged.Attributes['member']).Count | Should Be 2
        (@($state.Ranged.TruncatedAttributes) -join ',') | Should BeExactly 'member'
        $state.Small.Attributes['member'] | Should BeExactly 'CN=User1,OU=Users,DC=example,DC=mil'
        @($state.Small.TruncatedAttributes).Count | Should Be 0
        @($state.Small.Warnings).Count | Should Be 0
    }
    It 'classifies synthetic group members' {
        $state=& $script:Module {
            $profile=[pscustomobject]@{Name='Test';Domain='example.mil'}
            $user=ConvertTo-KNATADGroupMemberRecord -Row ([ordered]@{objectClass=@('top','person','organizationalPerson','user');name=@('User');sAMAccountName=@('user');userAccountControl=@([int64]512)}) -DomainProfile $profile
            $computer=ConvertTo-KNATADGroupMemberRecord -Row ([ordered]@{objectClass=@('top','person','organizationalPerson','user','computer');name=@('PC01');sAMAccountName=@('PC01$');userAccountControl=@([int64]4096)}) -DomainProfile $profile
            [pscustomobject]@{User=$user;Computer=$computer}
        }
        $state.User.ObjectType | Should Be 'User'
        $state.Computer.ObjectType | Should Be 'Computer'
    }
    It 'classifies contacts, foreign security principals and managed service accounts' {
        $state = & $script:Module {
            $domainProfile = [pscustomobject]@{ Name = 'Test'; Domain = 'example.mil' }
            $typeOf = { param ($Row) (ConvertTo-KNATADGroupMemberRecord -Row $Row -DomainProfile $domainProfile).ObjectType }
            [pscustomobject]@{
                Contact          = & $typeOf ([ordered]@{ objectClass = @('top', 'person', 'organizationalPerson', 'contact'); name = @('Mail Contact') })
                ForeignPrincipal = & $typeOf ([ordered]@{ objectClass = @('top', 'foreignSecurityPrincipal'); name = @('S-1-5-11') })
                ModuleGmsa       = & $typeOf ([pscustomobject]@{ ObjectClass = 'msDS-GroupManagedServiceAccount'; Name = 'gmsa01' })
                NativeGmsa       = & $typeOf ([ordered]@{ objectClass = @('top', 'person', 'organizationalPerson', 'user', 'computer', 'msDS-GroupManagedServiceAccount'); name = @('gmsa02') })
                InetOrgPerson    = & $typeOf ([ordered]@{ objectClass = @('top', 'person', 'organizationalPerson', 'user', 'inetOrgPerson'); name = @('Person') })
                ModuleUser       = & $typeOf ([pscustomobject]@{ ObjectClass = 'user'; Name = 'user01' })
                ModuleGroup      = & $typeOf ([pscustomobject]@{ ObjectClass = 'group'; Name = 'group01' })
                OtherClass       = & $typeOf ([ordered]@{ objectClass = @('top', 'msExchDynamicDistributionList'); name = @('Dynamic List') })
                NoClass          = & $typeOf ([ordered]@{ name = @('No Class') })
            }
        }
        $state.Contact | Should BeExactly 'Contact'
        $state.ForeignPrincipal | Should BeExactly 'ForeignSecurityPrincipal'
        $state.ModuleGmsa | Should BeExactly 'Computer'
        $state.NativeGmsa | Should BeExactly 'Computer'
        $state.InetOrgPerson | Should BeExactly 'User'
        $state.ModuleUser | Should BeExactly 'User'
        $state.ModuleGroup | Should BeExactly 'Group'
        $state.OtherClass | Should BeExactly 'msExchDynamicDistributionList'
        $state.NoClass | Should BeExactly 'Unknown'
    }
    It 'compares synthetic memberships deterministically' {
        $state=& $script:Module {
            $a=[pscustomobject]@{GroupName='A';SamAccountName='A';DistinguishedName='CN=A,DC=x';ObjectGuid=[guid]::NewGuid();Category='Security';Scope='Global';MembershipType='Direct'}
            $b=[pscustomobject]@{GroupName='B';SamAccountName='B';DistinguishedName='CN=B,DC=x';ObjectGuid=[guid]::NewGuid();Category='Security';Scope='Global';MembershipType='Nested'}
            $c=[pscustomobject]@{GroupName='C';SamAccountName='C';DistinguishedName='CN=C,DC=x';ObjectGuid=[guid]::NewGuid();Category='Distribution';Scope='Universal';MembershipType='Direct'}
            Compare-KNATADMembershipCollection -ReferenceMembership @($a,$b) -DifferenceMembership @($b,$c)
        }
        @($state | Where-Object ComparisonState -eq 'Both').Count | Should Be 1
        @($state | Where-Object ComparisonState -eq 'ReferenceOnly').Count | Should Be 1
        @($state | Where-Object ComparisonState -eq 'DifferenceOnly').Count | Should Be 1
    }
    It 'validates detail property names' {
        $rejected=$false
        try { $null=& $script:Module { Get-KNATADDetailPropertySet -ObjectType User -Property 'bad*name' } } catch { $rejected=$true }
        $rejected | Should Be $true
    }
    It 'keeps new membership and detail helpers private' {
        foreach($name in @('New-KNATADIdentityFilter','Get-KNATADObjectRow','ConvertTo-KNATADObjectDetail','Get-KNATADGroupMembershipInternal','Compare-KNATADMembershipCollection','ConvertTo-KNATADsPathDistinguishedName','ConvertTo-KNATADSIdString','Get-KNATADPrimaryGroupSid','Resolve-KNATADGroupSecurityIdentifier')) {
            Get-Command $name -ErrorAction SilentlyContinue | Should BeNullOrEmpty
        }
    }

    It 'normalizes down-level Windows user identities' {
        $filter=& $script:Module { New-KNATADIdentityFilter -ObjectType User -Identity 'EXAMPLE\test.user' }
        ($filter -match 'sAMAccountName=test\.user') | Should Be $true
        ($filter -match 'EXAMPLE') | Should Be $false
    }
    It 'resolves direct group DNs without a batched distinguishedName filter' {
        $path=Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Resolve-KNATADGroupDistinguishedNames.ps1'
        $content=[IO.File]::ReadAllText($path)
        $content.Contains('Get-ADObject -Identity $dn') | Should Be $true
        $content.Contains('DirectoryEntry($path)') | Should Be $true
        $content.Contains("'(distinguishedName={0})'") | Should Be $false
    }

    It 'escapes forward slashes for exact native ADSI group binds' {
        $state=& $script:Module {
            [pscustomobject]@{
                Raw=ConvertTo-KNATADsPathDistinguishedName -DistinguishedName 'CN=58SOW/SC Mailbox,DC=example,DC=mil'
                Escaped=ConvertTo-KNATADsPathDistinguishedName -DistinguishedName 'CN=58SOW\/SC Mailbox,DC=example,DC=mil'
            }
        }
        $state.Raw | Should Be 'CN=58SOW\/SC Mailbox,DC=example,DC=mil'
        $state.Escaped | Should Be 'CN=58SOW\/SC Mailbox,DC=example,DC=mil'

        $path=Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Resolve-KNATADGroupDistinguishedNames.ps1'
        $content=[IO.File]::ReadAllText($path)
        $content.Contains('ConvertTo-KNATADsPathDistinguishedName -DistinguishedName $dn') | Should Be $true
        $content.Contains('([System.IDisposable]$entry).Dispose()') | Should Be $true
    }

    It 'derives the primary group SID from string and binary account SIDs' {
        $state=& $script:Module {
            [pscustomobject]@{
                Primary=Get-KNATADPrimaryGroupSid -ObjectSid 'S-1-5-21-1-2-3-1104' -PrimaryGroupId 513
                Binary=ConvertTo-KNATADSIdString -Value ([byte[]](1,5,0,0,0,0,0,5,21,0,0,0,1,0,0,0,2,0,0,0,3,0,0,0,80,4,0,0))
            }
        }
        $state.Primary | Should Be 'S-1-5-21-1-2-3-513'
        $state.Binary | Should Be 'S-1-5-21-1-2-3-1104'
    }
    It 'resolves primary groups by exact SID binding instead of primaryGroupToken matching' {
        $membershipPath=Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Get-KNATADGroupMembershipInternal.ps1'
        $resolverPath=Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Resolve-KNATADGroupSecurityIdentifier.ps1'
        $membership=[IO.File]::ReadAllText($membershipPath)
        $resolver=[IO.File]::ReadAllText($resolverPath)
        $membership.Contains('(primaryGroupToken={0})') | Should Be $false
        $membership.Contains('Resolve-KNATADGroupSecurityIdentifier') | Should Be $true
        $resolver.Contains('<SID={1}>') | Should Be $true
        $resolver.Contains('Get-ADGroup -Identity $SecurityIdentifier') | Should Be $true
    }
    It 'uses timeout-aware Native LDAP requests and explicit converter context' {
        $nativePath=Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Invoke-KNATNativeLdapSearch.ps1'
        $selectionPath=Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Select-KNATADProvider.ps1'
        $searchPath=Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Invoke-KNATADSearch.ps1'
        $reportPath=Join-Path $sourceRoot 'Source\KNAT\Public\Directory\Get-KNATADAccountReport.ps1'
        $administrativePath=Join-Path $sourceRoot 'Source\KNAT\Public\Directory\Find-KNATADAdministrativeAccount.ps1'
        $native=[IO.File]::ReadAllText($nativePath)
        $selection=[IO.File]::ReadAllText($selectionPath)
        $search=[IO.File]::ReadAllText($searchPath)
        $report=[IO.File]::ReadAllText($reportPath)
        $administrative=[IO.File]::ReadAllText($administrativePath)
        $native.Contains('System.DirectoryServices.Protocols.LdapConnection') | Should Be $true
        $native.Contains('SendRequest($request, $remaining)') | Should Be $true
        $native.Contains('$connection.Timeout = $clientTimeout') | Should Be $true
        $native.Contains('.FindAll()') | Should Be $false
        $selection.Contains("'NativeLdap' { @('NativeLdap', 'ActiveDirectoryModule') }") | Should Be $true
        $search.Contains('-PreferredProvider $DomainProfile.PreferredProvider') | Should Be $true
        $search.Contains('[AllowEmptyCollection()][object[]]$ConverterArguments = @()') | Should Be $true
        $search.Contains('@ConverterArguments') | Should Be $true
        $report.Contains('-ConverterArguments $converterArguments') | Should Be $true
        $report.Contains('.GetNewClosure()') | Should Be $false
        $administrative.Contains('-ConverterArguments $converterArguments') | Should Be $true
        $administrative.Contains('.GetNewClosure()') | Should Be $false
    }

    It 'builds and converts organizational unit records' {
        $state=& $script:Module {
            $profile=[pscustomobject]@{Name='Test';Domain='example.mil'}
            $guid=[guid]::NewGuid()
            [pscustomobject]@{
                Filter=New-KNATADOrganizationalUnitFilter -Name 'Ops*(A)' -MatchMode StartsWith
                Result=ConvertTo-KNATADOrganizationalUnitResult -Row ([ordered]@{name=@('Operations');ou=@('Operations');description=@('Test OU');distinguishedName=@('OU=Operations,DC=example,DC=mil');objectGUID=@($guid.ToByteArray())}) -DomainProfile $profile
                Guid=$guid
            }
        }
        ($state.Filter -match '\\2a\\28A\\29') | Should Be $true
        $state.Result.PSObject.TypeNames[0] | Should Be 'KNAT.AD.OrganizationalUnitResult'
        $state.Result.ObjectGuid | Should Be $state.Guid
    }
    It 'builds bounded disabled and stale account report filters' {
        $state=& $script:Module {
            $cutoff=[datetime]::UtcNow.AddDays(-90)
            [pscustomobject]@{
                Disabled=New-KNATADAccountReportFilter -ObjectType User -ReportType Disabled
                Stale=New-KNATADAccountReportFilter -ObjectType Computer -ReportType Stale -Cutoff $cutoff -IncludeNeverLoggedOn
                StaleWithDisabled=New-KNATADAccountReportFilter -ObjectType Computer -ReportType Stale -Cutoff $cutoff -IncludeDisabled
            }
        }
        $state.Disabled | Should BeExactly '(&(objectCategory=person)(objectClass=user)(!(objectClass=computer))(userAccountControl:1.2.840.113556.1.4.803:=2))'
        ($state.Stale -match 'lastLogonTimestamp<=') | Should Be $true
        ($state.Stale -match '!\(lastLogonTimestamp=\*\)') | Should Be $true
        # A stale report leaves disabled accounts out unless -IncludeDisabled is given.
        $state.Stale.Contains($enabledClause) | Should Be $true
        $state.Stale.Replace($enabledClause, '').Contains('userAccountControl') | Should Be $false
        $state.StaleWithDisabled.Contains('userAccountControl') | Should Be $false
    }
    It 'builds administrative account filters and classifications' {
        $state=& $script:Module {
            $profile=[pscustomobject]@{Name='Test';Domain='example.mil'}
            [pscustomobject]@{
                Filter=New-KNATADAdministrativeAccountFilter -DetectionMode Either -AdministrativeSuffix '.adw' -PersonalTitle Resource -SearchText 'Test'
                Result=ConvertTo-KNATADAdministrativeAccountResult -Row ([ordered]@{displayName=@('Test Admin');sAMAccountName=@('test.adw');personalTitle=@('Resource');userAccountControl=@([int64]512)}) -DomainProfile $profile -AdministrativeSuffix '.adw' -PersonalTitle Resource
            }
        }
        ($state.Filter -match 'sAMAccountName=\*\.adw') | Should Be $true
        $state.Result.PSObject.TypeNames[0] | Should Be 'KNAT.AD.AdministrativeAccountResult'
        @($state.Result.DetectionReasons).Count | Should Be 2
    }
    It 'builds and converts organizational mailbox records' {
        $state=& $script:Module {
            $profile=[pscustomobject]@{Name='Test';Domain='example.mil'}
            [pscustomobject]@{
                Filter=New-KNATADOrganizationalMailboxFilter -DisplayName 'Unit Box' -Enabled $true
                Result=ConvertTo-KNATADOrganizationalMailboxResult -Row ([ordered]@{displayName=@('Unit Box');employeeType=@('G');mail=@('unit@example.mil');userAccountControl=@([int64]512);msExchDelegateListLink=@('CN=A,DC=x','CN=B,DC=x')}) -DomainProfile $profile
            }
        }
        ($state.Filter -match 'employeeType=G') | Should Be $true
        $state.Result.PSObject.TypeNames[0] | Should Be 'KNAT.AD.OrganizationalMailboxResult'
        $state.Result.DelegateCount | Should Be 2
    }

    It 'parses LDAP GeneralizedTime as UTC and treats FILETIME 0 and the maximum as never' {
        $state = & $script:Module {
            [pscustomobject]@{
                Generalized       = ConvertTo-KNATADDateTime -Value '20240115083000.0Z'
                GeneralizedBytes  = ConvertTo-KNATADDateTime -Value ([System.Text.Encoding]::UTF8.GetBytes('20240115083000.0Z'))
                GeneralizedOffset = ConvertTo-KNATADDateTime -Value '20240115083000.0-0500'
                InvalidMonth      = ConvertTo-KNATADDateTime -Value '20241315083000.0Z'
                ZeroInteger       = ConvertTo-KNATADDateTime -Value ([int64]0)
                ZeroText          = ConvertTo-KNATADDateTime -Value '0'
                ZeroBytes         = ConvertTo-KNATADDateTime -Value ([System.Text.Encoding]::UTF8.GetBytes('0'))
                NeverInteger      = ConvertTo-KNATADDateTime -Value ([int64]::MaxValue)
                NeverText         = ConvertTo-KNATADDateTime -Value '9223372036854775807'
                FileTime          = ConvertTo-KNATADDateTime -Value ([int64]133500000000000000)
                FileTimeText      = ConvertTo-KNATADDateTime -Value '133500000000000000'
                DateTime          = ConvertTo-KNATADDateTime -Value ([datetime]'2024-01-01T08:00:00')
                AccountExpires    = ConvertTo-KNATADDisplayValue -Name 'accountExpires' -Value ([int64]0)
                PasswordLastSet   = ConvertTo-KNATADDisplayValue -Name 'pwdLastSet' -Value '0'
            }
        }
        $invariant = [System.Globalization.CultureInfo]::InvariantCulture
        ($state.Generalized -is [datetime]) | Should Be $true
        $state.Generalized.Kind | Should Be ([System.DateTimeKind]::Utc)
        $state.Generalized.ToString('yyyy-MM-dd HH:mm:ss', $invariant) | Should BeExactly '2024-01-15 08:30:00'
        $state.GeneralizedBytes | Should Be $state.Generalized
        $state.GeneralizedOffset.ToString('yyyy-MM-dd HH:mm:ss', $invariant) | Should BeExactly '2024-01-15 13:30:00'
        $state.InvalidMonth | Should BeNullOrEmpty
        $state.ZeroInteger | Should BeNullOrEmpty
        $state.ZeroText | Should BeNullOrEmpty
        $state.ZeroBytes | Should BeNullOrEmpty
        $state.NeverInteger | Should BeNullOrEmpty
        $state.NeverText | Should BeNullOrEmpty
        $state.FileTime | Should Be ([datetime]::FromFileTimeUtc(133500000000000000))
        $state.FileTimeText | Should Be ([datetime]::FromFileTimeUtc(133500000000000000))
        $state.DateTime | Should Be ([datetime]'2024-01-01T08:00:00')
        $state.AccountExpires | Should BeNullOrEmpty
        $state.PasswordLastSet | Should BeNullOrEmpty
    }

    Context 'Native LDAP results built like LdapConnection results' {
        Mock -ModuleName KNAT Get-KNATADProviderState {
            @([pscustomobject]@{ Name = 'ActiveDirectoryModule'; Available = $true; Version = $null; Reason = $null },
              [pscustomobject]@{ Name = 'NativeLdap'; Available = $true; Version = $null; Reason = $null })
        }
        Mock -ModuleName KNAT Invoke-KNATADModuleSearch { throw 'The ActiveDirectory module provider must not run in unit tests.' }
        Mock -ModuleName KNAT New-Object -ParameterFilter { $TypeName -eq 'System.DirectoryServices.Protocols.LdapConnection' } -MockWith { $script:KNATTestLdapConnection }

        It 'decodes text values, keeps binary values and parses dates' {
            # Every byte of this GUID is printable ASCII, so reading it as text would corrupt it.
            $guid = New-Object guid -ArgumentList (, [byte[]](0x41..0x50))
            $entry = New-KNATTestLdapEntry -DistinguishedName 'CN=John Smith,OU=Users,DC=example,DC=mil' -Attributes ([ordered]@{
                distinguishedName = 'CN=John Smith,OU=Users,DC=example,DC=mil'
                objectGUID = @(, $guid.ToByteArray())
                displayName = 'John Smith'
                cn = 'John Smith'
                sAMAccountName = 'jsmith'
                userAccountControl = '512'
                whenCreated = '20240115083000.0Z'
                whenChanged = '20241201120000.0Z'
                lastLogonTimestamp = '133500000000000000'
            })
            $connection = Set-KNATTestLdapConnection -Response (New-KNATTestLdapResponse -Entries @($entry))
            $result = Find-KNATADUser -SamAccountName 'jsmith' -Provider NativeLdap -Configuration (New-KNATTestDirectoryConfiguration)
            $result.Provider | Should BeExactly 'NativeLdap'
            $result.ResultCount | Should Be 1
            $user = $result.Items[0]
            $user.DisplayName | Should BeExactly 'John Smith'
            $user.SamAccountName | Should BeExactly 'jsmith'
            $user.Enabled | Should Be $true
            $user.ObjectGuid | Should Be $guid
            $user.Created.Kind | Should Be ([System.DateTimeKind]::Utc)
            $user.Created.ToString('yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture) | Should BeExactly '2024-01-15 08:30:00'
            $user.LastLogonDate | Should Be ([datetime]::FromFileTimeUtc(133500000000000000))
            $connection.Requests.Count | Should Be 1
            $connection.Requests[0].Controls.Count | Should Be 1
            $connection.Disposed | Should Be $true
            Assert-MockCalled -ModuleName KNAT New-Object -ParameterFilter { $TypeName -eq 'System.DirectoryServices.Protocols.LdapConnection' } -Times 1 -Exactly -Scope It
        }
        It 'resolves a user detail from a single native entry' {
            $sid = [byte[]](1,5,0,0,0,0,0,5,21,0,0,0,1,0,0,0,2,0,0,0,3,0,0,0,80,4,0,0)
            $entry = New-KNATTestLdapEntry -DistinguishedName 'CN=John Smith,OU=Users,DC=example,DC=mil' -Attributes ([ordered]@{
                distinguishedName = 'CN=John Smith,OU=Users,DC=example,DC=mil'
                cn = 'John Smith'
                sAMAccountName = 'jsmith'
                userAccountControl = '512'
                whenCreated = '20240115083000.0Z'
                objectSid = @(, $sid)
                memberOf = @('CN=G1,OU=Groups,DC=example,DC=mil', 'CN=G2,OU=Groups,DC=example,DC=mil')
            })
            $null = Set-KNATTestLdapConnection -Response (New-KNATTestLdapResponse -Entries @($entry))
            $detail = Get-KNATADUserDetail -Identity 'jsmith' -Provider NativeLdap -Configuration (New-KNATTestDirectoryConfiguration)
            $detail.Name | Should BeExactly 'John Smith'
            $detail.SamAccountName | Should BeExactly 'jsmith'
            $detail.Enabled | Should Be $true
            ($detail.Attributes['whenCreated'] -is [datetime]) | Should Be $true
            $detail.Attributes['objectSid'].ValueType | Should BeExactly 'Binary'
            $detail.Attributes['objectSid'].Length | Should Be 28
            @($detail.Attributes['memberOf']).Count | Should Be 2
            @($detail.TruncatedAttributes).Count | Should Be 0
        }
        It 'returns no row when the server returns no entry' {
            $null = Set-KNATTestLdapConnection -Response (New-KNATTestLdapResponse -Entries @())
            $configuration = New-KNATTestDirectoryConfiguration
            $result = Find-KNATADUser -SamAccountName 'nobody' -Provider NativeLdap -Configuration $configuration
            $result.ResultCount | Should Be 0
            @($result.Items).Count | Should Be 0
            $result.Truncated | Should Be $false
            { Get-KNATADUserDetail -Identity 'nobody' -Provider NativeLdap -Configuration $configuration } | Should Throw 'was not found'
        }
        It 'uses the first range of an attribute that exceeds the server value limit' {
            $partial = New-KNATTestLdapEntry -DistinguishedName 'CN=Big Group,OU=Groups,DC=example,DC=mil' -Attributes ([ordered]@{
                cn = 'Big Group'
                'member;range=0-1' = @('CN=U1,OU=Users,DC=example,DC=mil', 'CN=U2,OU=Users,DC=example,DC=mil')
            })
            $complete = New-KNATTestLdapEntry -DistinguishedName 'CN=Small Group,OU=Groups,DC=example,DC=mil' -Attributes ([ordered]@{
                cn = 'Small Group'
                'member;range=0-*' = @('CN=U3,OU=Users,DC=example,DC=mil')
            })
            $null = Set-KNATTestLdapConnection -Response (New-KNATTestLdapResponse -Entries @($partial, $complete))
            $rows = @(& $script:Module {
                $domainProfile = [pscustomobject]@{ Server = 'dc.example.invalid'; SearchBase = 'DC=example,DC=mil'; ClientTimeoutSeconds = 30; ServerTimeLimitSeconds = 20 }
                Invoke-KNATNativeLdapSearch -DomainProfile $domainProfile -LdapFilter '(objectClass=group)' -Properties @('cn', 'member') -SizeLimit 3
            })
            $rows.Count | Should Be 2
            @($rows[0]['cn']) -join ',' | Should BeExactly 'Big Group'
            @($rows[0]['member']).Count | Should Be 2
            (@($rows[0]['KNAT.PartialAttributes']) -join ',') | Should BeExactly 'member'
            @($rows[1]['member']).Count | Should Be 1
            $rows[1].Contains('KNAT.PartialAttributes') | Should Be $false
        }
    }

    Context 'search responses built from native rows' {
        Mock -ModuleName KNAT Get-KNATADProviderState {
            @([pscustomobject]@{ Name = 'ActiveDirectoryModule'; Available = $true; Version = $null; Reason = $null },
              [pscustomobject]@{ Name = 'NativeLdap'; Available = $true; Version = $null; Reason = $null })
        }
        Mock -ModuleName KNAT Invoke-KNATADModuleSearch { throw 'The ActiveDirectory module provider must not run in unit tests.' }
        Mock -ModuleName KNAT Invoke-KNATNativeLdapSearch { $script:KNATTestNativeRows }

        It 'warns when a native row carries only part of an attribute' {
            $state = & $script:Module {
                $domainProfile = [pscustomobject]@{ Name = 'Test'; Domain = 'example.mil'; Server = 'dc.example.invalid'; SearchBase = 'DC=example,DC=mil'; PreferredProvider = 'NativeLdap'; MaximumResultLimit = 500 }
                $converter = { param ($row, $profileValue) [string](Get-KNATADFirstAttribute $row 'cn') }
                $script:KNATTestNativeRows = @([ordered]@{ cn = @('Big Group'); member = @('CN=U1,DC=example,DC=mil', 'CN=U2,DC=example,DC=mil'); 'KNAT.PartialAttributes' = @('member') })
                $partial = Invoke-KNATADSearch -DomainProfile $domainProfile -LdapFilter '(objectClass=group)' -Properties @('cn', 'member') -Converter $converter -Provider NativeLdap -ResultLimit 10 -ObjectType 'Group'
                $script:KNATTestNativeRows = @([ordered]@{ cn = @('Small Group'); member = @('CN=U3,DC=example,DC=mil') })
                $complete = Invoke-KNATADSearch -DomainProfile $domainProfile -LdapFilter '(objectClass=group)' -Properties @('cn', 'member') -Converter $converter -Provider NativeLdap -ResultLimit 10 -ObjectType 'Group'
                [pscustomobject]@{ Partial = $partial; Complete = $complete }
            }
            $state.Partial.ResultCount | Should Be 1
            ((@($state.Partial.Warnings) -join ' ') -match 'only part of the values of member') | Should Be $true
            $state.Complete.ResultCount | Should Be 1
            @($state.Complete.Warnings).Count | Should Be 0
        }
        It 'rejects a native result that is not a directory row' {
            {
                & $script:Module {
                    $domainProfile = [pscustomobject]@{ Name = 'Test'; Domain = 'example.mil'; Server = 'dc.example.invalid'; SearchBase = 'DC=example,DC=mil'; PreferredProvider = 'NativeLdap'; MaximumResultLimit = 500 }
                    $script:KNATTestNativeRows = @(0, [ordered]@{ cn = @('Group') })
                    Invoke-KNATADSearch -DomainProfile $domainProfile -LdapFilter '(objectClass=group)' -Properties @('cn') -Converter { param ($row, $profileValue) $row } -Provider NativeLdap -ResultLimit 10 -ObjectType 'Group'
                }
            } | Should Throw 'not a directory row'
        }
    }

    Context 'direct group DN resolution without a directory' {
        Mock -ModuleName KNAT Get-KNATADProviderState {
            @([pscustomobject]@{ Name = 'ActiveDirectoryModule'; Available = $true; Version = $null; Reason = $null },
              [pscustomobject]@{ Name = 'NativeLdap'; Available = $true; Version = $null; Reason = $null })
        }
        # A synthetic DirectoryEntry. A '*Restricted*' DN cannot be bound. PowerShell swallows
        # exceptions from script property getters, so the failure is raised here instead.
        Mock -ModuleName KNAT New-Object -ParameterFilter { $TypeName -eq 'System.DirectoryServices.DirectoryEntry' } -MockWith {
            $path = [string]@($ArgumentList)[0]
            $dn = $path.Substring($path.IndexOf('/', 7) + 1)
            if ($dn -like '*Restricted*') { throw 'There is no such object on the server.' }
            $name = $dn -replace '^CN=((?:\\.|[^,\\])+),.*$', '$1'
            [pscustomobject]@{
                Path = $path; NativeObject = 'bound'
                Properties = @{ objectClass = @('top', 'group'); distinguishedName = @($dn); cn = @($name); sAMAccountName = @($name); groupType = @(-2147483646) }
            }
        }

        It 'returns the groups it resolved and the DNs it could not resolve' {
            $state = & $script:Module {
                $domainProfile = [pscustomobject]@{ Name = 'Test'; Domain = 'example.mil'; Server = 'dc.example.invalid'; SearchBase = 'DC=example,DC=mil' }
                $alpha = 'CN=Alpha,OU=Groups,DC=example,DC=mil'
                $bravo = 'CN=Bravo,OU=Groups,DC=example,DC=mil'
                [pscustomobject]@{
                    Mixed = Resolve-KNATADGroupDistinguishedNames -DomainProfile $domainProfile -DistinguishedName @($alpha, 'CN=Restricted Group,OU=Hidden,DC=example,DC=mil', $bravo) -Provider NativeLdap -ResultLimit 500
                    Clean = Resolve-KNATADGroupDistinguishedNames -DomainProfile $domainProfile -DistinguishedName @($alpha, $bravo) -Provider NativeLdap -ResultLimit 500
                    Empty = Resolve-KNATADGroupDistinguishedNames -DomainProfile $domainProfile -DistinguishedName @() -Provider NativeLdap -ResultLimit 500
                }
            }
            (@($state.Mixed.Records | ForEach-Object { $_.Name }) -join ',') | Should BeExactly 'Alpha,Bravo'
            @($state.Mixed.Failures).Count | Should Be 1
            $state.Mixed.Failures[0].DistinguishedName | Should BeExactly 'CN=Restricted Group,OU=Hidden,DC=example,DC=mil'
            ($state.Mixed.Failures[0].Message -match 'Unable to resolve a direct group membership') | Should Be $true
            (@($state.Clean.Records | ForEach-Object { $_.Name }) -join ',') | Should BeExactly 'Alpha,Bravo'
            @($state.Clean.Failures).Count | Should Be 0
            @($state.Empty.Records).Count | Should Be 0
            @($state.Empty.Failures).Count | Should Be 0
        }
    }

    Context 'group membership completeness with synthetic directory data' {
        Mock -ModuleName KNAT Get-KNATADObjectRow {
            $scenario = $script:KNATTestMembership
            $row = [ordered]@{
                distinguishedName = @('CN=Test User,OU=Users,DC=example,DC=mil')
                objectGUID = @()
                objectSid = @('S-1-5-21-1-2-3-1104')
                cn = @('Test User')
                sAMAccountName = @('test.user')
                memberOf = @($scenario.Direct)
                primaryGroupID = @(513)
            }
            if ($scenario.PartialMemberOf) { $row['KNAT.PartialAttributes'] = @('memberOf') }
            [pscustomobject]@{
                Row = $row
                DomainProfile = [pscustomobject]@{ Name = 'Test'; Domain = 'example.mil'; Server = 'dc.example.invalid'; SearchBase = 'DC=example,DC=mil'; MaximumResultLimit = 500 }
                Provider = 'NativeLdap'
            }
        }
        Mock -ModuleName KNAT Resolve-KNATADGroupDistinguishedNames {
            $scenario = $script:KNATTestMembership
            $records = New-Object System.Collections.Generic.List[object]
            $failures = New-Object System.Collections.Generic.List[object]
            foreach ($dn in @($DistinguishedName)) {
                if (($records.Count + $failures.Count) -ge $ResultLimit) { break }
                if (@($scenario.Unresolvable) -contains $dn) {
                    $failures.Add([pscustomobject]@{ DistinguishedName = $dn; Message = "Synthetic bind failure for '$dn'." })
                    continue
                }
                $name = $dn -replace '^CN=((?:\\.|[^,\\])+),.*$', '$1'
                $records.Add([pscustomobject]@{ Name = $name; SamAccountName = $name; DistinguishedName = $dn; ObjectGuid = $null; Category = 'Security'; Scope = 'Global' })
            }
            [pscustomobject]@{ Records = $records.ToArray(); Failures = $failures.ToArray() }
        }
        Mock -ModuleName KNAT Resolve-KNATADGroupSecurityIdentifier {
            [pscustomobject]@{ Name = 'Domain Users'; SamAccountName = 'Domain Users'; DistinguishedName = 'CN=Domain Users,CN=Users,DC=example,DC=mil'; ObjectGuid = $null; Category = 'Security'; Scope = 'Global' }
        }
        # LDAP_MATCHING_RULE_IN_CHAIN: at most ResultLimit groups that contain the search root.
        Mock -ModuleName KNAT Invoke-KNATADSearch {
            $scenario = $script:KNATTestMembership
            $start = $LdapFilter -replace '^\(&\(objectClass=group\)\(member:1\.2\.840\.113556\.1\.4\.1941:=(.+)\)\)$', '$1'
            if (@($scenario.FailingSearches) -contains $start) { throw "Synthetic in-chain search failure for '$start'." }
            $chain = @()
            if ($scenario.Chains.ContainsKey($start)) { $chain = @($scenario.Chains[$start]) }
            $items = @($chain | Select-Object -First $ResultLimit | ForEach-Object {
                $name = $_ -replace '^CN=((?:\\.|[^,\\])+),.*$', '$1'
                [pscustomobject]@{ Name = $name; SamAccountName = $name; DistinguishedName = $_; ObjectGuid = $null; Category = 'Security'; Scope = 'Global' }
            })
            [pscustomobject]@{ Items = $items; Truncated = ($chain.Count -gt $ResultLimit); Provider = 'NativeLdap'; Warnings = @() }
        }

        It 'keeps nested groups that fit in the limit after many direct groups' {
            $direct = @(1..20 | ForEach-Object { 'CN=D{0:00},OU=Groups,DC=example,DC=mil' -f $_ })
            $nested = @(1..15 | ForEach-Object { 'CN=N{0:00},OU=Groups,DC=example,DC=mil' -f $_ })
            Set-KNATTestMembershipScenario -Direct $direct -Chains @{ $testUserDn = @($direct + $nested) }
            $result = Get-KNATADGroupMembership -Identity 'test.user' -MembershipMode Both -ResultLimit 50
            @($result.Memberships | Where-Object { $_.MembershipType -eq 'Direct' }).Count | Should Be 20
            @($result.Memberships | Where-Object { $_.MembershipType -eq 'Nested' }).Count | Should Be 15
            @($result.Memberships | Where-Object { $_.MembershipType -eq 'Primary' }).Count | Should Be 1
            $result.Truncated | Should Be $false
            $result.IsComplete | Should Be $true
            Assert-MockCalled -ModuleName KNAT Invoke-KNATADSearch -ParameterFilter { $ResultLimit -eq 50 } -Times 2 -Exactly -Scope It
        }
        It 'reports truncation when nested groups exceed the limit' {
            $direct = @(1..30 | ForEach-Object { 'CN=D{0:00},OU=Groups,DC=example,DC=mil' -f $_ })
            $nested = @(1..30 | ForEach-Object { 'CN=N{0:00},OU=Groups,DC=example,DC=mil' -f $_ })
            Set-KNATTestMembershipScenario -Direct $direct -Chains @{ $testUserDn = @($direct + $nested) }
            $result = Get-KNATADGroupMembership -Identity 'test.user' -MembershipMode Both -ResultLimit 50
            $result.MembershipCount | Should Be 50
            $result.Truncated | Should Be $true
            $result.IsComplete | Should Be $false
            ((@($result.Warnings) -join ' ') -match 'exceeded the result limit of 50') | Should Be $true
        }
        It 'includes groups that contain the primary group' {
            $g1 = 'CN=G1,OU=Groups,DC=example,DC=mil'
            $g2 = 'CN=G2,OU=Groups,DC=example,DC=mil'
            $builtinUsers = 'CN=Users,CN=Builtin,DC=example,DC=mil'
            Set-KNATTestMembershipScenario -Direct @($g1) -Chains @{ $testUserDn = @($g1, $g2); $testDomainUsersDn = @($builtinUsers) }
            foreach ($mode in @('Both', 'Transitive')) {
                $result = Get-KNATADGroupMembership -Identity 'test.user' -MembershipMode $mode -ResultLimit 500
                @($result.Memberships | Where-Object { $_.DistinguishedName -eq $builtinUsers -and $_.MembershipType -eq 'Nested' }).Count | Should Be 1
                @($result.Memberships | Where-Object { $_.MembershipType -eq 'Primary' }).Count | Should Be 1
                $result.MembershipCount | Should Be 4
                $result.IsComplete | Should Be $true
            }
            Assert-MockCalled -ModuleName KNAT Invoke-KNATADSearch -ParameterFilter { $LdapFilter -like '*:=CN=Domain Users,CN=Users,DC=example,DC=mil))' } -Times 2 -Exactly -Scope It
        }
        It 'searches no group nesting in Direct mode' {
            $g1 = 'CN=G1,OU=Groups,DC=example,DC=mil'
            Set-KNATTestMembershipScenario -Direct @($g1) -Chains @{ $testUserDn = @($g1); $testDomainUsersDn = @('CN=Users,CN=Builtin,DC=example,DC=mil') }
            $result = Get-KNATADGroupMembership -Identity 'test.user' -MembershipMode Direct -ResultLimit 500
            $result.MembershipCount | Should Be 2
            $result.IsComplete | Should Be $true
            Assert-MockCalled -ModuleName KNAT Invoke-KNATADSearch -Times 0 -Exactly -Scope It
        }
        It 'warns instead of failing when the primary-group nesting search fails' {
            $g1 = 'CN=G1,OU=Groups,DC=example,DC=mil'
            $g2 = 'CN=G2,OU=Groups,DC=example,DC=mil'
            Set-KNATTestMembershipScenario -Direct @($g1) -Chains @{ $testUserDn = @($g1, $g2) } -FailingSearches @($testDomainUsersDn)
            $result = Get-KNATADGroupMembership -Identity 'test.user' -MembershipMode Both -ResultLimit 500
            $result.MembershipCount | Should Be 3
            $result.IsComplete | Should Be $false
            ((@($result.Warnings) -join ' ') -match 'Groups that contain the primary group could not be searched') | Should Be $true
        }
        It 'lists an unresolvable direct group by its distinguished name' {
            $g1 = 'CN=G1,OU=Groups,DC=example,DC=mil'
            $g3 = 'CN=G3,OU=Groups,DC=example,DC=mil'
            $restricted = 'CN=Restricted\, Group,OU=Hidden,DC=example,DC=mil'
            Set-KNATTestMembershipScenario -Direct @($g1, $restricted, $g3) -Unresolvable @($restricted) -Chains @{ $testUserDn = @($g1, $g3) }
            $result = Get-KNATADGroupMembership -Identity 'test.user' -MembershipMode Both -ResultLimit 500
            $placeholder = @($result.Memberships | Where-Object { $_.DistinguishedName -eq $restricted })
            $placeholder.Count | Should Be 1
            $placeholder[0].GroupName | Should BeExactly 'Restricted, Group'
            $placeholder[0].MembershipType | Should BeExactly 'Direct'
            $placeholder[0].SamAccountName | Should BeNullOrEmpty
            @($result.Memberships | Where-Object { $_.MembershipType -eq 'Direct' }).Count | Should Be 3
            $result.MembershipCount | Should Be 4
            $result.IsComplete | Should Be $false
            ((@($result.Warnings) -join ' ') -match '1 direct group membership\(s\) could not be resolved') | Should Be $true
        }
        It 'replaces that placeholder when the transitive search returns the group' {
            $g1 = 'CN=G1,OU=Groups,DC=example,DC=mil'
            $g3 = 'CN=G3,OU=Groups,DC=example,DC=mil'
            $restricted = 'CN=Restricted\, Group,OU=Hidden,DC=example,DC=mil'
            Set-KNATTestMembershipScenario -Direct @($g1, $restricted, $g3) -Unresolvable @($restricted) -Chains @{ $testUserDn = @($g1, $restricted, $g3) }
            $result = Get-KNATADGroupMembership -Identity 'test.user' -MembershipMode Both -ResultLimit 500
            $record = @($result.Memberships | Where-Object { $_.DistinguishedName -eq $restricted })
            $record.Count | Should Be 1
            $record[0].MembershipType | Should BeExactly 'Direct'
            $record[0].SamAccountName | Should Not BeNullOrEmpty
            $result.MembershipCount | Should Be 4
            $result.IsComplete | Should Be $true
            @($result.Warnings).Count | Should Be 0
        }
        It 'reports direct memberships as incomplete when memberOf was returned only in part' {
            $g1 = 'CN=G1,OU=Groups,DC=example,DC=mil'
            Set-KNATTestMembershipScenario -Direct @($g1) -Chains @{ $testUserDn = @($g1) } -PartialMemberOf
            $result = Get-KNATADGroupMembership -Identity 'test.user' -MembershipMode Direct -ResultLimit 500
            $result.MembershipCount | Should Be 2
            $result.IsComplete | Should Be $false
            ((@($result.Warnings) -join ' ') -match 'only part of memberOf') | Should Be $true
        }
    }

    Context 'provider selection when a provider is missing from the state' {
        Mock -ModuleName KNAT Get-KNATADProviderState {
            @([pscustomobject]@{ Name = 'ActiveDirectoryModule'; Available = $true; Version = $null; Reason = $null })
        }

        It 'reports an unrecognized provider instead of an index error' {
            { & $script:Module { Select-KNATADProvider -Provider NativeLdap } } | Should Throw 'Provider was not recognized.'
        }

        It 'skips a provider that is missing from the state in Auto mode' {
            $selected = & $script:Module { @(Select-KNATADProvider -Provider Auto -PreferredProvider NativeLdap) }
            ($selected -join ',') | Should BeExactly 'ActiveDirectoryModule'
        }
    }
}

Describe 'KNAT 0.24.0 Active Directory search additions' {
    BeforeAll { $script:Module = Import-Module $moduleManifest -Force -PassThru }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    $withProfiles = [pscustomobject]@{ ActiveDirectory = [pscustomobject]@{
            defaultDomainProfile = ''; defaultProvider = 'Auto'; defaultResultLimit = 100; maximumResultLimit = 500
            serverTimeLimitSeconds = 20; clientTimeoutSeconds = 30
            domainProfiles = @(
                [ordered]@{ name = 'Other'; domain = 'other.example.mil'; searchBase = 'DC=other,DC=example,DC=mil'; enabled = $true },
                [ordered]@{ name = 'Off'; domain = 'off.example.mil'; searchBase = 'DC=off,DC=example,DC=mil'; enabled = $false }) } }

    It 'returns the automatic profile when it is asked for by name, even with profiles configured' {
        Mock -ModuleName KNAT Get-KNATAutomaticADDomain { 'corp.example.test' }
        $domainProfile = & $script:Module { param($c) Get-KNATADDomainProfile -Name 'Automatic' -Configuration $c } $withProfiles
        $domainProfile.Name | Should BeExactly 'Automatic'
        $domainProfile.SearchBase | Should BeExactly 'DC=corp,DC=example,DC=test'
        Mock -ModuleName KNAT Get-KNATAutomaticADDomain { $null }
        { & $script:Module { param($c) Get-KNATADDomainProfile -Name 'Automatic' -Configuration $c } $withProfiles } | Should Throw 'not in a domain'
    }
    It 'lists this computer''s domain and the enabled profiles for the domain picker' {
        Mock -ModuleName KNAT Get-KNATAutomaticADDomain { 'Corp.Example.Test.' }
        $choices = @(& $script:Module { param($c) Get-KNATADDomainChoice -Configuration $c } $withProfiles)
        $choices.Count | Should Be 2
        $choices[0].Name | Should BeExactly 'Automatic'
        $choices[0].Label | Should BeExactly 'corp.example.test (this computer)'
        $choices[0].IsDefault | Should Be $true
        $choices[1].Name | Should BeExactly 'Other'
        $choices[1].Label | Should BeExactly 'Other (other.example.mil)'
        $choices[1].IsDefault | Should Be $false
    }
    It 'selects the configured default domain profile and works outside a domain' {
        Mock -ModuleName KNAT Get-KNATAutomaticADDomain { $null }
        $configuration = [pscustomobject]@{ ActiveDirectory = [pscustomobject]@{
                defaultDomainProfile = 'Other'; domainProfiles = $withProfiles.ActiveDirectory.domainProfiles } }
        $choices = @(& $script:Module { param($c) Get-KNATADDomainChoice -Configuration $c } $configuration)
        $choices.Count | Should Be 1
        $choices[0].Name | Should BeExactly 'Other'
        $choices[0].IsDefault | Should Be $true
        $empty = [pscustomobject]@{ ActiveDirectory = [pscustomobject]@{ defaultDomainProfile = ''; domainProfiles = @() } }
        @(& $script:Module { param($c) Get-KNATADDomainChoice -Configuration $c } $empty).Count | Should Be 0
    }
    It 'searches users by rank with an exact match and by DoD ID alone' {
        $filter = & $script:Module { New-KNATADUserFilter -Rank 'Lt Col' -MatchMode Contains }
        $filter.Contains('(personalTitle=Lt Col)') | Should Be $true
        $filter = & $script:Module { New-KNATADUserFilter -SamAccountName '1234' }
        $filter.Contains('(sAMAccountName=1234*)') | Should Be $true
        { & $script:Module { New-KNATADUserFilter -Rank ' ' } } | Should Throw 'Enter at least one user search criterion.'
    }
    It 'adds IP addresses to computer results only when asked' {
        Mock -ModuleName KNAT Get-KNATADDomainProfile { [pscustomobject]@{ Name = 'Test'; Domain = 'example.mil' } }
        Mock -ModuleName KNAT Invoke-KNATADSearch {
            [pscustomobject]@{ Items = @(
                    [pscustomobject]@{ Name = 'PC01'; DnsHostName = 'pc01.example.mil' },
                    [pscustomobject]@{ Name = 'PC02'; DnsHostName = '' }) }
        }
        Mock -ModuleName KNAT Resolve-KNATComputerIPAddress { if ($HostName -eq 'pc01.example.mil') { '192.0.2.10' } else { '' } }
        $plain = Find-KNATADComputer -Name 'PC'
        $plain.Items[0].PSObject.Properties['IPAddress'] | Should BeNullOrEmpty
        Assert-MockCalled -ModuleName KNAT Resolve-KNATComputerIPAddress -Times 0 -Exactly
        $withIp = Find-KNATADComputer -Name 'PC' -ResolveIPAddress
        $withIp.Items[0].IPAddress | Should BeExactly '192.0.2.10'
        $withIp.Items[1].IPAddress | Should BeExactly ''
        Assert-MockCalled -ModuleName KNAT Resolve-KNATComputerIPAddress -Times 1 -Exactly -ParameterFilter { $HostName -eq 'PC02' }
    }
    It 'reads the FIDI user fields in standard and advanced detail' {
        $standard = @(& $script:Module { Get-KNATADDetailPropertySet -ObjectType User -DetailLevel Standard })
        foreach ($name in @('lastLogon', 'employeeType', 'iaTrainingDate', 'msNPAllowDialin', 'lockoutTime')) {
            ($standard -contains $name) | Should Be $true
        }
        $advanced = @(& $script:Module { Get-KNATADDetailPropertySet -ObjectType User -DetailLevel Advanced })
        foreach ($name in @('mailNickname', 'msExchHomeServerName', 'homeMDB', 'msExchDelegateListBL', 'authOrigBL', 'managedObjects')) {
            ($advanced -contains $name) | Should Be $true
        }
        $computer = @(& $script:Module { Get-KNATADDetailPropertySet -ObjectType Computer -DetailLevel Standard })
        ($computer -contains 'lockoutTime') | Should Be $true
        $lastLogon = & $script:Module { ConvertTo-KNATADDisplayValue -Name 'lastLogon' -Value '133500000000000000' }
        $lastLogon | Should Be ([datetime]::FromFileTimeUtc(133500000000000000))
    }
    It 'finds org mailboxes from Search AD' {
        $filter = & $script:Module { New-KNATADOrganizationalMailboxFilter -DisplayName 'Example Squadron' }
        $filter.Contains('(employeeType=G)') | Should Be $true
    }
}
