function ConvertTo-KNATGuiDisplayRow {
    <#
    .SYNOPSIS
        Builds flat rows for the shared GUI Table view.
    .DESCRIPTION
        Scalars, dates, GUIDs, and enumerations pass through. Arrays become short
        semicolon-separated text, nested objects become compact JSON, and long text is
        shortened. Every row gets the same columns (the union of all property names in
        first-seen order). The original objects are not changed; JSON view and export keep
        using them.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()][AllowEmptyCollection()][object[]]$InputObject,
        [ValidateRange(40, 4000)][int]$MaximumNestedLength = 300,
        [ValidateRange(40, 20000)][int]$MaximumTextLength = 1000,
        [ValidateRange(1, 200)][int]$MaximumItems = 20,
        [ValidateRange(1, 500)][int]$MaximumColumns = 200
    )

    $shorten = {
        param([AllowNull()][string]$Text, [int]$Limit)
        if ($null -eq $Text) { return $null }
        if ($Text.Length -le $Limit) { return $Text }
        return ($Text.Substring(0, $Limit - 1) + [char]0x2026)
    }
    $isScalar = {
        param([AllowNull()][object]$Value)
        if ($null -eq $Value) { return $true }
        if ($Value -is [string] -or $Value -is [char]) { return $true }
        if ($Value -is [ValueType]) { return $true }
        if ($Value -is [version] -or $Value -is [uri] -or $Value -is [Net.IPAddress]) { return $true }
        # SemanticVersion exists only in PowerShell 6 and later, so compare the type name.
        if ($Value.GetType().FullName -eq 'System.Management.Automation.SemanticVersion') { return $true }
        return $false
    }
    $compactJson = {
        param([AllowNull()][object]$Value)
        try {
            return [string](ConvertTo-Json -InputObject $Value -Depth 3 -Compress -ErrorAction Stop)
        }
        catch {
            return [string]$Value
        }
    }
    $formatValue = {
        param([AllowNull()][object]$Value, [AllowNull()][string]$Name)
        if ($null -eq $Value) { return $null }
        # 0.24.0: sizes, dates, Yes/No, and time spans are shown in a readable form. Only
        # single values are converted (a returned array would be unrolled).
        if ($Value -isnot [string] -and (& $isScalar $Value)) {
            $Value = ConvertTo-KNATGuiFriendlyValue -Name $Name -Value $Value
            if ($null -eq $Value) { return $null }
        }
        if ($Value -is [string]) { return (& $shorten $Value $MaximumTextLength) }
        if (& $isScalar $Value) { return $Value }
        if ($Value -is [byte[]]) { return ('byte[{0}]' -f $Value.Length) }
        if ($Value -is [Collections.IEnumerable] -and $Value -isnot [Collections.IDictionary]) {
            $parts = New-Object 'System.Collections.Generic.List[string]'
            $total = 0
            foreach ($element in $Value) {
                $total++
                if ($parts.Count -ge $MaximumItems) { continue }
                if ($null -eq $element) {
                    $parts.Add('')
                }
                elseif (& $isScalar $element) {
                    $parts.Add([string]$element)
                }
                else {
                    $parts.Add((& $compactJson $element))
                }
            }
            $text = $parts.ToArray() -join '; '
            if ($total -gt $parts.Count) {
                $text = '{0} (+{1} more)' -f $text, ($total - $parts.Count)
            }
            return (& $shorten $text $MaximumNestedLength)
        }
        return (& $shorten (& $compactJson $Value) $MaximumNestedLength)
    }

    $sourceRows = New-Object 'System.Collections.Generic.List[object]'
    $columns = New-Object 'System.Collections.Generic.List[string]'
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($item in @($InputObject)) {
        if ($null -eq $item) { continue }
        $values = [ordered]@{}
        if (& $isScalar $item) {
            $values['Value'] = $item
        }
        elseif ($item -is [Collections.IDictionary]) {
            foreach ($key in @($item.Keys)) {
                $values[[string]$key] = $item[$key]
            }
        }
        else {
            foreach ($property in @($item.PSObject.Properties)) {
                if (-not $property.IsGettable) { continue }
                $propertyValue = $null
                try {
                    $propertyValue = $property.Value
                }
                catch {
                    $propertyValue = '(unreadable: {0})' -f $_.Exception.Message
                }
                $values[$property.Name] = $propertyValue
            }
            if ($values.Count -eq 0) {
                $values['Value'] = [string]$item
            }
        }
        foreach ($name in @($values.Keys)) {
            if ($columns.Count -lt $MaximumColumns -and $seen.Add([string]$name)) {
                $columns.Add([string]$name)
            }
        }
        $sourceRows.Add($values)
    }

    foreach ($values in $sourceRows) {
        $row = [ordered]@{}
        foreach ($name in $columns) {
            $row[$name] = if ($values.Contains($name)) { & $formatValue $values[$name] $name } else { $null }
        }
        $displayRow = [pscustomobject]$row
        $displayRow.PSObject.TypeNames.Insert(0, 'KNAT.GuiDisplayRow')
        Write-Output $displayRow
    }
}
