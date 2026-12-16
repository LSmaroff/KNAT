function Get-KNATPendingRestartTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [AllowNull()][object]$Context
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $ownsContext = ($null -eq $Context)
    $evidence = New-Object System.Collections.Generic.List[object]
    $checked = New-Object System.Collections.Generic.List[string]
    $unavailable = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]
    $queryCount = 0
    try {
        if ($ownsContext) {
            $Context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        }

        foreach ($check in @(
            @('ComponentBasedServicing', 'SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'),
            @('WindowsUpdate', 'SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
        )) {
            try {
                $present = Test-KNATCimRegistryKey -Context $Context -SubKey $check[1]
                $queryCount++
                $checked.Add($check[0])
                if ($present) {
                    $evidence.Add([pscustomobject]@{ Source = $check[0]; Indicator = 'RegistryKeyPresent'; Value = $true })
                }
            }
            catch {
                $unavailable.Add($check[0])
                $warnings.Add("$($check[0]) restart evidence was unavailable. $($_.Exception.Message)")
            }
        }

        try {
            $renameOperations = @(Get-KNATCimRegistryMultiStringValue -Context $Context `
                -SubKey 'SYSTEM\CurrentControlSet\Control\Session Manager' `
                -ValueName 'PendingFileRenameOperations')
            $queryCount++
            $checked.Add('PendingFileRenameOperations')
            if ($renameOperations.Count -gt 0) {
                $evidence.Add([pscustomobject]@{
                    Source = 'SessionManager'
                    Indicator = 'PendingFileRenameOperations'
                    Value = $renameOperations.Count
                })
            }
        }
        catch {
            $unavailable.Add('PendingFileRenameOperations')
            $warnings.Add("Pending file-rename evidence was unavailable. $($_.Exception.Message)")
        }

        try {
            $activeName = Get-KNATCimRegistryValue -Context $Context `
                -SubKey 'SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName' `
                -ValueName 'ComputerName' -ValueType String
            $configuredName = Get-KNATCimRegistryValue -Context $Context `
                -SubKey 'SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' `
                -ValueName 'ComputerName' -ValueType String
            $queryCount += 2
            $checked.Add('ComputerRename')
            if (-not [string]::IsNullOrWhiteSpace([string]$activeName) -and
                -not [string]::IsNullOrWhiteSpace([string]$configuredName) -and
                -not [string]::Equals([string]$activeName, [string]$configuredName, [StringComparison]::OrdinalIgnoreCase)) {
                $evidence.Add([pscustomobject]@{ Source = 'ComputerName'; Indicator = 'RenamePending'; Value = $true })
            }
        }
        catch {
            $unavailable.Add('ComputerRename')
            $warnings.Add("Computer-rename evidence was unavailable. $($_.Exception.Message)")
        }

        try {
            $parameters = @{
                Namespace   = 'root/ccm/ClientSDK'
                ClassName   = 'CCM_ClientUtilities'
                MethodName  = 'DetermineIfRebootPending'
                Arguments   = @{}
                ErrorAction = 'Stop'
            }
            if ($null -ne $Context.CimSession) { $parameters.CimSession = $Context.CimSession }
            $operationTimeout = Get-KNATCimOperationTimeout -Context $Context
            if ($null -ne $operationTimeout) { $parameters.OperationTimeoutSec = $operationTimeout }
            $ccm = Invoke-CimMethod @parameters
            $queryCount++
            $checked.Add('ConfigMgr')
            if ([uint32]$ccm.ReturnValue -eq 0 -and ([bool]$ccm.RebootPending -or [bool]$ccm.IsHardRebootPending)) {
                $evidence.Add([pscustomobject]@{
                    Source = 'ConfigMgr'
                    Indicator = if ([bool]$ccm.IsHardRebootPending) { 'HardRebootPending' } else { 'RebootPending' }
                    Value = $true
                })
            }
        }
        catch {
            $unavailable.Add('ConfigMgr')
        }

        $isPending = ($evidence.Count -gt 0)
        $state = if ($isPending) { 'Pending' }
        elseif ($checked.Count -eq 0) { 'Unknown' }
        elseif ($unavailable.Count -gt 0) { 'Partial' }
        else { 'NotPending' }
        $confidence = if ($isPending) { 'High' }
        elseif ($state -eq 'NotPending') { 'High' }
        elseif ($state -eq 'Partial') { 'Medium' }
        else { 'Unknown' }

        $data = [pscustomobject]@{
            SchemaVersion      = '1.0'
            ComputerName       = [string]$Target.ComputerName
            State              = $state
            IsPending          = $isPending
            Confidence         = $confidence
            Evidence           = $evidence.ToArray()
            SourcesChecked     = $checked.ToArray()
            SourcesUnavailable = $unavailable.ToArray()
            CheckedAt          = [datetimeoffset]::Now
        }
        $data.PSObject.TypeNames.Insert(0, 'KNAT.PendingRestart')
        return New-KNATInventoryProviderResult -Target $Target -Provider 'WindowsRestartEvidence' `
            -Transport $Context.Transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($ownsContext -and $null -ne $Context) {
            Remove-KNATCimQueryContext -Context $Context
        }
    }
}
