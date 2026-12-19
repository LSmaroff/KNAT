Set-StrictMode -Version Latest

$script:KNATModuleRoot = $PSScriptRoot

$privateRoot = Join-Path -Path $PSScriptRoot -ChildPath 'Private'
$publicRoot = Join-Path -Path $PSScriptRoot -ChildPath 'Public'

$privateScripts = @()
if (Test-Path -LiteralPath $privateRoot -PathType Container) {
    $privateScripts = @(
        Get-ChildItem -LiteralPath $privateRoot -Filter '*.ps1' -File -Recurse -ErrorAction Stop |
            Sort-Object -Property FullName
    )
}

$publicScripts = @()
if (Test-Path -LiteralPath $publicRoot -PathType Container) {
    $publicScripts = @(
        Get-ChildItem -LiteralPath $publicRoot -Filter '*.ps1' -File -Recurse -ErrorAction Stop |
            Sort-Object -Property FullName
    )
}

# 0.24.0: every source file only defines functions, so the files are read and loaded as one
# script block. That is several times faster than dot-sourcing 360 files, mostly because
# antivirus and script scanning then run once instead of once per file. If the combined load
# fails, the files are loaded one at a time, which names the file that failed. Set
# KNAT_MODULE_LOAD=PerFile to always load file by file, so error messages name the source file
# and line (useful when troubleshooting).
$allScripts = @($privateScripts + $publicScripts)
$combinedLoaded = $false
if ([string]$env:KNAT_MODULE_LOAD -ne 'PerFile') {
    try {
        $builder = New-Object System.Text.StringBuilder
        foreach ($scriptFile in $allScripts) {
            $null = $builder.AppendLine([IO.File]::ReadAllText($scriptFile.FullName))
        }
        . ([scriptblock]::Create($builder.ToString()))
        $combinedLoaded = $true
    }
    catch {
        $combinedLoaded = $false
    }
}
if (-not $combinedLoaded) {
    foreach ($scriptFile in $allScripts) {
        try {
            . $scriptFile.FullName
        }
        catch {
            throw "Failed to load KNAT module source file '$($scriptFile.FullName)'. $($_.Exception.Message)"
        }
    }
}

$script:KNATPublicFunctions = @(
    'Compare-KNATADGroupMembership'
    'Find-KNATADAdministrativeAccount'
    'Find-KNATADOrganizationalMailbox'
    'Find-KNATADComputer'
    'Find-KNATADGroup'
    'Find-KNATADUser'
    'Export-KNATHealthReport'
    'Export-KNATSupportBundle'
    'Get-KNATADAccountReport'
    'Get-KNATADComputerDetail'
    'Get-KNATADGroupDetail'
    'Get-KNATADGroupMember'
    'Get-KNATADGroupMembership'
    'Get-KNATADOrganizationalUnit'
    'Get-KNATADProvider'
    'Get-KNATADUserDetail'
    'Get-KNATBitLockerStatus'
    'Get-KNATComputerSummary'
    'Get-KNATConfigMgrClientHealth'
    'Get-KNATEndpointHealth'
    'Get-KNATEndpointOverview'
    'Get-KNATEndpointSecurityHealth'
    'Get-KNATHealthAssessment'
    'Get-KNATConfiguration'
    'Get-KNATDRAObject'
    'Get-KNATDRAProvider'
    'Import-KNATDRAGroupMovePlan'
    'Invoke-KNATDRAGroupMove'
    'Get-KNATDiagnosticSnapshot'
    'Get-KNATEvent'
    'Get-KNATHardwareInventory'
    'Get-KNATIdentityContext'
    'Get-KNATInstalledSoftware'
    'Get-KNATLog'
    'Get-KNATLogonEvent'
    'Get-KNATNetworkConnection'
    'Get-KNATNetworkInventory'
    'Get-KNATOperatingSystemInventory'
    'Get-KNATOperation'
    'Get-KNATOperationProgress'
    'Get-KNATOperationResult'
    'Get-KNATPrintJob'
    'Get-KNATPrinter'
    'Get-KNATProcess'
    'Get-KNATRuntime'
    'Get-KNATService'
    'Get-KNATSession'
    'Get-KNATSignedInUser'
    'Get-KNATVersion'
    'Get-KNATTaniumClientHealth'
    'Get-KNATTaniumClientCertificate'
    'Get-KNATTaniumComputerGroup'
    'Get-KNATTaniumEndpoint'
    'Get-KNATTaniumInstalledApplication'
    'Get-KNATTaniumProvider'
    'Invoke-KNATTaniumQuestion'
    'Remove-KNATTaniumApiToken'
    'Save-KNATTaniumApiToken'
    'Test-KNATTaniumConnection'
    'Get-KNATWindowsUpdateEvent'
    'Get-KNATWindowsUpdateStatus'
    'Get-KNATWindowsBaseline'
    'Import-KNATTarget'
    'Invoke-KNATEndpointAction'
    'New-KNATDRARequest'
    'Resolve-KNATTarget'
    'Start-KNAT'
    'Start-KNATRemoteConsole'
    'Stop-KNATOperation'
    'Test-KNATConfiguration'
    'Test-KNATDRAGroupMovePlan'
    'Test-KNATPendingRestart'
    'Test-KNATTarget'
    'Start-KNATRemoteTool'
    'Export-KNATGroupPolicyReport'
    'Get-KNATBitLockerRecoveryKey'
    'Get-KNATUserProfile'
    'Uninstall-KNATSoftware'
    'Install-KNATUpdatePackage'
    'Get-KNATScriptCatalog'
    'Get-KNATStorageMap'
    'Invoke-KNATScript'
    'Copy-KNATFileToComputer'
    'Find-KNATUpdateCatalog'
    'Save-KNATUpdateCatalogFile'
    'Get-KNATRsatStatus'
    'Install-KNATRsat'
    'Remove-KNATUserProfile'
    'Invoke-KNATPackageDeployment'
    'Get-KNATTaniumApiTokenExpiration'
    'Set-KNATTaniumApiTokenExpiration'
    'Set-KNATTaniumServerUrl'
    'Set-KNATTaniumClientCertificateMode'
    'Find-KNATTaniumEndpoint'
    'Get-KNATTaniumSensor'
)
foreach ($functionName in $script:KNATPublicFunctions) {
    if (-not (Test-Path -LiteralPath "Function:\$functionName")) {
        throw "KNAT public function '$functionName' was not loaded."
    }
}

Export-ModuleMember -Function $script:KNATPublicFunctions
