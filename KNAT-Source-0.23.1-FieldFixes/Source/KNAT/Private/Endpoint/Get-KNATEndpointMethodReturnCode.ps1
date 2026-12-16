function Get-KNATEndpointMethodReturnCode {
    <#
    .SYNOPSIS
        Reads the ReturnValue of a CIM method result.

    .DESCRIPTION
        Returns the numeric ReturnValue of the first result object, or $null when the method
        returned nothing or a result without a ReturnValue (as SMS_Client methods do).
    #>
    [CmdletBinding()]
    param (
        [AllowNull()][object]$MethodResult
    )

    $first = @($MethodResult | Where-Object { $null -ne $_ }) | Select-Object -First 1
    if ($null -eq $first) { return $null }
    $property = $first.PSObject.Properties['ReturnValue']
    if ($null -eq $property -or $null -eq $property.Value) { return $null }
    $code = [long]0
    if (-not [long]::TryParse([string]$property.Value, [ref]$code)) { return $null }
    return $code
}
