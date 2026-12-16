function ConvertTo-KNATLogonEventRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Event,
        [Parameter(Mandatory)][System.Collections.IDictionary]$EventTypeMap,
        [bool]$InteractiveOnly = $false
    )

    $eventTypeName = $null
    foreach ($entry in $EventTypeMap.GetEnumerator()) {
        if ([int]$entry.Value -eq [int]$Event.Id) {
            $eventTypeName = [string]$entry.Key
            break
        }
    }

    $logonType = $null
    $logonTypeValue = Get-KNATEventDataValue -EventData $Event.EventData -Name 'LogonType'
    if ($null -ne $logonTypeValue) {
        $parsedLogonType = 0
        if ([int]::TryParse([string]$logonTypeValue, [ref]$parsedLogonType)) {
            $logonType = $parsedLogonType
        }
    }
    if ($InteractiveOnly -and $null -ne $logonType -and $logonType -notin @(2, 7, 10, 11)) {
        return $null
    }

    $record = [pscustomobject]@{
        ComputerName          = [string]$Event.ComputerName
        TimeCreated           = $Event.TimeCreated
        RecordId              = $Event.RecordId
        EventId               = [int]$Event.Id
        EventType             = $eventTypeName
        TargetUserName        = Get-KNATEventDataValue -EventData $Event.EventData -Name 'TargetUserName'
        TargetDomainName      = Get-KNATEventDataValue -EventData $Event.EventData -Name 'TargetDomainName'
        SubjectUserName       = Get-KNATEventDataValue -EventData $Event.EventData -Name 'SubjectUserName'
        SubjectDomainName     = Get-KNATEventDataValue -EventData $Event.EventData -Name 'SubjectDomainName'
        LogonType             = $logonType
        WorkstationName       = Get-KNATEventDataValue -EventData $Event.EventData -Name 'WorkstationName'
        IpAddress             = Get-KNATEventDataValue -EventData $Event.EventData -Name 'IpAddress'
        IpPort                = Get-KNATEventDataValue -EventData $Event.EventData -Name 'IpPort'
        ProcessName           = Get-KNATEventDataValue -EventData $Event.EventData -Name 'ProcessName'
        AuthenticationPackage = Get-KNATEventDataValue -EventData $Event.EventData -Name 'AuthenticationPackageName'
        Message               = $Event.Message
    }
    $record.PSObject.TypeNames.Insert(0, 'KNAT.LogonEventRecord')
    return $record
}
