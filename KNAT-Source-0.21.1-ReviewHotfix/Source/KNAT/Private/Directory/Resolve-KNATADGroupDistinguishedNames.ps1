function Resolve-KNATADGroupDistinguishedNames {
    # Returns Records (resolved groups) and Failures (DistinguishedName and Message for each
    # DN that no provider could resolve). One unreadable group must not discard the others.
    [CmdletBinding()][OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$DomainProfile,
        [AllowEmptyCollection()][string[]]$DistinguishedName=@(),
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto',
        [ValidateRange(1,500)][int]$ResultLimit=500
    )

    $unique = New-Object System.Collections.Generic.List[string]
    foreach ($dn in $DistinguishedName) {
        if ([string]::IsNullOrWhiteSpace($dn)) { continue }
        $exists=$false
        foreach ($item in $unique) {
            if ([string]::Equals($item,$dn,[StringComparison]::OrdinalIgnoreCase)) {
                $exists=$true
                break
            }
        }
        if (-not $exists) { $unique.Add($dn) }
    }
    $records=New-Object System.Collections.Generic.List[object]
    $failures=New-Object System.Collections.Generic.List[object]
    if ($unique.Count -eq 0) {
        return [pscustomobject]@{ Records=$records.ToArray(); Failures=$failures.ToArray() }
    }

    $properties=@(
        'distinguishedName','objectGUID','cn','displayName','sAMAccountName',
        'groupType','mail','managedBy','description','whenCreated','whenChanged'
    )
    $providers=@(Select-KNATADProvider -Provider $Provider)

    foreach ($dn in $unique) {
        if (($records.Count + $failures.Count) -ge $ResultLimit) { break }
        $resolved=$null
        $providerErrors=New-Object System.Collections.Generic.List[string]

        foreach ($candidate in $providers) {
            $entry=$null
            try {
                if ($candidate -eq 'ActiveDirectoryModule') {
                    Import-Module ActiveDirectory -ErrorAction Stop
                    $row=Get-ADObject -Identity $dn -Server $DomainProfile.Server `
                        -Properties $properties -ErrorAction Stop
                    if ([string]$row.ObjectClass -ne 'group') {
                        throw "Directory object '$dn' is not a group."
                    }
                    $resolved=ConvertTo-KNATADGroupSearchResult -Row $row -DomainProfile $DomainProfile
                }
                else {
                    Add-Type -AssemblyName System.DirectoryServices -ErrorAction Stop
                    $adsiDistinguishedName=ConvertTo-KNATADsPathDistinguishedName -DistinguishedName $dn
                    $path='LDAP://{0}/{1}' -f $DomainProfile.Server,$adsiDistinguishedName
                    $entry=New-Object System.DirectoryServices.DirectoryEntry($path)
                    $null=$entry.NativeObject
                    $propertyCollection=$entry.Properties
                    if ($null -eq $propertyCollection) {
                        throw "Directory object '$dn' did not expose LDAP properties."
                    }

                    $classes=@($propertyCollection['objectClass'] | ForEach-Object {[string]$_})
                    if (@($classes | Where-Object { $_ -eq 'group' }).Count -eq 0) {
                        throw "Directory object '$dn' is not a group."
                    }

                    $row=[ordered]@{}
                    foreach ($property in $properties) {
                        $values=New-Object System.Collections.Generic.List[object]
                        foreach ($item in $propertyCollection[$property]) { $values.Add($item) }
                        $row[$property]=$values.ToArray()
                    }
                    $resolved=ConvertTo-KNATADGroupSearchResult -Row $row -DomainProfile $DomainProfile
                }
                break
            }
            catch {
                $providerErrors.Add("Provider $candidate failed for '$dn'. $($_.Exception.Message)")
            }
            finally {
                if ($null -ne $entry) {
                    try { ([System.IDisposable]$entry).Dispose() }
                    catch { }
                }
            }
        }

        if ($null -eq $resolved) {
            $failures.Add([pscustomobject]@{
                DistinguishedName=$dn
                Message=('Unable to resolve a direct group membership. ' + ($providerErrors -join ' '))
            })
            continue
        }
        $records.Add($resolved)
    }
    return [pscustomobject]@{ Records=$records.ToArray(); Failures=$failures.ToArray() }
}
