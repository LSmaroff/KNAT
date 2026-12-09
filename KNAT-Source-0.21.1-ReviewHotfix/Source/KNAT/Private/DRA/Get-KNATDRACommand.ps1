function Get-KNATDRACommand {
    [CmdletBinding()]
    [OutputType([System.Management.Automation.CommandInfo])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Name,
        [AllowEmptyCollection()][string[]]$RequiredParameter = @()
    )

    $command = @(Get-Command -Name $Name -CommandType Cmdlet,Function -ListImported -ErrorAction SilentlyContinue |
        Select-Object -First 1)
    if ($command.Count -eq 0) {
        throw "The installed DRA PowerShell Extensions do not provide required command '$Name'."
    }
    $resolved = $command[0]
    foreach ($parameterName in $RequiredParameter) {
        if (-not $resolved.Parameters.ContainsKey($parameterName)) {
            throw "DRA command '$Name' is incompatible because parameter '$parameterName' is missing."
        }
    }
    return $resolved
}
