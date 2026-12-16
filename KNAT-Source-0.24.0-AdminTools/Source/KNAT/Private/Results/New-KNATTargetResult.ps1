function New-KNATTargetResult {
    [CmdletBinding(DefaultParameterSetName = 'ReadOnly')]
    param (
        [Parameter(Mandatory)]
        [guid]$OperationId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$FunctionName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Target,

        [Parameter(Mandatory, ParameterSetName = 'ReadOnly')]
        [switch]$ReadOnly,

        [Parameter(Mandatory, ParameterSetName = 'StateChanging')]
        [switch]$StateChanging,

        [AllowNull()][string]$OriginalTarget,

        [ValidateSet(
            'LocalComputer', 'HostName', 'FullyQualifiedDomainName',
            'IPAddress', 'Invalid', 'Unknown'
        )]
        [string]$TargetType = 'Unknown',

        [AllowNull()][object]$RowNumber,
        [AllowNull()][string]$Group,
        [bool]$Succeeded = $false,
        [bool]$Changed = $false,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Status,

        [bool]$RestartRequired = $false,

        [ValidateRange(0, [long]::MaxValue)]
        [long]$DurationMs = 0,

        [AllowNull()][string]$Transport,
        [AllowNull()][string]$Provider,
        [AllowNull()][object]$PowerShellVersion = $PSVersionTable.PSVersion,
        [AllowNull()][object]$Data,
        [AllowNull()][object]$Error,
        [datetime]$Timestamp = [datetime]::Now
    )

    if ($OperationId -eq [guid]::Empty) {
        throw 'OperationId cannot be an empty GUID.'
    }

    if ([string]::IsNullOrWhiteSpace($OriginalTarget)) {
        $OriginalTarget = $Target
    }

    $resolvedRowNumber = $null
    if ($null -ne $RowNumber -and -not [string]::IsNullOrWhiteSpace([string]$RowNumber)) {
        $parsedRowNumber = 0
        if (-not [int]::TryParse([string]$RowNumber, [ref]$parsedRowNumber) -or
            $parsedRowNumber -lt 1) {
            throw 'RowNumber must be a positive integer when supplied.'
        }
        $resolvedRowNumber = $parsedRowNumber
    }

    if ($ReadOnly -and $Changed) {
        throw 'A read-only result cannot report Changed as true.'
    }

    if ($null -ne $Error) {
        if ($Error.PSObject.TypeNames -notcontains 'KNAT.ErrorRecord') {
            throw 'Error must be a KNAT.ErrorRecord when supplied.'
        }
        if ($Succeeded) {
            throw 'A successful target result cannot contain an error record.'
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion     = '1.0'
        OperationId       = $OperationId
        Timestamp         = $Timestamp
        Function          = $FunctionName
        Target            = $Target
        OriginalTarget    = $OriginalTarget
        TargetType        = $TargetType
        RowNumber         = $resolvedRowNumber
        Group             = $Group
        ReadOnly          = [bool]$ReadOnly
        StateChanging     = [bool]$StateChanging
        Succeeded         = $Succeeded
        Changed           = $Changed
        Status            = $Status
        RestartRequired   = $RestartRequired
        DurationMs        = $DurationMs
        Transport         = $Transport
        Provider          = $Provider
        PowerShellVersion = $PowerShellVersion
        Data              = $Data
        Error             = $Error
    }

    $result.PSObject.TypeNames.Insert(0, 'KNAT.TargetResult')
    return $result
}
