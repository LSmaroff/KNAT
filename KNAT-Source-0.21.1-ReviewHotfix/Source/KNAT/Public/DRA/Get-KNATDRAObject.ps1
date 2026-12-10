function Get-KNATDRAObject {
    <#
    .SYNOPSIS
        Retrieves an object through installed DRA PowerShell Extensions.
    .DESCRIPTION
        Executes only the matching vendor Get-DRA command and returns its data in
        a KNAT wrapper. KNAT does not bypass DRA powers, ignore certificate errors,
        collect alternate credentials, or expose DRA modification commands.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateSet('User', 'Computer', 'Group', 'OrganizationalUnit')][string]$ObjectType,
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)][Alias('Identifier', 'Name', 'DistinguishedName')][ValidateNotNullOrEmpty()][string]$Identity,
        [string]$Domain,
        [AllowEmptyCollection()][ValidateCount(0, 100)][ValidatePattern('^[A-Za-z][A-Za-z0-9_.-]{0,127}$')][string[]]$Attribute = @(),
        [AllowEmptyCollection()][ValidateCount(0, 100)][string[]]$PowersForOperations = @(),
        [switch]$VisiblePropertiesOnly = $true,
        [string]$DRARestServer,
        [ValidateRange(0, 65535)][int]$DRARestPort = 0,
        [string]$DRAHostServer,
        [ValidateRange(0, 65535)][int]$DRAHostPort = 0,
        [ValidateRange(1, 300)][int]$TimeoutSeconds = 100,
        [AllowNull()][object]$Configuration
    )

    begin {
        if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
        $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) {
            $Configuration.EffectiveConfiguration
        }
        else { $Configuration }
        # The gate accepts only the Boolean value true: a string such as 'false' must never open it.
        $draEnabled = $effective.DRA.enabled
        if (-not ($draEnabled -is [bool] -and $draEnabled)) {
            throw 'DRA PowerShell integration is disabled in effective configuration.'
        }
        if ([string]::IsNullOrWhiteSpace($Domain)) { $Domain = [string]$effective.DRA.defaultDomain }
        if ([string]::IsNullOrWhiteSpace($Domain)) {
            throw 'Specify -Domain or configure DRA.defaultDomain.'
        }
        if ([string]::IsNullOrWhiteSpace($DRARestServer)) { $DRARestServer = [string]$effective.DRA.restServer }
        if ($DRARestPort -eq 0) { $DRARestPort = [int]$effective.DRA.restPort }
        if ([string]::IsNullOrWhiteSpace($DRAHostServer)) { $DRAHostServer = [string]$effective.DRA.hostServer }
        if ($DRAHostPort -eq 0) { $DRAHostPort = [int]$effective.DRA.hostPort }
        if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) { $TimeoutSeconds = [int]$effective.DRA.timeoutSeconds }
    }
    process {
        Invoke-KNATDRARead `
            -ObjectType $ObjectType `
            -Identity $Identity.Trim() `
            -Domain $Domain.Trim() `
            -Attribute $Attribute `
            -PowersForOperations $PowersForOperations `
            -VisiblePropertiesOnly ([bool]$VisiblePropertiesOnly) `
            -DRARestServer $DRARestServer `
            -DRARestPort $DRARestPort `
            -DRAHostServer $DRAHostServer `
            -DRAHostPort $DRAHostPort `
            -TimeoutSeconds $TimeoutSeconds
    }
}
