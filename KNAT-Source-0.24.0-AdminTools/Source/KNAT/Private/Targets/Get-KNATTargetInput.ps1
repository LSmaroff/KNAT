function Get-KNATTargetInput {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][AllowNull()][object]$InputObject,
        [int]$InputIndex = 0,
        [string]$InputSource = 'Direct',
        [AllowNull()][string]$InputPath,
        [AllowNull()][object]$RowNumber,
        [AllowNull()][string]$IdentityProperty
    )

    $inputValue = $null
    $metadata = [ordered]@{}
    if ($InputObject -is [string] -or $InputObject -is [char]) {
        $inputValue = [string]$InputObject
    }
    elseif ($null -ne $InputObject) {
        if ([string]::IsNullOrEmpty($IdentityProperty)) {
            $identityNames = @('ComputerName', 'DnsHostName', 'Name')
            foreach ($propertyName in $identityNames) {
                $property = $InputObject.PSObject.Properties[$propertyName]
                if ($null -ne $property -and
                    -not [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                    $inputValue = [string]$property.Value
                    break
                }
            }
        }
        else {
            # An explicit identity property (the CSV import's selected column) is the only source of
            # the target name. A blank value stays blank, so it is reported as an empty target rather
            # than replaced by another column.
            $identityNames = @($IdentityProperty)
            $property = $InputObject.PSObject.Properties[$IdentityProperty]
            if ($null -ne $property -and $null -ne $property.Value) {
                $inputValue = [string]$property.Value
            }
        }
        foreach ($property in $InputObject.PSObject.Properties) {
            if ($property.MemberType -ne [System.Management.Automation.PSMemberTypes]::NoteProperty -and
                $property.MemberType -ne [System.Management.Automation.PSMemberTypes]::Property) {
                continue
            }
            if ($property.Name -notin $identityNames) {
                $metadata[$property.Name] = $property.Value
            }
        }
        # A RowNumber property on an input object is used only when it is a positive integer, the
        # same rule New-KNATTargetResult applies. Other values stay in Metadata and do not fail
        # the run later.
        $rowNumberProperty = $InputObject.PSObject.Properties['RowNumber']
        if ($null -eq $RowNumber -and $null -ne $rowNumberProperty) {
            $candidateRowNumber = 0
            if ([int]::TryParse([string]$rowNumberProperty.Value, [ref]$candidateRowNumber) -and
                $candidateRowNumber -ge 1) {
                $RowNumber = $candidateRowNumber
            }
        }
    }

    return [pscustomobject]@{
        InputValue  = $inputValue
        InputIndex  = $InputIndex
        InputSource = $InputSource
        InputPath   = $InputPath
        RowNumber   = $RowNumber
        Metadata    = $metadata
    }
}
