function Resolve-KNATADGroupSecurityIdentifier {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$DomainProfile,
        [Parameter(Mandatory)][ValidatePattern('^S-\d+-\d+(?:-\d+)+$')][string]$SecurityIdentifier,
        [ValidateSet('Auto','ActiveDirectoryModule','NativeLdap')][string]$Provider='Auto'
    )

    $properties=@(
        'distinguishedName','objectGUID','cn','displayName','sAMAccountName',
        'groupType','mail','managedBy','description','whenCreated','whenChanged'
    )
    $providers=@(Select-KNATADProvider -Provider $Provider)
    $providerErrors=New-Object System.Collections.Generic.List[string]

    foreach ($candidate in $providers) {
        $entry=$null
        try {
            if ($candidate -eq 'ActiveDirectoryModule') {
                Import-Module ActiveDirectory -ErrorAction Stop
                $row=Get-ADGroup -Identity $SecurityIdentifier -Server $DomainProfile.Server `
                    -Properties $properties -ErrorAction Stop
                return ConvertTo-KNATADGroupSearchResult -Row $row -DomainProfile $DomainProfile
            }

            Add-Type -AssemblyName System.DirectoryServices -ErrorAction Stop
            # primaryGroupToken is a constructed attribute and some DCs reject an
            # equality filter against it. ADSI supports an exact object bind by SID.
            $path='LDAP://{0}/<SID={1}>' -f $DomainProfile.Server,$SecurityIdentifier
            $entry=New-Object System.DirectoryServices.DirectoryEntry($path)
            $null=$entry.NativeObject

            $classes=@($entry.Properties['objectClass'] | ForEach-Object {[string]$_})
            if (@($classes | Where-Object { $_ -eq 'group' }).Count -eq 0) {
                throw "Directory object '$SecurityIdentifier' is not a group."
            }

            $row=[ordered]@{}
            foreach ($property in $properties) {
                $values=New-Object System.Collections.Generic.List[object]
                foreach ($item in $entry.Properties[$property]) { $values.Add($item) }
                $row[$property]=$values.ToArray()
            }
            return ConvertTo-KNATADGroupSearchResult -Row $row -DomainProfile $DomainProfile
        }
        catch {
            $providerErrors.Add("Provider $candidate failed for SID '$SecurityIdentifier'. $($_.Exception.Message)")
            if ($Provider -ne 'Auto') { throw }
        }
        finally {
            if ($null -ne $entry) { $entry.Dispose() }
        }
    }
    throw ('Unable to resolve the primary group by SID. ' + ($providerErrors -join ' '))
}
