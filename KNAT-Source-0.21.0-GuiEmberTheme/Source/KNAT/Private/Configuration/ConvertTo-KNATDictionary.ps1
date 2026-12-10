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

    if ($InputObject -is [pscustomobject]) {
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
