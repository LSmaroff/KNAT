function Protect-KNATLogData {
    [CmdletBinding()]
    param (
        [AllowNull()]
        [object]$InputObject,

        [ValidateRange(0, 32)]
        [int]$Depth = 0
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($Depth -ge 16) {
        return '[MAXIMUM DEPTH OMITTED]'
    }
    if ($InputObject -is [System.Security.SecureString] -or
        $InputObject -is [System.Management.Automation.PSCredential]) {
        return '[REDACTED]'
    }
    if ($InputObject -is [byte[]]) {
        return '[BINARY DATA OMITTED: {0} BYTES]' -f $InputObject.Length
    }
    if ($InputObject -is [string] -or
        $InputObject -is [char] -or
        $InputObject -is [bool] -or
        $InputObject -is [datetime] -or
        $InputObject -is [datetimeoffset] -or
        $InputObject -is [timespan] -or
        $InputObject -is [guid] -or
        $InputObject.GetType().IsPrimitive -or
        $InputObject -is [decimal]) {
        return $InputObject
    }

    if ($InputObject -is [System.Collections.IDictionary]) {
        $dictionary = [ordered]@{}
        foreach ($key in $InputObject.Keys) {
            $name = [string]$key
            if (Test-KNATSensitiveLogName -Name $name) {
                $dictionary[$name] = '[REDACTED]'
            }
            else {
                $dictionary[$name] = Protect-KNATLogData -InputObject $InputObject[$key] -Depth ($Depth + 1)
            }
        }
        return $dictionary
    }

    if ($InputObject -is [pscustomobject]) {
        $dictionary = [ordered]@{}
        foreach ($property in $InputObject.PSObject.Properties) {
            if ($property.MemberType -ne [System.Management.Automation.PSMemberTypes]::NoteProperty) {
                continue
            }
            if (Test-KNATSensitiveLogName -Name $property.Name) {
                $dictionary[$property.Name] = '[REDACTED]'
            }
            else {
                $dictionary[$property.Name] = Protect-KNATLogData -InputObject $property.Value -Depth ($Depth + 1)
            }
        }
        return [pscustomobject]$dictionary
    }

    if ($InputObject -is [System.Collections.IEnumerable]) {
        $items = @(
            foreach ($item in $InputObject) {
                Protect-KNATLogData -InputObject $item -Depth ($Depth + 1)
            }
        )
        return ,$items
    }

    return [string]$InputObject
}
