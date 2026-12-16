function ConvertTo-KNATGuiJsonValue {
    <#
    .SYNOPSIS
        Prepares one GUI result value for JSON export.

    .DESCRIPTION
        Returns a copy in which every DateTime and DateTimeOffset value, also inside nested
        objects, dictionaries, and collections, is ISO 8601 text with its offset. Windows
        PowerShell 5.1 would otherwise write "\/Date(ms)\/", which drops the offset and reads
        back as UTC; PowerShell 7 already writes the same ISO 8601 text. A collection is
        returned as an array, so one item stays a JSON array. Every other value is returned
        unchanged, so its JSON is the same as before.
    #>
    [CmdletBinding()]
    param (
        [AllowNull()]
        [object]$InputObject,

        [ValidateRange(0, 64)]
        [int]$Depth = 0
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [datetimeoffset] -or $InputObject -is [datetime]) {
        return $InputObject.ToString('o', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    # Deeper values are left as they are; ConvertTo-Json limits the depth it writes.
    if ($Depth -ge 32 -or $InputObject -is [string] -or $InputObject -is [ValueType]) {
        return $InputObject
    }

    if ($InputObject -is [System.Collections.IDictionary]) {
        $dictionary = [ordered]@{}
        foreach ($key in $InputObject.Keys) {
            $dictionary[[string]$key] = ConvertTo-KNATGuiJsonValue -InputObject $InputObject[$key] -Depth ($Depth + 1)
        }
        return $dictionary
    }

    # [pscustomobject] means PSObject, which also matches any PSObject-wrapped array or .NET
    # object; only a real custom object is copied property by property.
    if ($InputObject -is [System.Management.Automation.PSCustomObject]) {
        $properties = [ordered]@{}
        foreach ($property in $InputObject.PSObject.Properties) {
            $properties[$property.Name] = ConvertTo-KNATGuiJsonValue -InputObject $property.Value -Depth ($Depth + 1)
        }
        return [pscustomobject]$properties
    }

    if ($InputObject -is [System.Collections.IEnumerable]) {
        $items = New-Object 'System.Collections.Generic.List[object]'
        foreach ($item in $InputObject) {
            $items.Add((ConvertTo-KNATGuiJsonValue -InputObject $item -Depth ($Depth + 1)))
        }
        return ,$items.ToArray()
    }

    return $InputObject
}
