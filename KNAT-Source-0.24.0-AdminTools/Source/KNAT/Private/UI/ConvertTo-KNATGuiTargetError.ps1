function ConvertTo-KNATGuiTargetError {
    <#
    .SYNOPSIS
        Returns the error category, code, and summary of one stored target result.

    .DESCRIPTION
        Stored target results come from local JSON files that may be partial or
        written by an older or damaged process. Each error field is read only when
        it is present, so an Error object without Category, Code, or Summary
        returns $null for that field instead of failing under strict mode. (A
        stored row with no Error key at all is already rejected by the public
        Get-KNATOperationResult reader and reported as a read error.)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()][object]$TargetResult
    )

    $category = $null
    $code = $null
    $summary = $null
    if ($null -ne $TargetResult) {
        $errorProperty = $TargetResult.PSObject.Properties['Error']
        $errorRecord = if ($null -ne $errorProperty) { $errorProperty.Value } else { $null }
        if ($null -ne $errorRecord) {
            $field = $errorRecord.PSObject.Properties['Category']
            if ($null -ne $field -and $null -ne $field.Value) { $category = [string]$field.Value }
            $field = $errorRecord.PSObject.Properties['Code']
            if ($null -ne $field -and $null -ne $field.Value) { $code = [string]$field.Value }
            $field = $errorRecord.PSObject.Properties['Summary']
            if ($null -ne $field -and $null -ne $field.Value) { $summary = [string]$field.Value }
        }
    }

    return [pscustomobject]@{
        HasError      = ($null -ne $category -or $null -ne $code -or $null -ne $summary)
        ErrorCategory = $category
        ErrorCode     = $code
        ErrorSummary  = $summary
    }
}
