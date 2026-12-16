function Test-KNATTarget {
    <#
    .SYNOPSIS
        Performs bounded, read-only capability probes for KNAT targets.

    .DESCRIPTION
        Resolves targets and tests only the capabilities requested by the caller.
        ProbeLevel None performs no network operations. Required defaults to DNS
        when no capability list is supplied. Full tests DNS, ICMP, WSMan, and SMB.
        No alternate credentials or configuration changes are used.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [AllowEmptyCollection()][object[]]$InputObject,
        [ValidateSet('None', 'Required', 'Full')][string]$ProbeLevel = 'Required',
        [ValidateSet('Dns', 'Icmp', 'WSMan', 'Smb')][string[]]$RequiredCapability,
        [ValidateRange(1, 60)][int]$TimeoutSeconds = 10,
        [switch]$AllowIPAddress
    )

    begin {
        $items = New-Object System.Collections.Generic.List[object]
    }
    process {
        foreach ($item in $InputObject) { $items.Add($item) }
    }
    end {
        $targets = @(Resolve-KNATTarget -InputObject $items.ToArray() -AllowIPAddress:$AllowIPAddress)
        $capabilityNames = if ($ProbeLevel -eq 'None') { @() }
        elseif ($ProbeLevel -eq 'Full') { @('Dns', 'Icmp', 'WSMan', 'Smb') }
        elseif ($null -eq $RequiredCapability -or $RequiredCapability.Count -eq 0) { @('Dns') }
        else { @($RequiredCapability | Select-Object -Unique) }

        foreach ($target in $targets) {
            $capabilities = New-Object System.Collections.Generic.List[object]
            foreach ($name in @('Dns', 'Icmp', 'WSMan', 'Smb')) {
                if ($target.ValidationStatus -ne 'Valid') {
                    $capabilities.Add((New-KNATCapabilityResult -Name $name -State 'InvalidTarget' -Reason $target.ValidationMessage))
                    continue
                }
                if ($capabilityNames -notcontains $name) {
                    $state = if ($ProbeLevel -eq 'None') { 'NotTested' } else { 'NotRequired' }
                    $capabilities.Add((New-KNATCapabilityResult -Name $name -State $state))
                    continue
                }

                switch ($name) {
                    'Dns' { $capabilities.Add((Test-KNATDnsCapability -Target $target -TimeoutMilliseconds ($TimeoutSeconds * 1000))) }
                    'Icmp' { $capabilities.Add((Test-KNATIcmpCapability -Target $target -TimeoutMilliseconds ($TimeoutSeconds * 1000))) }
                    'WSMan' { $capabilities.Add((Test-KNATWSManCapability -Target $target -TimeoutMilliseconds ($TimeoutSeconds * 1000))) }
                    'Smb' { $capabilities.Add((Test-KNATSmbCapability -Target $target -TimeoutMilliseconds ($TimeoutSeconds * 1000))) }
                }
            }
            New-KNATTargetCapability -Target $target -ProbeLevel $ProbeLevel -Capabilities $capabilities.ToArray()
        }
    }
}
