function Get-KNATADAttributeValues {
    [CmdletBinding()]
    [OutputType([object[]])]
    param (
        [Parameter(Mandatory)][object]$InputObject,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Name
    )

    $value = $null; $found = $false
    if ($InputObject -is [System.Collections.IDictionary]) {
        foreach ($key in $InputObject.Keys) {
            if ([string]::Equals([string]$key, $Name, [StringComparison]::OrdinalIgnoreCase)) {
                $value = $InputObject[$key]; $found = $true; break
            }
        }
    }
    else {
        foreach ($property in $InputObject.PSObject.Properties) {
            if ([string]::Equals($property.Name, $Name, [StringComparison]::OrdinalIgnoreCase)) {
                $value = $property.Value; $found = $true; break
            }
        }
    }
    if (-not $found -or $null -eq $value) { return @() }
    if ($value -is [string] -or $value -is [byte[]] -or $value -isnot [System.Collections.IEnumerable]) {
        return ,$value
    }
    return @($value)
}
