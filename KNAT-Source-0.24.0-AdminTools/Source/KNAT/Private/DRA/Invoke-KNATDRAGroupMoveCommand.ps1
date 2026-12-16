function Invoke-KNATDRAGroupMoveCommand {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Identifier,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$TargetContainer,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Domain,
        [AllowEmptyString()][string]$DRARestServer,
        [ValidateRange(0, 65535)][int]$DRARestPort = 0,
        [AllowEmptyString()][string]$DRAHostServer,
        [ValidateRange(0, 65535)][int]$DRAHostPort = 0,
        [ValidateRange(1, 300)][int]$TimeoutSeconds = 100
    )

    $command = Get-KNATDRACommand -Name 'Move-DRAGroup' -RequiredParameter @(
        'Identifier', 'TargetContainer', 'Domain', 'Timeout'
    )
    $parameters = @{
        Identifier      = $Identifier
        TargetContainer = $TargetContainer
        Domain          = $Domain
        Timeout         = $TimeoutSeconds
        ErrorAction     = 'Stop'
    }
    foreach ($entry in @(
        @('DRARestServer', $DRARestServer),
        @('DRARestPort', $DRARestPort),
        @('DRAHostServer', $DRAHostServer),
        @('DRAHostPort', $DRAHostPort)
    )) {
        $parameterName = [string]$entry[0]
        $value = $entry[1]
        $hasValue = if ($value -is [int]) { [int]$value -gt 0 } else { -not [string]::IsNullOrWhiteSpace([string]$value) }
        if (-not $hasValue) { continue }
        if (-not $command.Parameters.ContainsKey($parameterName)) {
            throw "DRA command 'Move-DRAGroup' does not support configured parameter '$parameterName'."
        }
        $parameters[$parameterName] = $value
    }

    # The outer public command performs KNAT ShouldProcess confirmation. Force, when
    # supported by the vendor command, prevents a second untracked interactive prompt.
    if ($command.Parameters.ContainsKey('Force')) { $parameters.Force = $true }

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $vendorResults = @(& $command @parameters)
    }
    catch {
        throw "DRA group move submission failed for '$Identifier'. Submission outcome may require DRA audit review. $($_.Exception.Message)"
    }
    finally {
        $stopwatch.Stop()
    }

    return [pscustomobject]@{
        SchemaVersion = '1.0'
        Submitted     = $true
        Command       = [string]$command.Name
        DurationMs    = [long]$stopwatch.ElapsedMilliseconds
        VendorResults = $vendorResults
    }
}
