function Invoke-KNATUpdateCatalogRequest {
    <#
    .SYNOPSIS
        Sends one request to the Microsoft Update Catalog and returns the response text.
    .DESCRIPTION
        The only function that contacts the catalog (https://www.catalog.update.microsoft.com).
        A request with -Body is a form POST. The system proxy is used, with the signed-in
        user's Windows credentials for the proxy only. Unit tests replace this function.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][ValidatePattern('^https://www\.catalog\.update\.microsoft\.com/')][string]$Uri,
        [AllowNull()][string]$Body,
        [ValidateRange(5, 600)][int]$TimeoutSeconds = 60
    )
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $parameters = @{ Uri = $Uri; UseBasicParsing = $true; TimeoutSec = $TimeoutSeconds; ProxyUseDefaultCredentials = $true; ErrorAction = 'Stop' }
    if (-not [string]::IsNullOrEmpty($Body)) {
        $parameters.Method = 'Post'
        $parameters.Body = $Body
        $parameters.ContentType = 'application/x-www-form-urlencoded'
    }
    return [string](Invoke-WebRequest @parameters).Content
}
