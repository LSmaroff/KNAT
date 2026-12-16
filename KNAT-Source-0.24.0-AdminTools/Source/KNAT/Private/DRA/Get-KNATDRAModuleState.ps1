function Get-KNATDRAModuleState {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [switch]$Import
    )

    $expectedCommands = @(
        [pscustomobject]@{ ObjectType = 'User'; CommandName = 'Get-DRAUser' },
        [pscustomobject]@{ ObjectType = 'Computer'; CommandName = 'Get-DRAComputer' },
        [pscustomobject]@{ ObjectType = 'Group'; CommandName = 'Get-DRAGroup' },
        [pscustomobject]@{ ObjectType = 'OrganizationalUnit'; CommandName = 'Get-DRAOU' }
    )

    $getResolvedCommands = {
        $items = New-Object System.Collections.Generic.List[object]
        foreach ($expected in $expectedCommands) {
            $command = @(Get-Command -Name $expected.CommandName -CommandType Cmdlet,Function -ListImported -ErrorAction SilentlyContinue |
                Select-Object -First 1)
            $resolved = if ($command.Count -eq 0) { $null } else { $command[0] }
            $items.Add([pscustomobject]@{
                ObjectType  = $expected.ObjectType
                CommandName = $expected.CommandName
                Available   = ($null -ne $resolved)
                ModuleName  = if ($null -eq $resolved) { $null } else { [string]$resolved.ModuleName }
                Version     = if ($null -eq $resolved -or $null -eq $resolved.Module) { $null } else { $resolved.Module.Version }
            })
        }
        return $items.ToArray()
    }

    $commands = @(& $getResolvedCommands)
    $ready = (@($commands | Where-Object Available).Count -gt 0)
    $module = $null
    $importError = $null
    $usedWindowsPowerShellCompatibility = $false

    if ($ready) {
        $firstReady = @($commands | Where-Object Available | Select-Object -First 1)
        if ($firstReady.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$firstReady[0].ModuleName)) {
            $module = Get-Module -Name $firstReady[0].ModuleName -ErrorAction SilentlyContinue |
                Sort-Object Version -Descending | Select-Object -First 1
        }
    }

    if (-not $ready) {
        $moduleCandidates = @(Get-Module -ListAvailable -ErrorAction SilentlyContinue | Where-Object {
            $candidate = $_
            $found = $false
            if ($null -ne $candidate.ExportedCommands) {
                foreach ($expected in $expectedCommands) {
                    if ($candidate.ExportedCommands.ContainsKey($expected.CommandName)) {
                        $found = $true
                        break
                    }
                }
            }
            $found
        } | Sort-Object Version -Descending)
        if ($moduleCandidates.Count -gt 0) {
            $module = $moduleCandidates[0]
        }
    }

    if ($Import -and -not $ready -and $null -ne $module) {
        try {
            $null = Import-Module -Name $module.Path -PassThru -ErrorAction Stop
        }
        catch {
            $directImportError = $_.Exception.Message
            $canUseWindowsPowerShell = (
                $PSVersionTable.PSEdition -eq 'Core' -and
                (Get-Command -Name Import-Module).Parameters.ContainsKey('UseWindowsPowerShell')
            )
            if ($canUseWindowsPowerShell) {
                try {
                    $null = Import-Module -Name $module.Path -UseWindowsPowerShell -PassThru -ErrorAction Stop
                    $usedWindowsPowerShellCompatibility = $true
                }
                catch {
                    $importError = "$directImportError Windows PowerShell compatibility import also failed: $($_.Exception.Message)"
                }
            }
            else {
                $importError = $directImportError
            }
        }
        $commands = @(& $getResolvedCommands)
        $ready = (@($commands | Where-Object Available).Count -gt 0)
        if (-not $ready -and $null -eq $importError) {
            $importError = 'The module import completed, but no supported Get-DRA commands became available.'
        }
    }

    $installed = ($ready -or $null -ne $module)
    $state = if ($ready) {
        'Ready'
    }
    elseif ($null -ne $importError) {
        'ImportFailed'
    }
    elseif ($installed) {
        'Installed'
    }
    else {
        'Missing'
    }
    $reason = switch ($state) {
        'Ready' { $null }
        'Installed' { 'DRA PowerShell commands were discovered but have not been imported.' }
        'ImportFailed' { "The DRA PowerShell module could not be imported. $importError" }
        default { 'DRA PowerShell Extensions were not found on this computer.' }
    }

    $result = [pscustomobject]@{
        SchemaVersion                      = '1.0'
        State                              = $state
        Installed                          = $installed
        Ready                              = $ready
        InstallerRequired                  = (-not $installed)
        ModuleName                         = if ($null -eq $module) { $null } else { [string]$module.Name }
        ModuleVersion                      = if ($null -eq $module) { $null } else { $module.Version }
        ModulePath                         = if ($null -eq $module) { $null } else { [string]$module.Path }
        UsedWindowsPowerShellCompatibility = $usedWindowsPowerShellCompatibility
        Commands                           = $commands
        Reason                             = $reason
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.DRA.Provider')
    return $result
}
