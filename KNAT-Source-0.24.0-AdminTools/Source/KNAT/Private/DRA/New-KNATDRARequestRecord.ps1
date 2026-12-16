function New-KNATDRARequestRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][guid]$RequestId,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$RequestType,
        [Parameter(Mandatory)][ValidateSet('User', 'Computer', 'Group', 'OrganizationalMailbox', 'OrganizationalUnit', 'Other')][string]$TargetObjectType,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$TargetIdentity,
        [AllowNull()][string]$DomainProfile,
        [AllowNull()][string]$Summary,
        [AllowNull()][System.Collections.IDictionary]$Parameters,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$CreatedBy
    )

    if ($TargetIdentity.Length -gt 2048) { throw 'TargetIdentity cannot exceed 2048 characters.' }
    if ($null -ne $Summary -and $Summary.Length -gt 4096) { throw 'Summary cannot exceed 4096 characters.' }

    $safeParameters = [ordered]@{}
    if ($null -ne $Parameters) {
        if ($Parameters.Count -gt 25) { throw 'A DRA request can contain no more than 25 parameters.' }
        foreach ($key in @($Parameters.Keys)) {
            $name = [string]$key
            if ($name -notmatch '^[A-Za-z][A-Za-z0-9_.-]{0,63}$') {
                throw "DRA parameter name '$name' is invalid."
            }
            if (Test-KNATSensitiveLogName -Name $name) {
                throw "DRA parameter '$name' is sensitive and cannot be stored in a request artifact."
            }
            $value = $Parameters[$key]
            if ($value -is [securestring] -or $value -is [System.Management.Automation.PSCredential]) {
                throw "DRA parameter '$name' contains a credential value and cannot be stored."
            }
            if ($null -eq $value) {
                $safeParameters[$name] = $null
                continue
            }
            if ($value -is [System.Collections.IDictionary]) {
                throw "DRA parameter '$name' cannot contain a nested object."
            }
            if ($value -is [string]) {
                if ($value.Length -gt 4096) { throw "DRA parameter '$name' exceeds 4096 characters." }
                $safeParameters[$name] = $value
                continue
            }
            if ($value -is [System.Collections.IEnumerable]) {
                $items = @($value)
                if ($items.Count -gt 100) { throw "DRA parameter '$name' contains more than 100 values." }
                $converted = New-Object System.Collections.Generic.List[object]
                foreach ($item in $items) {
                    if ($null -eq $item -or $item -is [string] -or $item -is [ValueType]) {
                        if ($item -is [string] -and $item.Length -gt 4096) { throw "DRA parameter '$name' contains an oversized value." }
                        $converted.Add($item)
                    }
                    else { throw "DRA parameter '$name' contains an unsupported value type." }
                }
                $safeParameters[$name] = $converted.ToArray()
                continue
            }
            if ($value -isnot [ValueType]) { throw "DRA parameter '$name' contains an unsupported value type." }
            $safeParameters[$name] = $value
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion    = '1.0'
        RequestId        = $RequestId
        CreatedAt        = [datetimeoffset]::Now
        CreatedBy        = $CreatedBy
        RequestType      = $RequestType
        TargetObjectType = $TargetObjectType
        TargetIdentity   = $TargetIdentity
        DomainProfile    = if ([string]::IsNullOrWhiteSpace($DomainProfile)) { $null } else { $DomainProfile }
        Summary          = if ([string]::IsNullOrWhiteSpace($Summary)) { $null } else { $Summary }
        Parameters       = $safeParameters
        SubmissionState  = 'NotSubmitted'
        HandlingNote     = 'Local handoff artifact only. Review and submit through the authorized DRA workflow.'
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.DRA.Request')
    return $result
}
