function ConvertTo-KNATTaniumEndpointRecord {
    <#
    .SYNOPSIS
        Builds a KNAT.Tanium.Endpoint record from an endpoints node, or a row for a name without one.

    .DESCRIPTION
        With -Node: a Found row. Every field is read with Get-KNATTaniumJsonValue, so a missing or
        null field becomes $null under strict mode. IsVirtual and IsEncrypted stay Boolean when
        the server sends a Boolean, otherwise their text is kept (endpoint fields can carry
        sensor error text such as "[no results]"). MacAddresses is always an array. FirstSeen and
        LastSeen (eidFirstSeen, eidLastSeen) are UTC [datetimeoffset] values or $null.
        Without -Node: a NotFound, Failed, NotQueried or Cancelled row for -InputName.
        PrimaryUserEmail and LastLoggedInUser are added only with -IncludePrimaryUser.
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
        [ValidateSet('Found', 'NotFound', 'Failed', 'NotQueried', 'Cancelled')]
        [string]$Status,

        [AllowNull()]
        [object]$Node,

        [AllowNull()]
        [string]$MatchType,

        [switch]$IncludePrimaryUser,

        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$UnavailableFields,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ServerHost,

        [Parameter(Mandatory)]
        [datetimeoffset]$RetrievedAt,

        [AllowNull()]
        [string]$ErrorCode,

        [AllowNull()]
        [string]$ErrorMessage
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

    $record = [ordered]@{
        SchemaVersion     = '1.0'
        OperationId       = $OperationId
        InputName         = $InputName
        Status            = $Status
        MatchType         = if ([string]::IsNullOrEmpty($MatchType)) { $null } else { $MatchType }
        TaniumId          = & $readText 'id'
        ComputerId        = & $readText 'computerID'
        Name              = & $readText 'name'
        DomainName        = & $readText 'domainName'
        OperatingSystem   = & $readText 'os.name'
        OsPlatform        = & $readText 'os.platform'
        OsGeneration      = & $readText 'os.generation'
        SerialNumber      = & $readText 'serialNumber'
        Manufacturer      = & $readText 'manufacturer'
        Model             = & $readText 'model'
        ChassisType       = & $readText 'chassisType'
        IsVirtual         = & $readFlag 'isVirtual'
        IsEncrypted       = & $readFlag 'isEncrypted'
        IPAddress         = & $readText 'ipAddress'
        MacAddresses      = [string[]]@(
            foreach ($address in @(Get-KNATTaniumJsonValue -InputObject $Node -Path 'macAddresses')) {
                if ($null -ne $address) { [string]$address }
            }
        )
        FirstSeen         = ConvertTo-KNATTaniumDateTime -Value (Get-KNATTaniumJsonValue -InputObject $Node -Path 'eidFirstSeen')
        LastSeen          = ConvertTo-KNATTaniumDateTime -Value (Get-KNATTaniumJsonValue -InputObject $Node -Path 'eidLastSeen')
    }
    if ($IncludePrimaryUser) {
        $record['PrimaryUserEmail'] = & $readText 'primaryUser.email'
        $record['LastLoggedInUser'] = & $readText 'lastLoggedInUser'
    }
    $record['UnavailableFields'] = [string[]]@($UnavailableFields | Where-Object { -not [string]::IsNullOrEmpty($_) })
    $record['DataSource'] = 'TDS'
    $record['Server'] = $ServerHost
    $record['RetrievedAt'] = $RetrievedAt
    $record['ErrorCode'] = if ([string]::IsNullOrEmpty($ErrorCode)) { $null } else { $ErrorCode }
    $record['ErrorMessage'] = if ([string]::IsNullOrEmpty($ErrorMessage)) { $null } else { Protect-KNATTaniumText -Text $ErrorMessage }

    $result = [pscustomobject]$record
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.Endpoint')
    return $result
}
