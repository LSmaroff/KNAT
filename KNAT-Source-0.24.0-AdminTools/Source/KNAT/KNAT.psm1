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

foreach ($scriptFile in @($privateScripts + $publicScripts)) {
    try {
        . $scriptFile.FullName
    }
    catch {
        throw "Failed to load KNAT module source file '$($scriptFile.FullName)'. $($_.Exception.Message)"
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
    'Invoke-KNATScript'
    'Copy-KNATFileToComputer'
    'Find-KNATUpdateCatalog'
    'Save-KNATUpdateCatalogFile'
    'Get-KNATRsatStatus'
    'Install-KNATRsat'
)
foreach ($functionName in $script:KNATPublicFunctions) {
    if (-not (Test-Path -LiteralPath "Function:\$functionName")) {
        throw "KNAT public function '$functionName' was not loaded."
    }
}

Export-ModuleMember -Function $script:KNATPublicFunctions
