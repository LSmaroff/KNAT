function New-KNATTaniumFailure {
    <#
    .SYNOPSIS
        Builds the ErrorRecord that the Tanium code throws for a KNAT_TANIUM_* condition.

    .DESCRIPTION
        FullyQualifiedErrorId is the KNAT code, so callers can test it with
        $_.FullyQualifiedErrorId. TargetObject is a KNAT.ErrorRecord (Provider Tanium, Transport
        TaniumGateway) that public commands store in target results. The message and technical
        message are scrubbed with Protect-KNATTaniumText. Exception.Data holds the code and any
        extra values (for example UnavailableFields or GraphQLCode). The caller throws the result:
        throw (New-KNATTaniumFailure ...).
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.ErrorRecord])]
    param (
        [Parameter(Mandatory)]
        [ValidatePattern('^KNAT_TANIUM_[A-Z_]+$')]
        [string]$Code,

        [Parameter(Mandatory)]
        [ValidateSet(
            'Validation', 'Configuration', 'NameResolution', 'Connectivity',
            'Authentication', 'Authorization', 'ProviderUnavailable',
            'CapabilityUnavailable', 'NotFound', 'Conflict', 'PreconditionFailed',
            'Timeout', 'Cancelled', 'OperationFailed', 'PartialSuccess',
            'InvalidResponse', 'InternalError'
        )]
        [string]$Category,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Message,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$TechnicalMessage,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$Target,

        [bool]$Retryable = $false,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$Attempt = 1,

        [AllowNull()]
        [System.Collections.IDictionary]$Data
    )

    $safeMessage = Protect-KNATTaniumText -Text $Message
    $safeTechnicalMessage = if ([string]::IsNullOrEmpty($TechnicalMessage)) {
        $null
    }
    else {
        Protect-KNATTaniumText -Text $TechnicalMessage -MaximumLength 2000
    }

    $exception = New-Object System.Exception($safeMessage)
    $exception.Data['KnatCode'] = $Code
    if ($null -ne $Data) {
        foreach ($key in $Data.Keys) {
            $exception.Data[[string]$key] = $Data[$key]
        }
    }

    $knatError = New-KNATErrorRecord `
        -Category $Category `
        -Code $Code `
        -Summary $safeMessage `
        -TechnicalMessage $safeTechnicalMessage `
        -ExceptionType 'System.Exception' `
        -FullyQualifiedErrorId $Code `
        -Target $Target `
        -Transport 'TaniumGateway' `
        -Provider 'Tanium' `
        -Retryable $Retryable `
        -Attempt $Attempt

    $psCategory = switch ($Category) {
        'Validation' { [System.Management.Automation.ErrorCategory]::InvalidArgument }
        'Configuration' { [System.Management.Automation.ErrorCategory]::NotEnabled }
        'NameResolution' { [System.Management.Automation.ErrorCategory]::ConnectionError }
        'Connectivity' { [System.Management.Automation.ErrorCategory]::ConnectionError }
        'Authentication' { [System.Management.Automation.ErrorCategory]::AuthenticationError }
        'Authorization' { [System.Management.Automation.ErrorCategory]::PermissionDenied }
        'ProviderUnavailable' { [System.Management.Automation.ErrorCategory]::ResourceUnavailable }
        'CapabilityUnavailable' { [System.Management.Automation.ErrorCategory]::NotImplemented }
        'NotFound' { [System.Management.Automation.ErrorCategory]::ObjectNotFound }
        'Conflict' { [System.Management.Automation.ErrorCategory]::ResourceExists }
        'PreconditionFailed' { [System.Management.Automation.ErrorCategory]::LimitsExceeded }
        'Timeout' { [System.Management.Automation.ErrorCategory]::OperationTimeout }
        'Cancelled' { [System.Management.Automation.ErrorCategory]::OperationStopped }
        'InvalidResponse' { [System.Management.Automation.ErrorCategory]::InvalidResult }
        'InternalError' { [System.Management.Automation.ErrorCategory]::InvalidOperation }
        default { [System.Management.Automation.ErrorCategory]::NotSpecified }
    }

    return New-Object System.Management.Automation.ErrorRecord($exception, $Code, $psCategory, $knatError)
}
