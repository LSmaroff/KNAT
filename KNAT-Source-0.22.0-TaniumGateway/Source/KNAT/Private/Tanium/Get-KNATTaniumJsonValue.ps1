function Get-KNATTaniumJsonValue {
    <#
    .SYNOPSIS
        Reads a value from parsed Tanium JSON by a dotted path, safely under strict mode.

    .DESCRIPTION
        Walks each segment of -Path (for example 'data.endpoints.edges') with
        PSObject.Properties[...] (or the indexer for a dictionary) and returns $null as soon as a
        segment is missing or null. No dot access on parsed JSON is used anywhere in the Tanium
        code. A list value is returned as PowerShell returns lists from functions (enumerated), so
        callers wrap every list in @().
    #>
    [CmdletBinding()]
    param (
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $node = $InputObject
    foreach ($segment in $Path.Split('.')) {
        if ($null -eq $node) {
            return $null
        }
        if ($node -is [System.Collections.IDictionary]) {
            if (-not $node.Contains($segment)) {
                return $null
            }
            $node = $node[$segment]
            continue
        }
        if ($node -is [string] -or $node -is [System.ValueType] -or $node -is [System.Array]) {
            return $null
        }
        $property = $node.PSObject.Properties[$segment]
        if ($null -eq $property) {
            return $null
        }
        $node = $property.Value
    }
    return $node
}
