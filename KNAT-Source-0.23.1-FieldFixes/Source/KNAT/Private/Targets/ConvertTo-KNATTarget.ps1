function ConvertTo-KNATTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$TargetInput,
        [switch]$AllowIPAddress
    )

    $originalValue = [string]$TargetInput.InputValue
    $trimmedValue = if ($null -eq $TargetInput.InputValue) { '' } else { $originalValue.Trim() }
    $computerName = $trimmedValue
    $canonicalName = $null
    $fqdn = $null
    $ipAddress = $null
    $targetType = 'Invalid'
    $isLocal = $false
    $validationStatus = 'Invalid'
    $validationMessage = $null

    # Keep only a positive whole RowNumber, as New-KNATTargetResult requires, so a target can never
    # carry a value that would stop an execution run later.
    $rowNumber = $null
    $candidateRowNumber = 0
    if ($null -ne $TargetInput.RowNumber -and
        [int]::TryParse([string]$TargetInput.RowNumber, [ref]$candidateRowNumber) -and
        $candidateRowNumber -ge 1) {
        $rowNumber = $candidateRowNumber
    }

    if ([string]::IsNullOrWhiteSpace($trimmedValue)) {
        $validationMessage = 'Target value is empty.'
    }
    elseif ($trimmedValue -match '[\x00-\x1F\x7F]' -or
        $trimmedValue -match '[\\/;"''`*?\[\]]') {
        $validationMessage = 'Target contains an unsupported character.'
    }
    else {
        $parsedAddress = $null
        $isIpAddress = [Net.IPAddress]::TryParse($trimmedValue, [ref]$parsedAddress)
        $localNames = @(
            '.', 'localhost', '127.0.0.1', '::1',
            [Environment]::MachineName,
            [Net.Dns]::GetHostName()
        )
        $isLocalAlias = $false
        foreach ($localName in $localNames) {
            if ([string]::Equals($trimmedValue, [string]$localName, [StringComparison]::OrdinalIgnoreCase)) {
                $isLocalAlias = $true
                break
            }
        }

        if ($isLocalAlias) {
            $computerName = [Environment]::MachineName.ToUpperInvariant()
            $canonicalName = $computerName
            $targetType = 'LocalComputer'
            $isLocal = $true
            $validationStatus = 'Valid'
        }
        elseif ($isIpAddress) {
            $computerName = $parsedAddress.ToString()
            $ipAddress = $computerName
            $canonicalName = $computerName
            $targetType = 'IPAddress'
            if ($AllowIPAddress) {
                $validationStatus = 'Valid'
            }
            else {
                $validationMessage = 'IP addresses are not permitted for this target operation.'
            }
        }
        elseif ($trimmedValue.Length -gt 253) {
            $validationMessage = 'Target name exceeds the DNS name-length limit.'
        }
        else {
            $labels = @($trimmedValue.Split('.'))
            $validLabels = $true
            foreach ($label in $labels) {
                if ($label.Length -lt 1 -or $label.Length -gt 63 -or
                    $label -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$') {
                    $validLabels = $false
                    break
                }
            }
            if (-not $validLabels) {
                $validationMessage = 'Target is not a valid Windows or DNS computer name.'
            }
            else {
                $computerName = $trimmedValue.ToUpperInvariant()
                $canonicalName = $computerName
                if ($labels.Count -gt 1) {
                    $targetType = 'FullyQualifiedDomainName'
                    $fqdn = $computerName
                }
                else {
                    $targetType = 'HostName'
                }
                $validationStatus = 'Valid'
            }
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion        = '1.0'
        InputValue           = $originalValue
        ComputerName         = $computerName
        CanonicalName        = $canonicalName
        Fqdn                 = $fqdn
        IPAddress            = $ipAddress
        TargetType           = $targetType
        IsLocal              = $isLocal
        InputSource          = [string]$TargetInput.InputSource
        InputPath            = $TargetInput.InputPath
        RowNumber            = $rowNumber
        InputIndex           = [int]$TargetInput.InputIndex
        Metadata             = $TargetInput.Metadata
        ValidationStatus     = $validationStatus
        ValidationMessage    = $validationMessage
        IsDuplicate          = $false
        DuplicateOfIndex     = $null
        EligibleForExecution = ($validationStatus -eq 'Valid')
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Target')
    return $result
}
