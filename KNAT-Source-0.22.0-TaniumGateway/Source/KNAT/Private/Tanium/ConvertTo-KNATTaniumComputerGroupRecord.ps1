function ConvertTo-KNATTaniumComputerGroupRecord {
    <#
    .SYNOPSIS
        Builds a KNAT.Tanium.ComputerGroup record from a computerGroup node.

    .DESCRIPTION
        Reads id, name, type, filterEnabled, managementRightsEnabled and contentSet.name with
        Get-KNATTaniumJsonValue (missing or null fields become $null). KNAT never requests the
        group expression.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Node,

        [Parameter(Mandatory)]
        [guid]$OperationId,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ServerHost,

        [Parameter(Mandatory)]
        [datetimeoffset]$RetrievedAt
    )

    $readText = {
        param ([string]$Path)
        $value = Get-KNATTaniumJsonValue -InputObject $Node -Path $Path
        if ($null -eq $value) {
            return $null
        }
        return [string]$value
    }
    $readFlag = {
        param ([string]$Path)
        $value = Get-KNATTaniumJsonValue -InputObject $Node -Path $Path
        if ($null -eq $value -or $value -is [bool]) {
            return $value
        }
        return [string]$value
    }

    $record = [pscustomobject]@{
        SchemaVersion           = '1.0'
        OperationId             = $OperationId
        Id                      = & $readText 'id'
        Name                    = & $readText 'name'
        Type                    = & $readText 'type'
        FilterEnabled           = & $readFlag 'filterEnabled'
        ManagementRightsEnabled = & $readFlag 'managementRightsEnabled'
        ContentSet              = & $readText 'contentSet.name'
        Server                  = $ServerHost
        RetrievedAt             = $RetrievedAt
    }
    $record.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.ComputerGroup')
    return $record
}
