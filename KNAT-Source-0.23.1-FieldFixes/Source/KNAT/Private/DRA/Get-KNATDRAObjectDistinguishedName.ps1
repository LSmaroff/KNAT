function Get-KNATDRAObjectDistinguishedName {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory, ValueFromPipeline)][AllowNull()][object]$InputObject
    )

    process {
        if ($null -eq $InputObject) { return }
        $data = if ($null -ne $InputObject.PSObject.Properties['Data']) { $InputObject.Data } else { $InputObject }
        if ($null -eq $data) { return }
        if ($data -is [System.Collections.IDictionary]) {
            foreach ($key in @($data.Keys)) {
                if (([string]$key) -ieq 'DistinguishedName') {
                    $value = [string]$data[$key]
                    if (-not [string]::IsNullOrWhiteSpace($value)) { return $value.Trim() }
                }
            }
            return
        }
        $property = $data.PSObject.Properties['DistinguishedName']
        if ($null -ne $property -and -not [string]::IsNullOrWhiteSpace([string]$property.Value)) {
            return ([string]$property.Value).Trim()
        }
    }
}
