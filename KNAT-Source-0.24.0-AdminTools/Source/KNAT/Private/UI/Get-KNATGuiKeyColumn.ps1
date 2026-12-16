function Get-KNATGuiKeyColumn {
    <#
    .SYNOPSIS
        Chooses the few columns the results table shows when there are several rows.
    .DESCRIPTION
        Keeps the column order of the result, leaves out bookkeeping columns (schema version,
        GUIDs, SIDs, distinguished names, collection times, providers, and long text such as
        descriptions and command lines), columns that are
        empty in every row, and columns that have the same value in every row, and returns at
        most -MaximumColumns names. A status column, when there is one, is always kept. The
        details panel still shows every field.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [AllowEmptyCollection()][object[]]$Rows,
        [AllowNull()][string]$StatusColumn,
        [ValidateRange(1, 50)][int]$MaximumColumns = 6
    )
    $rowList = @($Rows | Where-Object { $null -ne $_ })
    if ($rowList.Count -eq 0) { return @() }
    $noise = @(
        'SchemaVersion', 'ObjectGuid', 'Guid', 'DistinguishedName', 'Sid', 'ObjectSid', 'CollectedAt', 'RetrievedAt',
        'Source', 'Provider', 'Transport', 'DurationMs', 'OperationId', 'Warnings', 'KeyProtectorId', 'Sha256',
        'LdapFilter', 'SearchBase', 'Server', 'DomainProfile', 'QueryCount', 'TypeName', 'RawText', 'UpdateId',
        'Description', 'CommandLine', 'ExecutablePath', 'PathName', 'UninstallString', 'QuietUninstallString', 'Output'
    )
    $names = @($rowList[0].PSObject.Properties | ForEach-Object { $_.Name })
    $chosen = New-Object 'System.Collections.Generic.List[string]'
    if (-not [string]::IsNullOrEmpty($StatusColumn) -and $names -contains $StatusColumn) { $chosen.Add($StatusColumn) }
    foreach ($name in $names) {
        if ($chosen.Count -ge $MaximumColumns) { break }
        if ($chosen.Contains($name) -or $noise -contains $name) { continue }
        $values = @(foreach ($row in $rowList) {
                $property = $row.PSObject.Properties[$name]
                if ($null -ne $property -and $null -ne $property.Value -and [string]$property.Value -ne '') { [string]$property.Value }
            })
        if ($values.Count -eq 0) { continue }
        if ($rowList.Count -gt 1 -and $values.Count -eq $rowList.Count -and @($values | Select-Object -Unique).Count -eq 1) { continue }
        $chosen.Add($name)
    }
    if ($chosen.Count -eq 0) { $chosen.AddRange([string[]]@($names | Select-Object -First $MaximumColumns)) }
    return $chosen.ToArray()
}
