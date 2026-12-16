function New-KNATErrorRecord {
    [CmdletBinding(DefaultParameterSetName = 'Manual')]
    param (
        [Parameter(Mandatory, ParameterSetName = 'FromErrorRecord')]
        [System.Management.Automation.ErrorRecord]$InputErrorRecord,

        [Parameter(Mandatory, ParameterSetName = 'Manual')]
        [Parameter(ParameterSetName = 'FromErrorRecord')]
        [ValidateSet(
            'Validation', 'Configuration', 'NameResolution', 'Connectivity',
            'Authentication', 'Authorization', 'TransportUnavailable',
            'RuntimeUnavailable', 'ModuleUnavailable', 'ProviderUnavailable',
            'CapabilityUnavailable', 'TargetUnavailable', 'NotFound',
            'Conflict', 'PreconditionFailed', 'Timeout', 'Cancelled',
            'OperationFailed', 'VerificationFailed', 'PartialSuccess',
            'RollbackFailed', 'InvalidResponse', 'ApplicationControlBlocked',
            'InternalError'
        )]
        [string]$Category = 'OperationFailed',

        [Parameter(Mandatory, ParameterSetName = 'Manual')]
        [ValidateNotNullOrEmpty()]
        [string]$Summary,

        [AllowNull()][string]$Code,
        [AllowNull()][string]$TechnicalMessage,
        [AllowNull()][string]$ExceptionType,
        [AllowNull()][string]$FullyQualifiedErrorId,
        [AllowNull()][string]$Target,
        [AllowNull()][string]$Transport,
        [AllowNull()][string]$Provider,
        [bool]$Retryable = $false,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$Attempt = 1,

        [datetime]$Timestamp = [datetime]::Now
    )

    if ($PSCmdlet.ParameterSetName -eq 'FromErrorRecord') {
        if ([string]::IsNullOrWhiteSpace($Summary)) {
            $Summary = if ($null -ne $InputErrorRecord.Exception) {
                [string]$InputErrorRecord.Exception.Message
            }
            else {
                [string]$InputErrorRecord
            }
        }

        if ([string]::IsNullOrWhiteSpace($TechnicalMessage)) {
            $TechnicalMessage = [string]$InputErrorRecord
        }
        if ([string]::IsNullOrWhiteSpace($ExceptionType) -and
            $null -ne $InputErrorRecord.Exception) {
            $ExceptionType = $InputErrorRecord.Exception.GetType().FullName
        }
        if ([string]::IsNullOrWhiteSpace($FullyQualifiedErrorId)) {
            $FullyQualifiedErrorId = [string]$InputErrorRecord.FullyQualifiedErrorId
        }
        if ([string]::IsNullOrWhiteSpace($Target) -and
            $null -ne $InputErrorRecord.TargetObject) {
            $Target = [string]$InputErrorRecord.TargetObject
        }
        if ([string]::IsNullOrWhiteSpace($Code) -and
            $null -ne $InputErrorRecord.Exception) {
            $Code = [string]$InputErrorRecord.Exception.HResult
        }
    }

    if ([string]::IsNullOrWhiteSpace($Summary)) {
        throw 'Summary cannot be empty.'
    }

    $result = [pscustomobject]@{
        Category              = $Category
        Code                  = $Code
        Summary               = $Summary
        TechnicalMessage      = $TechnicalMessage
        ExceptionType         = $ExceptionType
        FullyQualifiedErrorId = $FullyQualifiedErrorId
        Target                = $Target
        Transport             = $Transport
        Provider              = $Provider
        Retryable             = $Retryable
        Attempt               = $Attempt
        Timestamp             = $Timestamp
    }

    $result.PSObject.TypeNames.Insert(0, 'KNAT.ErrorRecord')
    return $result
}
