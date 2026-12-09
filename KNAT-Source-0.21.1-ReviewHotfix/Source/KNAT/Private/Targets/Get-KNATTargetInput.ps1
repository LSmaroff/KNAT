function Get-KNATTargetInput {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][AllowNull()][object]$InputObject,
        [int]$InputIndex = 0,
        [string]$InputSource = 'Direct',
        [AllowNull()][string]$InputPath,
        [AllowNull()][object]$RowNumber
    )

    $inputValue = $null
    $metadata = [ordered]@{}
    if ($InputObject -is [string] -or $InputObject -is [char]) {
        $inputValue = [string]$InputObject
    }
    elseif ($null -ne $InputObject) {
        foreach ($propertyName in @('ComputerName', 'DnsHostName', 'Name')) {
            $property = $InputObject.PSObject.Properties[$propertyName]
            if ($null -ne $property -and
                -not [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                $inputValue = [string]$property.Value
                break
            }
        }
        foreach ($property in $InputObject.PSObject.Properties) {
            if ($property.MemberType -ne [System.Management.Automation.PSMemberTypes]::NoteProperty -and
                $property.MemberType -ne [System.Management.Automation.PSMemberTypes]::Property) {
                continue
            }
            if ($property.Name -notin @('ComputerName', 'DnsHostName', 'Name')) {
                $metadata[$property.Name] = $property.Value
            }
        }
        if ($null -eq $RowNumber -and $null -ne $InputObject.PSObject.Properties['RowNumber']) {
            $RowNumber = $InputObject.RowNumber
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
