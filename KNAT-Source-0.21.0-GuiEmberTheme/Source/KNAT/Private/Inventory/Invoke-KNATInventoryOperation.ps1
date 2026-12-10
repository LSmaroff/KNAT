function Invoke-KNATInventoryOperation {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$FunctionName,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$CollectorName,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$InputObjects,
        [AllowNull()][System.Collections.IDictionary]$CollectorParameters,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$OperationRoot
    )

    $targets = @(Resolve-KNATTarget -InputObject $InputObjects -MaximumTargets $MaximumTargets)
    $operationId = [guid]::NewGuid()
    $plan = New-KNATExecutionPlan `
        -FunctionName $FunctionName `
        -Category 'Inventory' `
        -ReadOnly `
        -OperationId $operationId `
        -Targets $targets `
        -ThrottleLimit $ThrottleLimit `
        -BatchSize 50 `
        -TimeoutSeconds $TimeoutSeconds `
        -MaximumTargets $MaximumTargets

    $moduleManifestPath = Join-Path -Path $script:KNATModuleRoot -ChildPath 'KNAT.psd1'
    $workerContextData = [ordered]@{
        ModuleManifestPath = $moduleManifestPath
        CollectorName      = $CollectorName
        TimeoutSeconds     = $TimeoutSeconds
        CollectorParameters = if ($null -eq $CollectorParameters) { [ordered]@{} } else { $CollectorParameters }
    }
    $workerScript = {
        param($Target, $WorkerContext)
        $module = $null
        try {
            $module = Import-Module -Name $WorkerContext.ModuleManifestPath -Force -PassThru -ErrorAction Stop
            $providerResult = & $module {
                param($RequestedCollector, $RequestedTarget, $RequestedTimeout, $AdditionalParameters)
                $invokeParameters = @{
                    Target         = $RequestedTarget
                    TimeoutSeconds = [int]$RequestedTimeout
                }
                if ($null -ne $AdditionalParameters) {
                    foreach ($key in $AdditionalParameters.Keys) {
                        $invokeParameters[[string]$key] = $AdditionalParameters[$key]
                    }
                }
                & $RequestedCollector @invokeParameters
            } $WorkerContext.CollectorName $Target $WorkerContext.TimeoutSeconds $WorkerContext.CollectorParameters

            [pscustomobject]@{
                Succeeded       = $true
                Status          = if ($providerResult.Warnings.Count -gt 0) { 'SucceededWithWarnings' } else { 'Succeeded' }
                Changed         = $false
                RestartRequired = $false
                Transport       = [string]$providerResult.Transport
                Provider        = [string]$providerResult.Provider
                Data            = $providerResult.Data
            }
        }
        catch {
            $message = [string]$_.Exception.Message
            $errorCategory = 'OperationFailed'
            $status = 'Failed'
            $errorCode = 'KNAT_INVENTORY_QUERY_FAILED'
            if ($_.Exception -is [System.UnauthorizedAccessException] -or
                $message -match 'Access is denied|access denied|unauthorized|privilege') {
                $errorCategory = 'Authorization'
                $status = 'AccessDenied'
                $errorCode = 'KNAT_INVENTORY_ACCESS_DENIED'
            }
            elseif ($message -match 'timed out|timeout') {
                $errorCategory = 'Timeout'
                $status = 'TimedOut'
                $errorCode = 'KNAT_INVENTORY_TIMEOUT'
            }

            [pscustomobject]@{
                Succeeded        = $false
                Status           = $status
                Changed          = $false
                RestartRequired  = $false
                Retryable        = $false
                Submitted        = $false
                ErrorCategory    = $errorCategory
                ErrorCode        = $errorCode
                ErrorSummary     = $message
                TechnicalMessage = [string]$_
                Data             = $null
                Provider         = 'KNAT.Inventory'
                Transport        = $null
            }
        }
        finally {
            if ($null -ne $module) { Remove-Module -Name $module.Name -Force -ErrorAction SilentlyContinue }
        }
    }

    $execution = Invoke-KNATExecutionPlan `
        -ExecutionPlan $plan `
        -WorkerScript $workerScript `
        -WorkerContextData $workerContextData `
        -OperationRoot $OperationRoot `
        -RetryCount 0
    return $execution.Results
}
