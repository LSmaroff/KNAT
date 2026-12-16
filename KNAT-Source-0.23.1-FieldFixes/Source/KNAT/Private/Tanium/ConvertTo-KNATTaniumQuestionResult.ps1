function ConvertTo-KNATTaniumQuestionResult {
    <#
    .SYNOPSIS
        Builds the KNAT.Tanium.QuestionResult row for one input name of a live question.

    .DESCRIPTION
        With -Node (an endpoints node that answered): Status Responded, TaniumName and
        ComputerId from the node, and Readings from sensorReadings. sensorReadings is read as an
        object with a columns list (as in the guide's examples) or as a list of such objects;
        each column becomes [pscustomobject]@{ Column; Values }. ValueText joins them as
        "Column: v1; v2" separated by " / " for table views.
        Without -Node: Status NoResponse or Cancelled with no readings.
        -CollectionInfo is the last collectionInfo object of the collection (may be $null).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [guid]$OperationId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InputName,

        [Parameter(Mandatory)]
        [ValidateSet('Responded', 'NoResponse', 'Cancelled')]
        [string]$Status,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Sensor,

        [AllowNull()]
        [object]$Node,

        [AllowNull()]
        [object]$CollectionInfo,

        [bool]$TimedOut = $false,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ServerHost,

        [Parameter(Mandatory)]
        [datetimeoffset]$RetrievedAt
    )

    $readings = New-Object System.Collections.Generic.List[object]
    if ($null -ne $Node) {
        foreach ($reading in @(Get-KNATTaniumJsonValue -InputObject $Node -Path 'sensorReadings')) {
            foreach ($column in @(Get-KNATTaniumJsonValue -InputObject $reading -Path 'columns')) {
                if ($null -eq $column) {
                    continue
                }
                $columnName = Get-KNATTaniumJsonValue -InputObject $column -Path 'name'
                $values = [string[]]@(
                    foreach ($value in @(Get-KNATTaniumJsonValue -InputObject $column -Path 'values')) {
                        if ($null -ne $value) { [string]$value }
                    }
                )
                $readings.Add([pscustomobject]@{
                        Column = if ($null -eq $columnName) { $Sensor } else { [string]$columnName }
                        Values = $values
                    })
            }
        }
    }
    $valueText = (@(
            foreach ($reading in $readings) {
                '{0}: {1}' -f $reading.Column, (@($reading.Values) -join '; ')
            }
        ) -join ' / ')

    $readNumber = {
        param ([string]$Path)
        $value = Get-KNATTaniumJsonValue -InputObject $CollectionInfo -Path $Path
        if ($null -eq $value -or $value -is [string] -or $value -is [bool]) {
            return $null
        }
        return $value
    }
    $success = Get-KNATTaniumJsonValue -InputObject $CollectionInfo -Path 'success'
    $taniumName = Get-KNATTaniumJsonValue -InputObject $Node -Path 'name'
    $computerId = Get-KNATTaniumJsonValue -InputObject $Node -Path 'computerID'

    $result = [pscustomobject]@{
        SchemaVersion       = '1.0'
        OperationId         = $OperationId
        ComputerName        = $InputName
        TaniumName          = if ($null -eq $taniumName) { $null } else { [string]$taniumName }
        ComputerId          = if ($null -eq $computerId) { $null } else { [string]$computerId }
        Status              = $Status
        Sensor              = $Sensor
        Readings            = $readings.ToArray()
        ValueText           = $valueText
        CollectionComplete  = ($success -is [bool] -and $success)
        TimedOut            = [bool]$TimedOut
        ExpectedTotal       = & $readNumber 'expectedTotal'
        RespondedTotal      = & $readNumber 'respondedTotal'
        RespondedPercentage = & $readNumber 'respondedPercentage'
        Server              = $ServerHost
        RetrievedAt         = $RetrievedAt
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.QuestionResult')
    return $result
}
