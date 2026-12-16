function Read-KNATOperationRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path
    )

    $record = Read-KNATJsonFile -Path $Path
    return ConvertFrom-KNATOperationStorageRecord -Record ([pscustomobject]$record)
}
