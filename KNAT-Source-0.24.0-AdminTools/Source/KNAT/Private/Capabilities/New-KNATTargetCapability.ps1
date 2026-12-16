function New-KNATTargetCapability {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [Parameter(Mandatory)][ValidateSet('None', 'Required', 'Full')][string]$ProbeLevel,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Capabilities
    )

    $tested = @($Capabilities | Where-Object { $_.State -notin @('NotTested', 'NotRequired') })
    $available = @($tested | Where-Object Available)
    $state = if ($Target.ValidationStatus -ne 'Valid') { 'InvalidTarget' }
    elseif ($tested.Count -eq 0) { 'NotTested' }
    elseif ($available.Count -eq $tested.Count) { 'Available' }
    elseif ($available.Count -gt 0) { 'Partial' }
    else { 'Unavailable' }

    $result = [pscustomobject]@{
        SchemaVersion     = '1.0'
        Target            = $Target
        ComputerName      = $Target.ComputerName
        ProbeLevel        = $ProbeLevel
        State             = $state
        Available         = ($state -eq 'Available')
        Capabilities      = @($Capabilities)
        AvailableNames    = @($available | Select-Object -ExpandProperty Name)
        UnavailableNames  = @($tested | Where-Object { -not $_.Available } | Select-Object -ExpandProperty Name)
        SelectedTransport = if ($Target.IsLocal) { 'Local' } else { $null }
        CheckedAt         = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.TargetCapability')
    return $result
}
