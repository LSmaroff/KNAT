#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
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
        ($filter -match 'userAccountControl') | Should Be $true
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
        ($state.UserEnabledOnly -match '!\(userAccountControl') | Should Be $true
        ($state.UserDisabledOnly -match '\(userAccountControl') | Should Be $true
        ($state.ComputerSingle -match '\(cn=PC-01\*\)') | Should Be $true
        ($state.ComputerEnabled -match '!\(userAccountControl') | Should Be $true
        ($state.ComputerDisabled -match '\(userAccountControl') | Should Be $true
        ($state.GroupMailEnabled -match '\(mail=\*\)') | Should Be $true
        ($state.GroupMailDisabled -match '!\(mail=\*\)') | Should Be $true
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
    It 'converts a synthetic object detail with bounded attributes' {
        $state=& $script:Module {
            $guid=[guid]::NewGuid(); $profile=[pscustomobject]@{Name='Test';Domain='example.mil'}
            $row=[ordered]@{cn=@('Test User');displayName=@('Test User');sAMAccountName=@('test.user');distinguishedName=@('CN=Test User,DC=example,DC=mil');objectGUID=@($guid.ToByteArray());userAccountControl=@([int64]512);memberOf=@('CN=A,DC=example,DC=mil','CN=B,DC=example,DC=mil')}
            $resolution=[pscustomobject]@{ObjectType='User';Identity='test.user';Row=$row;DomainProfile=$profile;Provider='Synthetic'}
            $detail=ConvertTo-KNATADObjectDetail -Resolution $resolution -DetailLevel Standard -Properties @('cn','objectGUID','memberOf','userAccountControl')
            [pscustomobject]@{Detail=$detail;Guid=$guid}
        }
        $state.Detail.PSObject.TypeNames[0] | Should Be 'KNAT.AD.ObjectDetail'
        $state.Detail.ObjectGuid | Should Be $state.Guid
        @($state.Detail.Attributes.memberOf).Count | Should Be 2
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
            }
        }
        ($state.Disabled -match 'userAccountControl') | Should Be $true
        ($state.Stale -match 'lastLogonTimestamp<=') | Should Be $true
        ($state.Stale -match '!\(lastLogonTimestamp=\*\)') | Should Be $true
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

}
