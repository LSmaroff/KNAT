function Select-KNATADProvider {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [ValidateSet('Auto', 'ActiveDirectoryModule', 'NativeLdap')][string]$Provider = 'Auto',
        [ValidateSet('Auto', 'ActiveDirectoryModule', 'NativeLdap')][string]$PreferredProvider = 'Auto'
    )

    $state = @(Get-KNATADProviderState)
    if ($Provider -ne 'Auto') {
        $selected = $state | Where-Object Name -eq $Provider | Select-Object -First 1
        if ($null -eq $selected -or -not $selected.Available) {
            $reason = if ($null -eq $selected) { 'Provider was not recognized.' } else { $selected.Reason }
            throw "Active Directory provider '$Provider' is unavailable. $reason"
        }
        return ,$Provider
    }

    $available = New-Object System.Collections.Generic.List[string]
    $providerOrder = switch ($PreferredProvider) {
        'NativeLdap' { @('NativeLdap', 'ActiveDirectoryModule') }
        'ActiveDirectoryModule' { @('ActiveDirectoryModule', 'NativeLdap') }
        default { @('NativeLdap', 'ActiveDirectoryModule') }
    }
    foreach ($name in $providerOrder) {
        $candidate = $state | Where-Object Name -eq $name | Select-Object -First 1
        if ($null -ne $candidate -and $candidate.Available) { $available.Add($name) }
    }
    if ($available.Count -eq 0) { throw 'No supported Active Directory read-only provider is available.' }
    return $available.ToArray()
}
