function ConvertTo-KNATEndpointReturnCodeText {
    <#
    .SYNOPSIS
        Turns a CIM method return code into plain text.

    .DESCRIPTION
        Covers the documented return codes of the Win32_Service control methods and of
        Win32_Process Create and Terminate. Other methods (Win32Shutdown, CancelAllJobs)
        return Windows error codes, which are described by Windows itself.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidateSet('Service', 'Process', 'Windows')][string]$Kind,
        [Parameter(Mandatory)][AllowNull()][object]$ReturnCode
    )

    if ($null -eq $ReturnCode) { return 'The endpoint returned no result code.' }
    $code = [long]$ReturnCode
    if ($code -eq 0) { return 'The request was accepted.' }

    $text = $null
    if ($Kind -eq 'Service') {
        $text = switch ($code) {
            1 { 'The request is not supported.' }
            2 { 'Access was denied.' }
            3 { 'The service cannot be stopped because other running services depend on it.' }
            4 { 'The requested control code is not valid for this service.' }
            5 { 'The service cannot accept the request in its current state.' }
            6 { 'The service has not been started.' }
            7 { 'The service did not respond to the request in time.' }
            8 { 'The request failed for an unknown reason.' }
            9 { 'The path to the service program was not found.' }
            10 { 'The service is already running.' }
            11 { 'The service database is locked.' }
            12 { 'A service that this service depends on has been removed.' }
            13 { 'A service that this service depends on failed to start.' }
            14 { 'The service is disabled.' }
            15 { 'The service could not sign in with its configured account.' }
            16 { 'The service is marked for deletion.' }
            17 { 'The service has no execution thread.' }
            18 { 'The service has a circular dependency.' }
            19 { 'Another service with the same name is running.' }
            20 { 'The service name contains characters that are not valid.' }
            21 { 'A parameter passed to the service was not valid.' }
            22 { 'The account that the service runs under is not valid or cannot run the service.' }
            23 { 'The service already exists in the service database.' }
            24 { 'The service is paused.' }
            default { $null }
        }
    }
    elseif ($Kind -eq 'Process') {
        $text = switch ($code) {
            2 { 'Access was denied.' }
            3 { 'The account does not hold the required privilege.' }
            8 { 'The request failed for an unknown reason.' }
            9 { 'The path was not found.' }
            21 { 'A parameter was not valid.' }
            default { $null }
        }
    }
    else {
        $text = switch ($code) {
            5 { 'Access was denied.' }
            1115 { 'A system shutdown is already in progress.' }
            1314 { 'The account does not hold the required privilege.' }
            default { $null }
        }
        if ($null -eq $text -and $code -gt 0 -and $code -le [int]::MaxValue) {
            try {
                $windowsMessage = (New-Object System.ComponentModel.Win32Exception -ArgumentList ([int]$code)).Message
                if (-not [string]::IsNullOrWhiteSpace($windowsMessage) -and $windowsMessage -notmatch '^Unknown error') {
                    $text = $windowsMessage.Trim()
                }
            }
            catch { $text = $null }
        }
    }

    if ([string]::IsNullOrWhiteSpace($text)) { $text = 'The request failed.' }
    return ('{0} (code {1})' -f $text, $code)
}
