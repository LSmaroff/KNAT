function Invoke-KNATDRARead {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateSet('User', 'Computer', 'Group', 'OrganizationalUnit')][string]$ObjectType,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Identity,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Domain,
        [AllowEmptyCollection()][string[]]$Attribute = @(),
        [AllowEmptyCollection()][string[]]$PowersForOperations = @(),
        [bool]$VisiblePropertiesOnly = $true,
        [AllowEmptyString()][string]$DRARestServer,
        [ValidateRange(0, 65535)][int]$DRARestPort = 0,
        [AllowEmptyString()][string]$DRAHostServer,
        [ValidateRange(0, 65535)][int]$DRAHostPort = 0,
        [ValidateRange(1, 300)][int]$TimeoutSeconds = 100
    )

    $provider = Get-KNATDRAModuleState -Import
    if (-not $provider.Ready) {
        $guidance = if ($provider.InstallerRequired) {
            'Install the vendor DRA PowerShell Extensions, then run the command again.'
        }
        else {
            'Verify that the installed DRA client version supports this PowerShell runtime.'
        }
        throw "The DRA PowerShell provider is not ready. $($provider.Reason) $guidance"
    }

    $commandName = Get-KNATDRACommandName -ObjectType $ObjectType
    $command = @(Get-Command -Name $commandName -CommandType Cmdlet,Function -ListImported -ErrorAction SilentlyContinue |
        Select-Object -First 1)
    if ($command.Count -eq 0) {
        throw "The installed DRA PowerShell Extensions do not provide required read-only command '$commandName'."
    }
    $command = $command[0]
    foreach ($requiredParameter in @('Domain', 'Identifier')) {
        if (-not $command.Parameters.ContainsKey($requiredParameter)) {
            throw "DRA command '$commandName' is incompatible because parameter '$requiredParameter' is missing."
        }
    }

    $invokeParameters = @{
        Domain      = $Domain
        Identifier  = $Identity
        ErrorAction = 'Stop'
    }
    if ($Attribute.Count -gt 0) {
        if (-not $command.Parameters.ContainsKey('Attributes')) {
            throw "DRA command '$commandName' does not support requested Attributes."
        }
        $invokeParameters.Attributes = $Attribute
    }
    if ($PowersForOperations.Count -gt 0) {
        if (-not $command.Parameters.ContainsKey('PowersForOperations')) {
            throw "DRA command '$commandName' does not support requested PowersForOperations."
        }
        $invokeParameters.PowersForOperations = $PowersForOperations
    }
    if ($VisiblePropertiesOnly) {
        if (-not $command.Parameters.ContainsKey('VisiblePropertiesOnly')) {
            throw "DRA command '$commandName' does not support the required VisiblePropertiesOnly safety option."
        }
        $invokeParameters.VisiblePropertiesOnly = $true
    }
    if (-not [string]::IsNullOrWhiteSpace($DRARestServer)) {
        if (-not $command.Parameters.ContainsKey('DRARestServer')) {
            throw "DRA command '$commandName' does not support DRARestServer."
        }
        $invokeParameters.DRARestServer = $DRARestServer
    }
    if ($DRARestPort -gt 0) {
        if (-not $command.Parameters.ContainsKey('DRARestPort')) {
            throw "DRA command '$commandName' does not support DRARestPort."
        }
        $invokeParameters.DRARestPort = $DRARestPort
    }
    if (-not [string]::IsNullOrWhiteSpace($DRAHostServer)) {
        if (-not $command.Parameters.ContainsKey('DRAHostServer')) {
            throw "DRA command '$commandName' does not support DRAHostServer."
        }
        $invokeParameters.DRAHostServer = $DRAHostServer
    }
    if ($DRAHostPort -gt 0) {
        if (-not $command.Parameters.ContainsKey('DRAHostPort')) {
            throw "DRA command '$commandName' does not support DRAHostPort."
        }
        $invokeParameters.DRAHostPort = $DRAHostPort
    }
    if (-not $command.Parameters.ContainsKey('Timeout')) {
        throw "DRA command '$commandName' does not support the required bounded Timeout parameter."
    }
    $invokeParameters.Timeout = $TimeoutSeconds

    try {
        $vendorResults = @(& $command @invokeParameters)
    }
    catch {
        throw "DRA read-only query '$commandName' failed for '$Identity'. $($_.Exception.Message)"
    }

    foreach ($item in $vendorResults) {
        if ($null -eq $item) { continue }
        $result = [pscustomobject]@{
            SchemaVersion = '1.0'
            Provider      = 'DRA'
            Command       = $commandName
            ObjectType    = $ObjectType
            Domain        = $Domain
            Identity      = $Identity
            RetrievedAt   = [datetimeoffset]::Now
            ModuleName    = $provider.ModuleName
            ModuleVersion = $provider.ModuleVersion
            Data           = $item
        }
        $result.PSObject.TypeNames.Insert(0, 'KNAT.DRA.ReadResult')
        Write-Output $result
    }
}
