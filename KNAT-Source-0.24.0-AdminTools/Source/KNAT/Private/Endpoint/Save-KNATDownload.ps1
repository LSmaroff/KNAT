function Save-KNATDownload {
    <#
    .SYNOPSIS
        Downloads one file over HTTPS or HTTP to a path.
    .DESCRIPTION
        Writes to a .partial file first and renames it when the download is complete, so a
        broken download never looks like a package. Uses the system proxy, with the signed-in
        user's Windows credentials for the proxy only. Unit tests replace this function.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][ValidatePattern('^https?://')][string]$Uri,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [ValidateRange(30, 14400)][int]$TimeoutSeconds = 3600
    )
    $partial = $Path + '.partial'
    $parameters = @{ Uri = $Uri; OutFile = $partial; UseBasicParsing = $true; TimeoutSec = $TimeoutSeconds; ProxyUseDefaultCredentials = $true; ErrorAction = 'Stop' }
    $previous = $ProgressPreference
    try {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest @parameters
        Move-Item -LiteralPath $partial -Destination $Path -Force -ErrorAction Stop
    }
    finally {
        $ProgressPreference = $previous
        Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
    }
}
