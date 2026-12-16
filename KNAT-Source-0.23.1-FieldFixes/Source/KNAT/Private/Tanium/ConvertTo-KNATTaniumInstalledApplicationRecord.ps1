function ConvertTo-KNATTaniumInstalledApplicationRecord {
    <#
    .SYNOPSIS
        Builds KNAT.Tanium.InstalledApplication records from an endpoint's installedApplications.

    .DESCRIPTION
        Reads name, version and uninstallable from each entry of -Application (the
        installedApplications list of one endpoints node; null entries are skipped). KNAT never
        requests silentUninstallString. Uninstallable stays Boolean when the server sends a
        Boolean, otherwise its text is kept. Records are not sorted here.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Application,

        [Parameter(Mandatory)]
        [guid]$OperationId,

        [AllowNull()]
        [string]$ComputerName,

        [AllowNull()]
        [string]$TaniumId,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ServerHost,

        [Parameter(Mandatory)]
        [datetimeoffset]$RetrievedAt
    )

    foreach ($entry in @($Application)) {
        if ($null -eq $entry) {
            continue
        }
        $name = Get-KNATTaniumJsonValue -InputObject $entry -Path 'name'
        $version = Get-KNATTaniumJsonValue -InputObject $entry -Path 'version'
        $uninstallable = Get-KNATTaniumJsonValue -InputObject $entry -Path 'uninstallable'
        if ($null -ne $uninstallable -and $uninstallable -isnot [bool]) {
            $uninstallable = [string]$uninstallable
        }
        $record = [pscustomobject]@{
            SchemaVersion = '1.0'
            OperationId   = $OperationId
            ComputerName  = $ComputerName
            TaniumId      = $TaniumId
            Name          = if ($null -eq $name) { $null } else { [string]$name }
            Version       = if ($null -eq $version) { $null } else { [string]$version }
            Uninstallable = $uninstallable
            DataSource    = 'TDS'
            Server        = $ServerHost
            RetrievedAt   = $RetrievedAt
        }
        $record.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.InstalledApplication')
        $record
    }
}
