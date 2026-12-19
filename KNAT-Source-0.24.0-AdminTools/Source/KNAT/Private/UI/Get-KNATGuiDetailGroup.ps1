function Get-KNATGuiDetailGroup {
    <#
    .SYNOPSIS
        Sorts the fields of one result row into named groups for the property sheet.
    .DESCRIPTION
        Each field goes into the first group whose pattern matches its property name:
        General, Status, Windows (or Version), Hardware, Usage, Storage, Network, Users and
        accounts, Dates and times, Files and paths, Identifiers, and Record (bookkeeping such
        as the schema version and collection time). Fields that match nothing go to General.
        Empty values are left out. A group that would hold one field is folded into General,
        except Status. Returns objects with Title and Items (Label, Value), in display order.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param ([AllowNull()][object]$Row)
    if ($null -eq $Row -or $Row -isnot [pscustomobject]) { return @() }
    # Patterns are case-sensitive and written for PascalCase; a lower-case first letter (AD
    # attribute names such as whenCreated) is raised before matching. First match wins.
    $rules = @(
        @{ Key = 'General'; Pattern = '^(Name|DisplayName|ComputerName|Description|Title|Comment|Publisher|Type|Kind|Action|Message|Summary|Identity)$' }
        @{ Key = 'Record'; Pattern = '^(SchemaVersion|CollectedAt|CheckedAt|RetrievedAt|Source|Provider|Transport|DurationMs|OperationId|DetailLevel|InventoryState|DirectoryLookup|SourcesChecked|SourcesUnavailable|SignedInUsersKnown|LdapFilter|SearchBase|Server|DomainProfile|QueryCount|TypeName)$|Warnings$' }
        @{ Key = 'Identifiers'; Pattern = 'Guid$|Sid$|^DistinguishedName$|^UUID$|(Process|Session|Setting|KeyProtector|Update)Id$|^(Id|Index|InterfaceIndex|ProductCode|Sha256)$' }
        @{ Key = 'Storage'; Pattern = '^SystemDrive|Free(Bytes|Percent|Space)|^FixedDisks$|Volume|^Disk' }
        @{ Key = 'Network'; Pattern = 'IPAddress|^IPv[46]|^Mac|^Dns|^Dhcp|Gateway|^Subnet|^Domain$|^Client(Name|Address)$|^LinkSpeed|^Interface|^ProtocolType$|^PortName$|^ShareName$|^PhysicalAdapter$' }
        @{ Key = 'Hardware'; Pattern = 'Manufacturer|^Model$|^SerialNumber$|BIOS|Processor|PhysicalMemory|^MemoryModules$|^System(Family|SKU|Type)$|^DriverName$' }
        @{ Key = 'Dates'; Pattern = 'Date|Time$|Timestamp$|^Last|LastSet$|^Uptime|^When(Created|Changed)$|^DaysSince|Expires$' }
        @{ Key = 'Status'; Pattern = '^(Status|State|Severity|Enabled|Reachable|Started|Loaded|Special|Default|Shared|Published|WorkOffline|LockedOut|PasswordNeverExpires|PasswordExpired|DelayedAutoStart|StartMode|StartType|ErrorControl|DesktopInteract|Confidence|Evidence|JobCount)$|^(Is[A-Z]|Accepts|PendingRestart|Lockout)|(State|Status|ExitCode|StatusCode|Configured|Available)$' }
        @{ Key = 'System'; Pattern = '^(OperatingSystem|Caption|ProductName|Edition|Architecture|Locale|Languages|BootDevice|RegisteredOrganization|ReleaseType)$|Version$|Build|^Os[A-Z]|^TimeZone' }
        @{ Key = 'Account'; Pattern = 'User|Account|Owner|^StartName$|Principal|Logon|^Mail|^SignedIn|^ActiveCount$|^(Manager|Department|Office|Company|Organization|Rank|PersonalTitle|EmployeeType|GivenName|Surname|Sn|TelephoneNumber|Mobile|DodId|MemberOf|ManagedObjects)$' }
        @{ Key = 'Usage'; Pattern = '^(WorkingSet|PrivateMemory|EstimatedSize)|Count$|^Priority$' }
        @{ Key = 'Files'; Pattern = 'Path|Location$|Directory$|^CommandLine$|Uninstall|^FolderName$' }
    )
    $order = @('General', 'Status', 'System', 'Hardware', 'Usage', 'Storage', 'Network', 'Account', 'Dates', 'Files', 'Identifiers', 'Record')
    $titles = @{
        General = 'General'; Status = 'Status'; System = 'Version'; Hardware = 'Hardware'; Usage = 'Usage'; Storage = 'Storage'
        Network = 'Network'; Account = 'Users and accounts'; Dates = 'Dates and times'; Files = 'Files and paths'
        Identifiers = 'Identifiers'; Record = 'Record'
    }
    $buckets = @{}
    foreach ($key in $order) { $buckets[$key] = New-Object 'System.Collections.Generic.List[object]' }
    foreach ($property in @($Row.PSObject.Properties)) {
        $text = if ($null -eq $property.Value) { '' } else { [string]$property.Value }
        if ([string]::IsNullOrWhiteSpace($text)) { continue }
        $name = [string]$property.Name
        if ($name -in @('OperatingSystem', 'Caption', 'ProductName', 'OsVersion', 'OsBuild')) { $titles['System'] = 'Windows' }
        $matchName = if ($name.Length -gt 0) { $name.Substring(0, 1).ToUpperInvariant() + $name.Substring(1) } else { $name }
        $groupKey = 'General'
        foreach ($rule in $rules) {
            if ($matchName -cmatch $rule.Pattern) { $groupKey = $rule.Key; break }
        }
        $buckets[$groupKey].Add([pscustomobject]@{ Label = (ConvertTo-KNATGuiFriendlyLabel -Name $name); Value = $text })
    }
    # One field does not earn a card of its own.
    foreach ($key in $order) {
        if ($key -in @('General', 'Status')) { continue }
        if ($buckets[$key].Count -eq 1) {
            $buckets['General'].Add($buckets[$key][0])
            $buckets[$key].Clear()
        }
    }
    $groups = New-Object 'System.Collections.Generic.List[object]'
    foreach ($key in $order) {
        if ($buckets[$key].Count -eq 0) { continue }
        $groups.Add([pscustomobject]@{ Title = [string]$titles[$key]; Items = $buckets[$key].ToArray() })
    }
    return $groups.ToArray()
}
