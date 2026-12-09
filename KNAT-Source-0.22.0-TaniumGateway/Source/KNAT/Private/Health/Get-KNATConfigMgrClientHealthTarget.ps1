function Get-KNATConfigMgrClientHealthTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][object]$Target,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $context = $null
    $warnings = New-Object System.Collections.Generic.List[string]
    $service = $null
    $serviceQuerySucceeded = $false
    $clientVersion = $null
    $siteCode = $null
    $lastEvaluation = $null
    $queryCount = 0
    try {
        $context = New-KNATCimQueryContext -Target $Target -TimeoutSeconds $TimeoutSeconds
        try {
            $service = Invoke-KNATCimQuery -Context $context -ClassName 'Win32_Service' `
                -Property @('Name','State','StartMode','Status','ProcessId') -Filter "Name='CcmExec'" |
                Select-Object -First 1
            $serviceQuerySucceeded = $true
            $queryCount++
        }
        catch { $warnings.Add("CcmExec service state was unavailable. $($_.Exception.Message)") }

        foreach ($request in @(
            @('SOFTWARE\Microsoft\SMS\Mobile Client', 'SmsClientVersion', 'ClientVersion'),
            @('SOFTWARE\Microsoft\SMS\Mobile Client', 'AssignedSiteCode', 'SiteCode'),
            @('SOFTWARE\Microsoft\CCM\CcmEval', 'LastEvalTime', 'LastEvaluation')
        )) {
            try {
                $value = Get-KNATCimRegistryValue -Context $context -SubKey $request[0] -ValueName $request[1] -ValueType String
                $queryCount++
                switch ($request[2]) {
                    'ClientVersion' { $clientVersion = $value }
                    'SiteCode' { $siteCode = $value }
                    'LastEvaluation' { $lastEvaluation = $value }
                }
            }
            catch { $warnings.Add("ConfigMgr registry value $($request[1]) was unavailable. $($_.Exception.Message)") }
        }

        $data = New-KNATConfigMgrClientHealthData -ComputerName $Target.ComputerName -Service $service `
            -ClientVersion $clientVersion -AssignedSiteCode $siteCode -LastEvaluationTimeText $lastEvaluation `
            -CollectionWarnings $warnings.ToArray() -ServiceQuerySucceeded $serviceQuerySucceeded
        return New-KNATInventoryProviderResult -Target $Target -Provider 'ConfigMgr' `
            -Transport $context.Transport -Data $data -Warnings $warnings.ToArray() `
            -QueryCount $queryCount -DurationMs $stopwatch.ElapsedMilliseconds
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $context) { Remove-KNATCimQueryContext -Context $context }
    }
}
