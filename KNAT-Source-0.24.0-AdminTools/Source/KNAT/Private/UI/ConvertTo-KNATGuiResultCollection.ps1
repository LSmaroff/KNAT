function ConvertTo-KNATGuiResultCollection {
    [CmdletBinding()]
    [OutputType([object[]])]
    param (
        [AllowNull()][AllowEmptyCollection()][object[]]$InputObject
    )

    $collectionProperties = @(
        'Items', 'Memberships', 'Members', 'Comparisons',
        'Applications', 'Connections', 'Adapters', 'Sessions', 'Processes',
        'Services', 'Printers', 'Jobs', 'Volumes', 'Events', 'Profiles'
    )
    foreach ($item in @($InputObject)) {
        if ($null -eq $item) {
            continue
        }

        $candidate = $item
        $dataProperty = $item.PSObject.Properties['Data']
        $succeededProperty = $item.PSObject.Properties['Succeeded']
        if ($null -ne $dataProperty -and $null -ne $dataProperty.Value -and
            ($null -eq $succeededProperty -or [bool]$succeededProperty.Value)) {
            $candidate = $dataProperty.Value
        }

        $expanded = $false
        foreach ($propertyName in $collectionProperties) {
            $property = $candidate.PSObject.Properties[$propertyName]
            if ($null -eq $property) {
                continue
            }

            foreach ($row in @($property.Value)) {
                if ($null -ne $row) {
                    Write-Output $row
                }
            }
            $expanded = $true
            break
        }

        if (-not $expanded) {
            Write-Output $candidate
        }
    }
}
