function Merge-KNATConfigurationData {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$DefaultConfiguration,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$OverrideConfiguration,

        [string]$PropertyPath = ''
    )

    $result = [ordered]@{}
    foreach ($key in $DefaultConfiguration.Keys) {
        $defaultValue = $DefaultConfiguration[$key]
        $currentPath = if ([string]::IsNullOrEmpty($PropertyPath)) {
            [string]$key
        }
        else {
            "$PropertyPath.$key"
        }

        if (-not $OverrideConfiguration.Contains($key)) {
            $result[$key] = ConvertTo-KNATDictionary -InputObject $defaultValue
            continue
        }

        $overrideValue = $OverrideConfiguration[$key]
        if ($defaultValue -is [System.Collections.IDictionary]) {
            if ($overrideValue -isnot [System.Collections.IDictionary]) {
                throw "Configuration property '$currentPath' must be an object."
            }

            $result[$key] = Merge-KNATConfigurationData `
                -DefaultConfiguration $defaultValue `
                -OverrideConfiguration $overrideValue `
                -PropertyPath $currentPath
        }
        else {
            $result[$key] = ConvertTo-KNATDictionary -InputObject $overrideValue
        }
    }

    foreach ($key in $OverrideConfiguration.Keys) {
        if (-not $DefaultConfiguration.Contains($key)) {
            $unknownPath = if ([string]::IsNullOrEmpty($PropertyPath)) {
                [string]$key
            }
            else {
                "$PropertyPath.$key"
            }
            throw "Unknown configuration property '$unknownPath'."
        }
    }

    return $result
}
