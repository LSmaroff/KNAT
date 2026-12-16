function Get-KNATBitLockerRecoveryKey {
    <#
    .SYNOPSIS
        Shows the BitLocker recovery passwords of one computer.

    .DESCRIPTION
        Reads the numerical recovery password of every recovery-password key protector on
        the computer's BitLocker volumes (Win32_EncryptableVolume), over local CIM or the
        WS-Management session of a remote computer. It changes nothing.

        Recovery passwords are secrets. This command needs an elevated session of an
        administrative account. The passwords are returned to the caller only: they are not
        stored in Operations and never written to a log; the application log event records
        the number of keys found and nothing else. Get-KNATBitLockerStatus still never
        returns them.

    .PARAMETER ComputerName
        One computer. '.' is the local computer.

    .OUTPUTS
        KNAT.BitLockerRecoveryKey: ComputerName, DriveLetter, KeyProtectorId,
        RecoveryPassword, CollectedAt. A volume without a recovery password returns nothing.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 120,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $null = Assert-KNATAdministrativeSession -Configuration $Configuration

    $target = @(Resolve-KNATTarget -InputObject @($ComputerName) -MaximumTargets 1)[0]
    if ($target.ValidationStatus -ne 'Valid' -or -not $target.EligibleForExecution) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name. {1}" -f $ComputerName, [string]$target.ValidationMessage).Trim())
    }
    $resolvedName = if ($target.IsLocal) { [string]$env:COMPUTERNAME } else { [string]$target.ComputerName }

    $records = New-Object System.Collections.Generic.List[object]
    $context = $null
    try {
        $context = New-KNATCimQueryContext -Target $target -TimeoutSeconds $TimeoutSeconds
        $volumes = @(Invoke-KNATCimQuery -Context $context -Namespace 'root/cimv2/security/microsoftvolumeencryption' `
                -ClassName 'Win32_EncryptableVolume' -Property @('DeviceID', 'DriveLetter'))
        foreach ($volume in $volumes) {
            # KeyProtectorType 3 is the numerical recovery password.
            $protectors = Invoke-KNATCimReadMethod -Context $context -InputObject $volume -MethodName 'GetKeyProtectors' `
                -Arguments @{ KeyProtectorType = [uint32]3 }
            $protectorIds = @()
            if ($null -ne $protectors -and $null -ne $protectors.PSObject.Properties['VolumeKeyProtectorID']) {
                $protectorIds = @($protectors.VolumeKeyProtectorID | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
            }
            foreach ($protectorId in $protectorIds) {
                $password = Invoke-KNATCimReadMethod -Context $context -InputObject $volume -MethodName 'GetKeyProtectorNumericalPassword' `
                    -Arguments @{ VolumeKeyProtectorID = [string]$protectorId }
                $value = $null
                if ($null -ne $password -and $null -ne $password.PSObject.Properties['NumericalPassword']) { $value = [string]$password.NumericalPassword }
                if ([string]::IsNullOrWhiteSpace($value)) { continue }
                $record = [pscustomobject]@{
                    ComputerName     = $resolvedName
                    DriveLetter      = [string]$volume.DriveLetter
                    KeyProtectorId   = [string]$protectorId
                    RecoveryPassword = $value
                    CollectedAt      = [datetimeoffset]::Now
                }
                $record.PSObject.TypeNames.Insert(0, 'KNAT.BitLockerRecoveryKey')
                $records.Add($record)
            }
        }
    }
    finally {
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }

    # Only the count is logged: never a password or a protector ID.
    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Get-KNATBitLockerRecoveryKey' -Status 'Succeeded' `
            -TargetCount 1 -SucceededCount 1 `
            -Message ('BitLocker recovery passwords were read for {0}: {1} found.' -f $resolvedName, $records.Count) `
            -Data @{ ComputerName = $resolvedName; KeyCount = $records.Count }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }
    return $records.ToArray()
}
