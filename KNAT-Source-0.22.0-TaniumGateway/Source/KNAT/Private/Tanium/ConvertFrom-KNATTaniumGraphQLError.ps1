function ConvertFrom-KNATTaniumGraphQLError {
    <#
    .SYNOPSIS
        Normalizes the 'errors' list of a Tanium Gateway GraphQL response.

    .DESCRIPTION
        Each error becomes Message (scrubbed), Code (extensions.code, or $null), FieldPath
        (extensions.fieldPath joined with dots, relative to the root field, for example
        edges.node.serialNumber), FieldPathSegments, ArgumentCodes (argumentErrors[].code) and Path
        (the GraphQL path joined with dots). Missing members are read as $null under strict mode.
        Non-object entries become an error with only a message.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [object]$InputObject
    )

    $joinPath = {
        param($Value)
        if ($null -eq $Value) {
            return @()
        }
        return @(
            foreach ($segment in @($Value)) {
                if ($null -ne $segment) {
                    [string]$segment
                }
            }
        )
    }

    foreach ($entry in @($InputObject)) {
        if ($null -eq $entry) {
            continue
        }
        if ($entry -is [string] -or $entry -is [System.ValueType]) {
            [pscustomobject]@{
                Message           = Protect-KNATTaniumText -Text ([string]$entry) -MaximumLength 2000
                Code              = $null
                FieldPath         = $null
                FieldPathSegments = @()
                ArgumentCodes     = @()
                Path              = $null
            }
            continue
        }

        $message = [string](Get-KNATTaniumJsonValue -InputObject $entry -Path 'message')
        $extensionMessage = [string](Get-KNATTaniumJsonValue -InputObject $entry -Path 'extensions.message')
        if (-not [string]::IsNullOrWhiteSpace($extensionMessage) -and -not $message.Contains($extensionMessage)) {
            $message = if ([string]::IsNullOrWhiteSpace($message)) { $extensionMessage } else { "$message ($extensionMessage)" }
        }
        $code = Get-KNATTaniumJsonValue -InputObject $entry -Path 'extensions.code'
        $fieldPathSegments = @(& $joinPath (Get-KNATTaniumJsonValue -InputObject $entry -Path 'extensions.fieldPath'))
        $pathSegments = @(& $joinPath (Get-KNATTaniumJsonValue -InputObject $entry -Path 'path'))
        $argumentCodes = @(
            foreach ($argumentError in @(Get-KNATTaniumJsonValue -InputObject $entry -Path 'extensions.argumentErrors')) {
                $argumentCode = Get-KNATTaniumJsonValue -InputObject $argumentError -Path 'code'
                if (-not [string]::IsNullOrWhiteSpace([string]$argumentCode)) {
                    [string]$argumentCode
                }
            }
        )

        [pscustomobject]@{
            Message           = Protect-KNATTaniumText -Text $message -MaximumLength 2000
            Code              = if ([string]::IsNullOrWhiteSpace([string]$code)) { $null } else { [string]$code }
            FieldPath         = if ($fieldPathSegments.Count -gt 0) { $fieldPathSegments -join '.' } else { $null }
            FieldPathSegments = $fieldPathSegments
            ArgumentCodes     = $argumentCodes
            Path              = if ($pathSegments.Count -gt 0) { $pathSegments -join '.' } else { $null }
        }
    }
}
