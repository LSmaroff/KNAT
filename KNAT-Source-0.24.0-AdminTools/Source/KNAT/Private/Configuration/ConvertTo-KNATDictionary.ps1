function ConvertTo-KNATDictionary {
    [CmdletBinding()]
    param (
        [AllowNull()]
        [object]$InputObject
    )

    if ($null -eq $InputObject) {
        return $null
    }

    if ($InputObject -is [System.Collections.IDictionary]) {
        $dictionary = [ordered]@{}
        foreach ($key in $InputObject.Keys) {
            $dictionary[[string]$key] = ConvertTo-KNATDictionary -InputObject $InputObject[$key]
        }
        return $dictionary
    }

    # [pscustomobject] means PSObject, which also matches any PSObject-wrapped value such as a
    # parsed top-level 'true' or 5, and would turn it into an empty dictionary.
    if ($InputObject -is [System.Management.Automation.PSCustomObject]) {
        $dictionary = [ordered]@{}
        foreach ($property in $InputObject.PSObject.Properties) {
            $dictionary[$property.Name] = ConvertTo-KNATDictionary -InputObject $property.Value
        }
        return $dictionary
    }

    if ($InputObject -is [System.Collections.IEnumerable] -and $InputObject -isnot [string]) {
        $items = @(
            foreach ($item in $InputObject) {
                ConvertTo-KNATDictionary -InputObject $item
            }
        )
        return ,$items
    }

    return $InputObject
}
