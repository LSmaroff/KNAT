function Get-KNATADProviderState {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param ()

    $adModule = Get-Module -ListAvailable -Name ActiveDirectory -ErrorAction SilentlyContinue |
        Sort-Object Version -Descending | Select-Object -First 1
    $nativeAvailable = $false
    $nativeReason = $null
    try {
        Add-Type -AssemblyName System.DirectoryServices -ErrorAction Stop
        $nativeAvailable = $true
    }
    catch { $nativeReason = $_.Exception.Message }

    $providers = @(
        [pscustomobject]@{
            Name = 'ActiveDirectoryModule'; Available = ($null -ne $adModule)
            Version = if ($null -eq $adModule) { $null } else { $adModule.Version }
            Reason = if ($null -eq $adModule) { 'The ActiveDirectory module is not installed.' } else { $null }
        },
        [pscustomobject]@{
            Name = 'NativeLdap'; Available = $nativeAvailable; Version = $null
            Reason = $nativeReason
        }
    )
    foreach ($provider in $providers) { $provider.PSObject.TypeNames.Insert(0, 'KNAT.AD.Provider') }
    return $providers
}
