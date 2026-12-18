#Requires -Version 5.1

[CmdletBinding()]
param ()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$sourceRoot = Split-Path -Path $PSScriptRoot -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$expectedFunctions = @(
    'Find-KNATADAdministrativeAccount'
    'Find-KNATADComputer'
    'Find-KNATADOrganizationalMailbox'
    'Find-KNATADGroup'
    'Find-KNATADUser'
    'Export-KNATHealthReport'
    'Export-KNATSupportBundle'
    'Get-KNATADAccountReport'
    'Get-KNATADOrganizationalUnit'
    'Get-KNATADProvider'
    'Get-KNATComputerSummary'
    'Get-KNATConfigMgrClientHealth'
    'Get-KNATEndpointHealth'
    'Get-KNATEndpointOverview'
    'Get-KNATEndpointSecurityHealth'
    'Get-KNATSignedInUser'
    'Invoke-KNATEndpointAction'
    'Start-KNATRemoteConsole'
    'Get-KNATHealthAssessment'
    'Get-KNATBitLockerStatus'
    'Get-KNATConfiguration'
    'Get-KNATDRAObject'
    'Get-KNATDRAProvider'
    'Import-KNATDRAGroupMovePlan'
    'Invoke-KNATDRAGroupMove'
    'Get-KNATDiagnosticSnapshot'
    'Get-KNATEvent'
    'Get-KNATLogonEvent'
    'Get-KNATNetworkConnection'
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
    'Get-KNATHardwareInventory'
    'Get-KNATInstalledSoftware'
    'Get-KNATNetworkInventory'
    'Get-KNATIdentityContext'
    'Get-KNATLog'
    'Get-KNATOperation'
    'Get-KNATOperationProgress'
    'Get-KNATOperationResult'
    'Get-KNATOperatingSystemInventory'
    'Get-KNATPrintJob'
    'Get-KNATPrinter'
    'Get-KNATProcess'
    'Get-KNATSession'
    'Get-KNATService'
    'Get-KNATRuntime'
    'Get-KNATVersion'
    'Import-KNATTarget'
    'New-KNATDRARequest'
    'Resolve-KNATTarget'
    'Start-KNAT'
    'Stop-KNATOperation'
    'Test-KNATConfiguration'
    'Test-KNATDRAGroupMovePlan'
    'Test-KNATPendingRestart'
    'Compare-KNATADGroupMembership'
    'Get-KNATADComputerDetail'
    'Get-KNATADGroupDetail'
    'Get-KNATADGroupMember'
    'Get-KNATADGroupMembership'
    'Get-KNATADUserDetail'
    'Test-KNATTarget'
)

$requiredFiles = @(
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\New-KNATADOrganizationalUnitFilter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\New-KNATADAccountReportFilter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\New-KNATADAdministrativeAccountFilter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\New-KNATADOrganizationalMailboxFilter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Get-KNATDRACommand.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Get-KNATDRACommandName.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Get-KNATDRAObjectDistinguishedName.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Get-KNATDnsDomainFromDistinguishedName.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Get-KNATDRAModuleState.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Invoke-KNATDRAGroupMoveCommand.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Invoke-KNATDRARead.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Split-KNATDistinguishedName.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Start-KNATDRAInstaller.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\Wait-KNATDRAGroupMoveVerification.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\DRA\New-KNATDRARequestRecord.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADOrganizationalUnit.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADAccountReport.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Find-KNATADAdministrativeAccount.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Find-KNATADOrganizationalMailbox.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\DRA\Get-KNATDRAObject.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\DRA\Get-KNATDRAProvider.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\DRA\Import-KNATDRAGroupMovePlan.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\DRA\Invoke-KNATDRAGroupMove.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\DRA\New-KNATDRARequest.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\DRA\Test-KNATDRAGroupMovePlan.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\Escape-KNATLdapFilterValue.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\Invoke-KNATADSearch.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\New-KNATADUserFilter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADProvider.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Find-KNATADUser.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Find-KNATADComputer.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Find-KNATADGroup.ps1')
    $moduleManifest
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psm1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Config\default.settings.json')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Logging\Get-KNATLogPath.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Logging\New-KNATLogEvent.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Logging\Protect-KNATLogData.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Logging\Test-KNATSensitiveLogName.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Logging\Write-KNATJsonLine.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Logging\Write-KNATLogEvent.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Paths\Get-KNATApplicationRoot.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Paths\Get-KNATDataRoot.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Paths\Get-KNATTemporaryRoot.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Results\New-KNATErrorRecord.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Results\New-KNATOperation.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Results\New-KNATTargetResult.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Results\ConvertTo-KNATCsvSafeValue.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Configuration\Read-KNATSharedTextFile.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Operations\Read-KNATJsonLinesFile.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Targets\Get-KNATCsvRecordLineNumber.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Paths\Resolve-KNATFileSystemPath.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Configuration\ConvertTo-KNATSafeJsonErrorDetail.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiConfigurationNotice.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\ConvertTo-KNATGuiJsonValue.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATCimOperationTimeout.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\ConvertTo-KNATCimTimeoutException.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Support\Get-KNATFileSha256.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Support\Get-KNATModuleIntegrity.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Support\Resolve-KNATLocalSupportBundlePath.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Support\Get-KNATDiagnosticSnapshot.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Support\Export-KNATSupportBundle.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Execution\New-KNATExecutionPlan.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Execution\Read-KNATExecutionCheckpoint.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Execution\Save-KNATExecutionCheckpoint.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Identity\Get-KNATInteractiveIdentity.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\ConvertFrom-KNATGuiDRAParameters.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\ConvertTo-KNATGuiDRAGroupMovePlanRow.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiDRAGroupMoveConfirmationText.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Resolve-KNATGuiOperationRoot.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\ConvertFrom-KNATGuiOperationRequest.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\ConvertTo-KNATGuiOperationRow.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiOperationList.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiOperationDetail.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiOperationProgress.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiOperationResult.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\ConvertTo-KNATGuiTargetError.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiDriveType.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Test-KNATGuiDRAGroupMoveConfirmation.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Export-KNATGuiResult.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiAvailability.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Resolve-KNATLocalGuiExportPath.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindow.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Health\New-KNATEndpointHealthData.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Health\New-KNATConfigMgrClientHealthData.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Health\New-KNATTaniumClientHealthData.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Health\New-KNATWindowsUpdateStatusData.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Health\New-KNATEndpointSecurityHealthData.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Health\New-KNATWindowsBaselineData.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Health\New-KNATHealthAssessmentData.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Health\ConvertTo-KNATHealthReportRow.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Health\Get-KNATEndpointHealth.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Health\Get-KNATConfigMgrClientHealth.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Health\Get-KNATTaniumClientHealth.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Health\Get-KNATWindowsUpdateStatus.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Health\Get-KNATEndpointSecurityHealth.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Health\Get-KNATWindowsBaseline.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Health\Get-KNATHealthAssessment.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Health\Export-KNATHealthReport.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Invoke-KNATInventoryOperation.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATOperatingSystemInventoryTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATHardwareInventoryTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATComputerSummaryTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Targets\ConvertTo-KNATTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Capabilities\New-KNATCapabilityResult.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Application\Get-KNATRuntime.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Application\Get-KNATVersion.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Application\Start-KNAT.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Operations\Get-KNATOperation.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Launcher\KNAT.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Configuration\Get-KNATConfiguration.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Configuration\Test-KNATConfiguration.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Logging\Get-KNATLog.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Identity\Get-KNATIdentityContext.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATOperatingSystemInventory.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATNetworkInventory.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATSession.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Test-KNATPendingRestart.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATInstalledSoftware.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATProcess.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATService.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATPrinter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATPrintJob.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATBitLockerStatus.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATHardwareInventory.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATComputerSummary.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATNetworkConnectionInventoryTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATEventInventoryTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATLogonEventTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\ConvertTo-KNATLogonEventRecord.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATEventDataValue.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Inventory\Get-KNATWindowsUpdateEventTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATNetworkConnection.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATEvent.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATLogonEvent.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Inventory\Get-KNATWindowsUpdateEvent.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Targets\Import-KNATTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Targets\Resolve-KNATTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Targets\Test-KNATTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\Compare-KNATADMembershipCollection.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\ConvertTo-KNATADsPathDistinguishedName.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\ConvertTo-KNATADDisplayValue.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\ConvertTo-KNATADGroupMemberRecord.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\ConvertTo-KNATADMembershipRecord.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\ConvertTo-KNATADObjectDetail.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\Get-KNATADDetailPropertySet.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\Get-KNATADGroupMembershipInternal.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\Get-KNATADObjectDetailInternal.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\Get-KNATADObjectRow.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\New-KNATADGroupMemberFilter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\New-KNATADIdentityFilter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\New-KNATADMembershipFilter.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Directory\Resolve-KNATADGroupDistinguishedNames.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Compare-KNATADGroupMembership.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Find-KNATADComputer.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Find-KNATADGroup.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Find-KNATADUser.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADComputerDetail.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADGroupDetail.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADGroupMember.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADGroupMembership.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADProvider.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Directory\Get-KNATADUserDetail.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Identity\Get-KNATProcessIdentity.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Identity\Get-KNATAdministrativeAccountMatch.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Identity\Assert-KNATAdministrativeSession.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Invoke-KNATEndpointCimMethod.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Start-KNATConsoleProcess.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Get-KNATEndpointActionDefinition.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Invoke-KNATEndpointActionCore.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Invoke-KNATEndpointServiceAction.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Invoke-KNATEndpointProcessCommand.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Get-KNATSignedInUserReport.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Resolve-KNATSignedInUserDirectoryInfo.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Get-KNATEndpointOverviewTarget.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\Endpoint\Request-KNATEndpointActionConfirmation.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Endpoint\Get-KNATSignedInUser.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Endpoint\Get-KNATEndpointOverview.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Endpoint\Invoke-KNATEndpointAction.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Public\Endpoint\Start-KNATRemoteConsole.ps1')
    (Join-Path -Path $sourceRoot -ChildPath 'Documentation\ENDPOINT-ACTIONS.md')
)

foreach ($path in $requiredFiles) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Required foundation file was not found: $path"
    }
}

$manifestData = Import-PowerShellDataFile -LiteralPath $moduleManifest
$manifestExports = @($manifestData.FunctionsToExport | Sort-Object)
$expectedExports = @($expectedFunctions | Sort-Object)
if (($manifestExports -join '|') -ne ($expectedExports -join '|')) {
    throw 'Manifest exports do not match the expected foundation commands.'
}

$operationId = [guid]::NewGuid()
$expectedTemporaryRoot = [IO.Path]::GetFullPath(
    (Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath 'KNAT')
)
$expectedOperationRoot = [IO.Path]::GetFullPath(
    (Join-Path -Path $expectedTemporaryRoot -ChildPath $operationId.ToString('D'))
)
$temporaryRootExisted = Test-Path -LiteralPath $expectedTemporaryRoot -PathType Container
$configurationTestRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-ConfigurationTest-' + [guid]::NewGuid().ToString('N'))
$loggingTestRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-LoggingTest-' + [guid]::NewGuid().ToString('N'))
$applicationTestRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-ApplicationTest-' + [guid]::NewGuid().ToString('N'))
$operationTestRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-OperationTest-' + [guid]::NewGuid().ToString('N'))
$phase2TestRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-Phase2Test-' + [guid]::NewGuid().ToString('N'))
$inventoryTestRoot = Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath ('KNAT-InventoryTest-' + [guid]::NewGuid().ToString('N'))

$module = $null
try {
    $manifestData = Import-PowerShellDataFile -LiteralPath $moduleManifest
    $expectedModuleVersion = [version]$manifestData['ModuleVersion']
    Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
    $module = Import-Module -Name $moduleManifest -Force -PassThru -ErrorAction Stop

    $actualFunctions = @(
        Get-Command -Module $module.Name -CommandType Function |
            Select-Object -ExpandProperty Name |
            Sort-Object
    )
    if (($actualFunctions -join '|') -ne ($expectedExports -join '|')) {
        throw 'Imported commands do not match the manifest exports.'
    }

    $version = Get-KNATVersion
    if ($version.PSObject.TypeNames[0] -ne 'KNAT.ApplicationVersion') {
        throw 'Get-KNATVersion returned an unexpected object type.'
    }
    if ([version]$version.Version -ne $expectedModuleVersion) {
        throw "Unexpected KNAT module version: $($version.Version); expected $expectedModuleVersion from the manifest."
    }

    $runtime = Get-KNATRuntime
    if ($runtime.PSObject.TypeNames[0] -ne 'KNAT.RuntimeInfo') {
        throw 'Get-KNATRuntime returned an unexpected object type.'
    }
    if ($null -eq $runtime.PowerShellVersion) {
        throw 'Get-KNATRuntime did not return a PowerShell version.'
    }

    $pathState = & $module {
        param([guid]$RequestedOperationId)
        [pscustomobject]@{
            ApplicationRoot = Get-KNATApplicationRoot
            DataRoot        = Get-KNATDataRoot
            TemporaryRoot   = Get-KNATTemporaryRoot
            OperationRoot   = Get-KNATTemporaryRoot -OperationId $RequestedOperationId -EnsureExists
        }
    } $operationId

    if ($pathState.ApplicationRoot -ne $module.ModuleBase) {
        throw "Unexpected application root: $($pathState.ApplicationRoot)"
    }

    $documentsPath = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)
    $expectedDataRoot = [IO.Path]::GetFullPath((Join-Path -Path $documentsPath -ChildPath 'KNAT'))
    if ($pathState.DataRoot -ne $expectedDataRoot) {
        throw "Unexpected data root: $($pathState.DataRoot)"
    }
    if ($pathState.TemporaryRoot -ne $expectedTemporaryRoot) {
        throw "Unexpected temporary root: $($pathState.TemporaryRoot)"
    }
    if ($pathState.OperationRoot -ne $expectedOperationRoot -or
        -not (Test-Path -LiteralPath $pathState.OperationRoot -PathType Container)) {
        throw 'The operation-specific temporary directory was not created correctly.'
    }

    $emptyGuidRejected = $false
    try {
        $null = & $module { Get-KNATTemporaryRoot -OperationId ([guid]::Empty) }
    }
    catch {
        $emptyGuidRejected = $true
    }
    if (-not $emptyGuidRejected) {
        throw 'The temporary path service accepted an empty operation GUID.'
    }

    $null = New-Item -Path $configurationTestRoot -ItemType Directory -Force
    $userPath = Join-Path -Path $configurationTestRoot -ChildPath 'knat.user.json'
    $lastValidPath = Join-Path -Path $configurationTestRoot -ChildPath 'knat.last-valid.json'
    $encoding = New-Object Text.UTF8Encoding($false)

    $defaultConfiguration = Get-KNATConfiguration -UserConfigurationPath $userPath -LastValidConfigurationPath $lastValidPath
    if ($defaultConfiguration.Source -ne 'ShippedDefault' -or $defaultConfiguration.IsFallback) {
        throw 'Configuration without a user override did not use shipped defaults.'
    }
    if ([bool]$defaultConfiguration.EffectiveConfiguration.DRA.enabled -or
        [bool]$defaultConfiguration.EffectiveConfiguration.DRA.allowInstallPrompt -or
        [bool]$defaultConfiguration.EffectiveConfiguration.DRA.allowGroupMove -or
        [int]$defaultConfiguration.EffectiveConfiguration.DRA.timeoutSeconds -ne 100) {
        throw 'Shipped DRA parking defaults are invalid.'
    }

    [IO.File]::WriteAllText($userPath, '{"Logging":{"retentionDays":30},"Remoting":{"defaultThrottleLimit":10}}', $encoding)
    $validation = Test-KNATConfiguration -Path $userPath
    if (-not $validation.IsValid) {
        throw "Valid configuration override was rejected: $($validation.Errors -join ' ')"
    }

    $userConfiguration = Get-KNATConfiguration -UserConfigurationPath $userPath -LastValidConfigurationPath $lastValidPath
    if ($userConfiguration.Source -ne 'UserOverride' -or
        [int]$userConfiguration.EffectiveConfiguration.Logging.retentionDays -ne 30 -or
        [int]$userConfiguration.EffectiveConfiguration.Remoting.defaultThrottleLimit -ne 10 -or
        [int]$userConfiguration.EffectiveConfiguration.Targeting.maximumTargets -ne 1000) {
        throw 'User override did not merge correctly with shipped defaults.'
    }
    if (-not (Test-Path -LiteralPath $lastValidPath -PathType Leaf)) {
        throw 'Valid user configuration did not create the last-valid file.'
    }

    [IO.File]::WriteAllText($userPath, '{"Logging":{"retentionDays":0}}', $encoding)
    $fallbackConfiguration = Get-KNATConfiguration -UserConfigurationPath $userPath -LastValidConfigurationPath $lastValidPath
    if ($fallbackConfiguration.Source -ne 'LastValid' -or
        -not $fallbackConfiguration.IsFallback -or
        [int]$fallbackConfiguration.EffectiveConfiguration.Logging.retentionDays -ne 30) {
        throw 'Invalid user configuration did not fall back to the last-valid override.'
    }

    [IO.File]::WriteAllText($userPath, '{"UnknownSection":{}}', $encoding)
    $unknownValidation = Test-KNATConfiguration -Path $userPath
    if ($unknownValidation.IsValid) {
        throw 'Unknown configuration properties were not rejected.'
    }

    [IO.File]::WriteAllText($userPath, '{"Identity":{"requireVerifiedAssociationForPrivilegedActions":false}}', $encoding)
    $identityBoundaryValidation = Test-KNATConfiguration -Path $userPath
    if ($identityBoundaryValidation.IsValid) {
        throw 'Protected identity-association enforcement was allowed to be disabled.'
    }

    Remove-Item -LiteralPath $lastValidPath -Force
    [IO.File]::WriteAllText($userPath, '{not-json', $encoding)
    $defaultFallback = Get-KNATConfiguration -UserConfigurationPath $userPath -LastValidConfigurationPath $lastValidPath
    if ($defaultFallback.Source -ne 'ShippedDefault' -or -not $defaultFallback.IsFallback) {
        throw 'Malformed user configuration without last-valid data did not fall back to shipped defaults.'
    }

    $replacementPath = Join-Path -Path $configurationTestRoot -ChildPath 'replace.json'
    $replacementValue = & $module {
        param($JsonPath)
        Write-KNATJsonFile -Path $JsonPath -InputObject ([ordered]@{ Value = 1 })
        Write-KNATJsonFile -Path $JsonPath -InputObject ([ordered]@{ Value = 2 })
        (Read-KNATJsonFile -Path $JsonPath).Value
    } $replacementPath
    if ([int]$replacementValue -ne 2) {
        throw 'Atomic JSON replacement did not preserve the second value.'
    }
    $replacementBackups = @(Get-ChildItem -LiteralPath $configurationTestRoot -Filter '.*.bak' -File -ErrorAction SilentlyContinue)
    if ($replacementBackups.Count -ne 0) {
        throw 'Atomic JSON replacement left a backup file behind.'
    }

    $resultFactoryState = & $module {
        param([guid]$RequestedOperationId)

        $startTime = [datetime]::UtcNow.AddSeconds(-2)
        $endTime = [datetime]::UtcNow
        $nativeDate = [datetime]::UtcNow
        $nativeData = [pscustomobject]@{
            Count  = [int]7
            When   = $nativeDate
            Values = [int[]]@(1, 2, 3)
        }

        $manualError = New-KNATErrorRecord `
            -Category 'Validation' `
            -Code 'TEST_VALIDATION' `
            -Summary 'Synthetic validation failure.' `
            -Target 'TEST-PC' `
            -Retryable $false `
            -Attempt 2

        $targetResult = New-KNATTargetResult `
            -OperationId $RequestedOperationId `
            -FunctionName 'Test-KNATResultFactory' `
            -Target 'TEST-PC' `
            -OriginalTarget 'test-pc' `
            -TargetType 'HostName' `
            -RowNumber 3 `
            -Group 'TestGroup' `
            -ReadOnly `
            -Status 'Failed' `
            -DurationMs 25 `
            -Data $nativeData `
            -Error $manualError

        $operation = New-KNATOperation `
            -FunctionName 'Test-KNATResultFactory' `
            -Category 'Test' `
            -ReadOnly `
            -OperationId $RequestedOperationId `
            -StartTime $startTime `
            -EndTime $endTime `
            -TargetCount 1 `
            -CompletedCount 1 `
            -FailedCount 1 `
            -Status 'CompletedWithErrors'

        $capturedError = $null
        try {
            throw 'Synthetic caught error.'
        }
        catch {
            $capturedError = New-KNATErrorRecord `
                -InputErrorRecord $_ `
                -Category 'InternalError' `
                -Target 'TEST-PC' `
                -Transport 'Local' `
                -Provider 'SelfTest'
        }

        $invalidOperationRejected = $false
        try {
            $null = New-KNATOperation `
                -FunctionName 'InvalidOperation' `
                -Category 'Test' `
                -ReadOnly `
                -OperationId ([guid]::Empty) `
                -TargetCount 1 `
                -CompletedCount 2
        }
        catch {
            $invalidOperationRejected = $true
        }

        $invalidResultRejected = $false
        try {
            $null = New-KNATTargetResult `
                -OperationId $RequestedOperationId `
                -FunctionName 'InvalidResult' `
                -Target 'TEST-PC' `
                -ReadOnly `
                -Succeeded $true `
                -Changed $true `
                -Status 'Succeeded' `
                -Error $manualError
        }
        catch {
            $invalidResultRejected = $true
        }

        [pscustomobject]@{
            Operation                = $operation
            TargetResult             = $targetResult
            ManualError              = $manualError
            CapturedError            = $capturedError
            NativeDate               = $nativeDate
            InvalidOperationRejected = $invalidOperationRejected
            InvalidResultRejected    = $invalidResultRejected
        }
    } $operationId

    if ($resultFactoryState.Operation.PSObject.TypeNames[0] -ne 'KNAT.Operation' -or
        $resultFactoryState.Operation.OperationId -ne $operationId -or
        $resultFactoryState.Operation.ReadOnly -ne $true -or
        $resultFactoryState.Operation.StateChanging -ne $false -or
        $resultFactoryState.Operation.Duration -isnot [timespan]) {
        throw 'The operation factory returned an invalid operation record.'
    }

    if (-not $resultFactoryState.InvalidOperationRejected) {
        throw 'The operation factory accepted an invalid identifier or count state.'
    }

    if ($resultFactoryState.TargetResult.PSObject.TypeNames[0] -ne 'KNAT.TargetResult' -or
        $resultFactoryState.TargetResult.OperationId -ne $operationId -or
        $resultFactoryState.TargetResult.Data.Count -isnot [int] -or
        $resultFactoryState.TargetResult.Data.When -isnot [datetime] -or
        $resultFactoryState.TargetResult.Data.When -ne $resultFactoryState.NativeDate -or
        $resultFactoryState.TargetResult.Data.Values -isnot [int[]]) {
        throw 'The target-result factory did not preserve native result data.'
    }

    if (-not $resultFactoryState.InvalidResultRejected) {
        throw 'The target-result factory accepted an inconsistent read-only result.'
    }

    if ($resultFactoryState.ManualError.PSObject.TypeNames[0] -ne 'KNAT.ErrorRecord' -or
        $resultFactoryState.ManualError.Category -ne 'Validation' -or
        $resultFactoryState.ManualError.Attempt -ne 2) {
        throw 'The manual error factory returned an invalid error record.'
    }

    if ($resultFactoryState.CapturedError.PSObject.TypeNames[0] -ne 'KNAT.ErrorRecord' -or
        $resultFactoryState.CapturedError.Category -ne 'InternalError' -or
        [string]::IsNullOrWhiteSpace($resultFactoryState.CapturedError.ExceptionType) -or
        [string]::IsNullOrWhiteSpace($resultFactoryState.CapturedError.FullyQualifiedErrorId)) {
        throw 'The error factory did not normalize a caught PowerShell error.'
    }


    $null = New-Item -Path $loggingTestRoot -ItemType Directory -Force
    $logPath = Join-Path -Path $loggingTestRoot -ChildPath 'knat-test.jsonl'
    $loggingState = & $module {
        param([guid]$RequestedOperationId, [string]$RequestedLogPath, [string]$RequestedLogRoot)

        $eventOne = New-KNATLogEvent `
            -EventType 'FunctionStarted' `
            -OperationId $RequestedOperationId `
            -FunctionName 'Test-KNATLogging' `
            -Status 'Running' `
            -TargetCount 2 `
            -Data ([ordered]@{
                UserName = 'operator'
                Password = 'must-not-appear'
                Nested = [ordered]@{
                    RecoveryKey = '111111-222222'
                    Value = 42
                }
            })

        $eventTwo = New-KNATLogEvent `
            -EventType 'FunctionCompleted' `
            -OperationId $RequestedOperationId `
            -FunctionName 'Test-KNATLogging' `
            -Status 'Completed' `
            -TargetCount 2 `
            -SucceededCount 2 `
            -DurationMs 25

        $writeOne = Write-KNATLogEvent -Event $eventOne -Path $RequestedLogPath -AllowTemporaryFallback $false
        $writeTwo = Write-KNATLogEvent -Event $eventTwo -Path $RequestedLogPath -AllowTemporaryFallback $false

        $invalidTypeRejected = $false
        try {
            $null = New-KNATLogEvent -EventType 'UnsupportedEvent'
        }
        catch {
            $invalidTypeRejected = $true
        }

        $invalidCountRejected = $false
        try {
            $null = New-KNATLogEvent -EventType 'FunctionCompleted' -SucceededCount 1
        }
        catch {
            $invalidCountRejected = $true
        }

        [pscustomobject]@{
            EventOne            = $eventOne
            EventTwo            = $eventTwo
            WriteOne            = $writeOne
            WriteTwo            = $writeTwo
            ExpectedDefaultPath = Get-KNATLogPath -LogRoot $RequestedLogRoot
            InvalidTypeRejected = $invalidTypeRejected
            InvalidCountRejected = $invalidCountRejected
        }
    } $operationId $logPath $loggingTestRoot

    if ($loggingState.EventOne.PSObject.TypeNames[0] -ne 'KNAT.LogEvent' -or
        $loggingState.EventOne.OperationId -ne $operationId -or
        $loggingState.EventOne.Data.UserName -ne 'operator') {
        throw 'The log-event factory returned an invalid event record.'
    }
    if ($loggingState.EventOne.Data.Password -ne '[REDACTED]' -or
        $loggingState.EventOne.Data.Nested.RecoveryKey -ne '[REDACTED]' -or
        [int]$loggingState.EventOne.Data.Nested.Value -ne 42) {
        throw 'Sensitive log fields were not recursively redacted.'
    }
    $expectedLogName = 'knat-application-{0}.jsonl' -f (Get-Date).ToString('yyyyMMdd')
    if ((Split-Path -Path $loggingState.ExpectedDefaultPath -Leaf) -ne $expectedLogName) {
        throw 'The logging path service returned an unexpected file name.'
    }
    if (-not $loggingState.InvalidTypeRejected) {
        throw 'The log-event factory accepted an unsupported event type.'
    }
    if (-not $loggingState.InvalidCountRejected) {
        throw 'The log-event factory accepted outcome counts without matching targets.'
    }
    if ($loggingState.WriteOne.FallbackUsed -or $loggingState.WriteTwo.FallbackUsed -or
        -not (Test-Path -LiteralPath $logPath -PathType Leaf)) {
        throw 'The JSON Lines writer did not write to the requested primary path.'
    }

    $logBytes = [IO.File]::ReadAllBytes($logPath)
    if ($logBytes.Length -ge 3 -and
        $logBytes[0] -eq 0xEF -and $logBytes[1] -eq 0xBB -and $logBytes[2] -eq 0xBF) {
        throw 'The JSON Lines log unexpectedly contains a UTF-8 BOM.'
    }
    $logLines = @([IO.File]::ReadAllLines($logPath) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($logLines.Count -ne 2) {
        throw "Expected two JSON Lines events, found $($logLines.Count)."
    }
    foreach ($line in $logLines) {
        $null = ConvertFrom-Json -InputObject $line -ErrorAction Stop
    }
    if (($logLines -join "`n") -match 'must-not-appear|111111-222222') {
        throw 'Sensitive test values were written to the JSON Lines log.'
    }

    $tailEvent = @(Get-KNATLog -Path $logPath -Tail 1)
    if ($tailEvent.Count -ne 1 -or
        $tailEvent[0].PSObject.TypeNames[0] -ne 'KNAT.LogEventRecord' -or
        $tailEvent[0].EventType -ne 'FunctionCompleted') {
        throw 'Get-KNATLog did not return the requested bounded tail event.'
    }


    $null = New-Item -Path $inventoryTestRoot -ItemType Directory -Force
    $osResult = @(Get-KNATOperatingSystemInventory -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $osResult -or -not $osResult.Succeeded -or $osResult.ReadOnly -ne $true -or $osResult.Changed) {
        throw 'Local operating-system inventory did not return a successful read-only target result.'
    }
    if ($osResult.Data.PSObject.TypeNames -notcontains 'KNAT.OperatingSystemInventory' -or
        [string]::IsNullOrWhiteSpace([string]$osResult.Data.Caption) -or
        $osResult.Data.Version -isnot [version] -or
        $osResult.Data.LastBoot -isnot [datetime] -or
        $osResult.Data.Uptime -isnot [timespan] -or
        $null -eq $osResult.Data.PSObject.Properties['RegisteredOrganization']) {
        throw 'Local operating-system inventory returned incomplete or incorrectly typed data.'
    }

    $hardwareResult = @(Get-KNATHardwareInventory -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $hardwareResult -or -not $hardwareResult.Succeeded -or
        $hardwareResult.Data.PSObject.TypeNames -notcontains 'KNAT.HardwareInventory') {
        throw 'Local hardware inventory did not return a successful typed result.'
    }
    if ([string]::IsNullOrWhiteSpace([string]$hardwareResult.Data.Manufacturer) -or
        [string]::IsNullOrWhiteSpace([string]$hardwareResult.Data.Model) -or
        [uint64]$hardwareResult.Data.TotalPhysicalMemoryBytes -le 0 -or
        @($hardwareResult.Data.Processors).Count -lt 1) {
        throw 'Local hardware inventory omitted core computer or processor data.'
    }
    if ($null -eq $hardwareResult.Data.PSObject.Properties['MemoryModules'] -or
        $null -eq $hardwareResult.Data.PSObject.Properties['FixedDisks'] -or
        @($hardwareResult.Data.FixedDisks).Count -lt 1) {
        throw 'Local hardware inventory did not preserve memory-module and fixed-disk collections.'
    }

    $summaryResult = @(Get-KNATComputerSummary -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $summaryResult -or -not $summaryResult.Succeeded -or
        $summaryResult.Data.PSObject.TypeNames -notcontains 'KNAT.ComputerSummary') {
        throw 'Local computer summary did not return a successful typed result.'
    }
    if ([string]::IsNullOrWhiteSpace([string]$summaryResult.Data.OperatingSystem) -or
        [string]::IsNullOrWhiteSpace([string]$summaryResult.Data.Manufacturer) -or
        $summaryResult.Data.Uptime -isnot [timespan]) {
        throw 'Local computer summary omitted required operating-system or hardware data.'
    }
    if ($summaryResult.ReadOnly -ne $true -or $summaryResult.Changed) {
        throw 'Local computer summary was not read-only.'
    }
    $inventoryOperations = @(Get-KNATOperation -OperationRoot $inventoryTestRoot -Tail 10)
    $inventoryResults = @(Get-ChildItem -LiteralPath $inventoryTestRoot -Filter results.jsonl -File -Recurse)
    if ($inventoryOperations.Count -ne 3 -or $inventoryResults.Count -ne 3) {
        throw 'Inventory operations did not persist three operation and result records.'
    }


    $networkResult = @(Get-KNATNetworkInventory -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $networkResult -or -not $networkResult.Succeeded -or
        $networkResult.Data.PSObject.TypeNames -notcontains 'KNAT.NetworkInventory' -or
        $null -eq $networkResult.Data.Adapters) {
        throw 'Local network inventory did not return a successful typed result.'
    }

    $sessionResult = @(Get-KNATSession -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $sessionResult -or -not $sessionResult.Succeeded -or
        $sessionResult.Data.PSObject.TypeNames -notcontains 'KNAT.SessionInventory' -or
        $null -eq $sessionResult.Data.Sessions) {
        throw 'Local session inventory did not return a successful typed result.'
    }

    # 0.23.0: the read-only endpoint commands, against the local computer only.
    $signedInReport = Get-KNATSignedInUser -ComputerName '.' -SkipDirectoryLookup -TimeoutSeconds 120
    if ($null -eq $signedInReport -or $signedInReport.PSObject.TypeNames -notcontains 'KNAT.SignedInUserReport' -or
        -not $signedInReport.Reachable -or $signedInReport.DirectoryLookup -ne 'Skipped' -or $null -eq $signedInReport.Sessions) {
        throw 'The local signed-in user report did not return a reachable typed result.'
    }
    $overviewResult = @(Get-KNATEndpointOverview -InputObject '.' -SkipDirectoryLookup -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $overviewResult -or -not $overviewResult.Succeeded -or -not $overviewResult.ReadOnly -or
        $overviewResult.Data.PSObject.TypeNames -notcontains 'KNAT.EndpointOverview' -or
        [string]::IsNullOrWhiteSpace([string]$overviewResult.Data.OperatingSystem) -or
        $overviewResult.Data.Uptime -isnot [timespan] -or [string]::IsNullOrWhiteSpace([string]$overviewResult.Data.UptimeText)) {
        throw 'The local endpoint overview did not return a successful typed result.'
    }

    $restartResult = @(Test-KNATPendingRestart -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $restartResult -or -not $restartResult.Succeeded -or
        $restartResult.Data.PSObject.TypeNames -notcontains 'KNAT.PendingRestart' -or
        $restartResult.Data.State -notin @('Pending', 'NotPending', 'Partial', 'Unknown')) {
        throw 'Local pending-restart inventory did not return a valid evidence state.'
    }

    $softwareResult = @(Get-KNATInstalledSoftware -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 300 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $softwareResult -or -not $softwareResult.Succeeded -or
        $softwareResult.Data.PSObject.TypeNames -notcontains 'KNAT.InstalledSoftwareInventory' -or
        $null -eq $softwareResult.Data.Applications) {
        throw 'Local installed-software inventory did not return a successful typed result.'
    }
    foreach ($application in @($softwareResult.Data.Applications)) {
        if ($null -ne $application.PSObject.Properties['UninstallString'] -or
            $null -ne $application.PSObject.Properties['QuietUninstallString']) {
            throw 'Installed-software inventory exposed a raw uninstall command.'
        }
    }


    $processResult = @(Get-KNATProcess -InputObject '.' -ProcessId $PID -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $processResult -or -not $processResult.Succeeded -or
        $processResult.Data.PSObject.TypeNames -notcontains 'KNAT.ProcessInventory' -or
        @($processResult.Data.Processes | Where-Object ProcessId -eq $PID).Count -ne 1) {
        throw 'Local process inventory did not return the current PowerShell process.'
    }
    if ($null -ne $processResult.Data.Processes[0].CommandLine -or
        $null -ne $processResult.Data.Processes[0].Owner) {
        throw 'Process owner or command line was returned without explicit selection.'
    }

    $serviceResult = @(Get-KNATService -InputObject '.' -Name 'Winmgmt' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $serviceResult -or -not $serviceResult.Succeeded -or
        $serviceResult.Data.PSObject.TypeNames -notcontains 'KNAT.ServiceInventory' -or
        @($serviceResult.Data.Services | Where-Object Name -eq 'Winmgmt').Count -ne 1) {
        throw 'Local service inventory did not return the Windows Management Instrumentation service.'
    }

    $printerResult = @(Get-KNATPrinter -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $printerResult -or -not $printerResult.Succeeded -or
        $printerResult.Data.PSObject.TypeNames -notcontains 'KNAT.PrinterInventory' -or
        $null -eq $printerResult.Data.Printers) {
        throw 'Local printer inventory did not return a successful typed result.'
    }

    $printJobResult = @(Get-KNATPrintJob -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $printJobResult -or -not $printJobResult.Succeeded -or
        $printJobResult.Data.PSObject.TypeNames -notcontains 'KNAT.PrintJobInventory' -or
        $null -eq $printJobResult.Data.Jobs) {
        throw 'Local print-job inventory did not return a successful typed result.'
    }

    $bitLockerResult = @(Get-KNATBitLockerStatus -InputObject '.' -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    # BitLocker's WMI namespace answers administrators only: without elevation a clean access
    # refusal is the expected result.
    $selfTestPrincipal = New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())
    $bitLockerRefusedAsExpected = ($null -ne $bitLockerResult -and -not $bitLockerResult.Succeeded -and
        [string]$bitLockerResult.Status -eq 'AccessDenied' -and
        -not $selfTestPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))
    if ($bitLockerRefusedAsExpected) {
        # Nothing was collected, so there is nothing to check for recovery information.
    }
    elseif ($null -eq $bitLockerResult -or -not $bitLockerResult.Succeeded -or
        $bitLockerResult.Data.PSObject.TypeNames -notcontains 'KNAT.BitLockerStatus' -or
        $null -eq $bitLockerResult.Data.Volumes) {
        $bitLockerStatusText = if ($null -eq $bitLockerResult) { 'no result' } else { [string]$bitLockerResult.Status }
        throw ('Local BitLocker status inventory did not return a successful typed result (status: {0}).' -f $bitLockerStatusText)
    }
    $bitLockerJson = if ($bitLockerRefusedAsExpected) { '{}' } else { ConvertTo-Json -InputObject $bitLockerResult.Data -Depth 12 -Compress }
    if ($bitLockerJson -match '\b\d{6}-\d{6}-\d{6}-\d{6}-\d{6}-\d{6}-\d{6}-\d{6}\b' -or
        $bitLockerJson -match 'VolumeKeyProtectorID') {
        throw 'BitLocker status inventory exposed recovery information or protector identifiers.'
    }


    $connectionResult = @(Get-KNATNetworkConnection -InputObject '.' -Protocol 'Tcp' -MaxRecords 50 -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $connectionResult -or -not $connectionResult.Succeeded -or
        $connectionResult.Data.PSObject.TypeNames -notcontains 'KNAT.NetworkConnectionInventory' -or
        $connectionResult.Data.ConnectionCount -gt 50) {
        throw 'Local network-connection inventory did not return a bounded typed result.'
    }
    $connectionSourceText = (@(
        'Source\KNAT\Private\Inventory\Get-KNATNetworkConnectionInventoryTarget.ps1',
        'Source\KNAT\Public\Inventory\Get-KNATNetworkConnection.ps1'
    ) | ForEach-Object { [IO.File]::ReadAllText((Join-Path -Path $sourceRoot -ChildPath $_)) }) -join "`n"
    if ($connectionSourceText -match 'Resolve-DnsName|System\.Net\.Dns|\[Net\.Dns\]|GetHostEntry|GetHostAddresses|GetHostByAddress') {
        throw 'Network-connection inventory performs a DNS lookup.'
    }

    $eventResult = @(Get-KNATEvent -InputObject '.' -LogName 'System' -StartTime ([datetime]::Now.AddDays(-7)) -MaxEvents 1 -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $eventResult -or -not $eventResult.Succeeded -or
        $eventResult.Data.PSObject.TypeNames -notcontains 'KNAT.EventInventory' -or
        $eventResult.Data.EventCount -gt 1) {
        throw 'Local generic event inventory did not return a bounded typed result.'
    }
    $emptyEventStart = [datetime]'2000-01-01T00:00:00'
    $emptyEventResult = @(Get-KNATEvent -InputObject '.' -LogName 'System' -StartTime $emptyEventStart -EndTime $emptyEventStart.AddMinutes(1) -MaxEvents 1 -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $emptyEventResult -or -not $emptyEventResult.Succeeded -or
        $emptyEventResult.Data.EventCount -ne 0) {
        throw 'An event query with no matching events did not return a successful empty result.'
    }

    $securityLogAccessible = $true
    try {
        $null = Get-WinEvent -FilterHashtable @{
            LogName = 'Security'
            Id = 4624
            StartTime = [datetime]::Now.AddMinutes(-5)
            EndTime = [datetime]::Now
        } -MaxEvents 1 -ErrorAction Stop
    }
    catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*' -or
            $_.Exception.Message -match 'No events were found') {
            $securityLogAccessible = $true
        }
        elseif ($_.Exception -is [System.UnauthorizedAccessException] -or
            $_.Exception.Message -match 'Access is denied|access denied|unauthorized|privilege') {
            $securityLogAccessible = $false
        }
        else { throw }
    }

    $logonResult = @(Get-KNATLogonEvent -InputObject '.' -EventType SuccessfulLogon -StartTime ([datetime]::Now.AddMinutes(-5)) -MaxEvents 5 -ThrottleLimit 1 -OperationRoot $inventoryTestRoot)[0]
    if ($securityLogAccessible) {
        if ($null -eq $logonResult -or -not $logonResult.Succeeded -or
            $logonResult.Data.PSObject.TypeNames -notcontains 'KNAT.LogonEventInventory' -or
            $logonResult.Data.EventCount -gt 5) {
            throw 'Accessible local Security log did not return a bounded typed logon result.'
        }
    }
    else {
        if ($null -eq $logonResult -or $logonResult.Succeeded -or
            $logonResult.Status -ne 'AccessDenied' -or
            $logonResult.Error.Category -ne 'Authorization') {
            throw 'Security-log access denial was not returned as an explicit typed authorization result.'
        }
    }

    $syntheticLogon = & $module {
        $event = [pscustomobject]@{
            ComputerName = 'TEST-PC'
            TimeCreated = [datetime]::UtcNow
            RecordId = [long]42
            Id = [int]4624
            EventData = [ordered]@{
                TargetUserName = 'Test.User'
                TargetDomainName = 'TEST'
                LogonType = '2'
                IpAddress = '127.0.0.1'
                AuthenticationPackageName = 'Kerberos'
            }
            Message = 'Synthetic logon event.'
        }
        ConvertTo-KNATLogonEventRecord -Event $event -EventTypeMap ([ordered]@{ SuccessfulLogon = 4624 })
    }
    if ($syntheticLogon.PSObject.TypeNames -notcontains 'KNAT.LogonEventRecord' -or
        $syntheticLogon.EventType -ne 'SuccessfulLogon' -or
        $syntheticLogon.TargetUserName -ne 'Test.User' -or
        $syntheticLogon.LogonType -ne 2) {
        throw 'Synthetic logon-event transformation did not return the expected typed record.'
    }

    $updateEventResult = @(Get-KNATWindowsUpdateEvent -InputObject '.' -StartTime ([datetime]::Now.AddDays(-365)) -MaxEvents 1 -ThrottleLimit 1 -TimeoutSeconds 120 -OperationRoot $inventoryTestRoot)[0]
    if ($null -eq $updateEventResult -or -not $updateEventResult.Succeeded -or
        $updateEventResult.Data.PSObject.TypeNames -notcontains 'KNAT.WindowsUpdateEventInventory' -or
        $updateEventResult.Data.EventCount -gt 1) {
        throw 'Local Windows Update event inventory did not return a bounded typed result.'
    }
    foreach ($localResult in @($osResult, $hardwareResult, $summaryResult, $networkResult, $sessionResult,
            $restartResult, $softwareResult, $processResult, $serviceResult, $printerResult, $printJobResult,
            $connectionResult, $eventResult, $emptyEventResult, $updateEventResult)) {
        $transportProperty = $localResult.PSObject.Properties['Transport']
        $transport = if ($null -eq $transportProperty) { '' } else { [string]$transportProperty.Value }
        if (-not [string]::IsNullOrEmpty($transport) -and $transport -notlike 'Local*') {
            throw "Local inventory used the remote transport '$transport'."
        }
    }


    $healthState = & $module {
        $os = [pscustomobject]@{ SystemDrive='C:' }
        $lowHardware = [pscustomobject]@{ FixedDisks=@([pscustomobject]@{ DeviceId='C:'; FreePercent=4 }) }
        $restart = [pscustomobject]@{ State='Pending'; IsPending=$true }
        $endpoint = New-KNATEndpointHealthData -ComputerName 'PC01' -OperatingSystemData $os `
            -HardwareData $lowHardware -PendingRestartData $restart
        $configMgr = New-KNATConfigMgrClientHealthData -ComputerName 'PC01' `
            -Service ([pscustomobject]@{ State='Stopped'; StartMode='Auto' }) -ClientVersion '5.00.0000.0000'
        $tanium = New-KNATTaniumClientHealthData -ComputerName 'PC01' `
            -Service ([pscustomobject]@{ State='Running'; StartMode='Auto' }) -ClientVersion '7.5.0' `
            -ServerNames @('tanium.example.mil')
        $update = New-KNATWindowsUpdateStatusData -ComputerName 'PC01' `
            -Service ([pscustomobject]@{ State='Running'; StartMode='Manual' }) `
            -UpdateServer 'https://wsus.example.mil' -NoAutoUpdate 0 -PendingRestartData $restart
        $security = New-KNATEndpointSecurityHealthData -ComputerName 'PC01' `
            -Service ([pscustomobject]@{ State='Running'; StartMode='Auto' }) -AgentVersion '5.7.0' `
            -ManagementServerNames @('epo.example.mil')
        $baseline = New-KNATWindowsBaselineData -ComputerName 'PC01' `
            -OperatingSystemData ([pscustomobject]@{ ProductName='Windows 11'; DisplayVersion='24H2'; FullBuild='26100.1000' }) `
            -HardwareData ([pscustomobject]@{ Manufacturer='Contoso'; Model='Model X' }) -OemModel 'SDC 26-01'
        $assessment = New-KNATHealthAssessmentData -ComputerName 'PC01' -EndpointHealth $endpoint `
            -ConfigMgrHealth $configMgr -TaniumHealth $tanium -WindowsUpdateStatus $update `
            -EndpointSecurityHealth $security -WindowsBaseline $baseline
        [pscustomobject]@{ Endpoint=$endpoint; ConfigMgr=$configMgr; Tanium=$tanium; Update=$update; Security=$security; Baseline=$baseline; Assessment=$assessment }
    }
    if ($healthState.Endpoint.PSObject.TypeNames[0] -ne 'KNAT.EndpointHealth' -or $healthState.Endpoint.State -ne 'Critical') {
        throw 'Synthetic endpoint-health assessment failed.'
    }
    if ($healthState.ConfigMgr.PSObject.TypeNames[0] -ne 'KNAT.ConfigMgrClientHealth' -or $healthState.ConfigMgr.State -ne 'Warning') {
        throw 'Synthetic ConfigMgr client-health assessment failed.'
    }
    if ($healthState.Tanium.PSObject.TypeNames[0] -ne 'KNAT.TaniumClientHealth' -or @($healthState.Tanium.ServerNames).Count -ne 0) {
        throw 'Synthetic Tanium client-health assessment failed or exposed server names by default.'
    }
    if ($healthState.Update.PSObject.TypeNames[0] -ne 'KNAT.WindowsUpdateStatus' -or
        $healthState.Update.ApplicableUpdatesEvaluated -or $healthState.Update.ComplianceEvaluated -or $healthState.Update.ScanInitiated -or
        $null -ne $healthState.Update.LatestInstalledHotFix -or @($healthState.Update.InstalledHotFixes).Count -ne 0) {
        throw 'Synthetic Windows Update status incorrectly claimed a scan, applicability, or compliance result.'
    }

    if ($healthState.Security.PSObject.TypeNames[0] -ne 'KNAT.EndpointSecurityHealth' -or
        $healthState.Security.State -ne 'Healthy' -or @($healthState.Security.ManagementServerNames).Count -ne 0 -or
        $healthState.Security.ComplianceEvaluated -or $healthState.Security.ScanInitiated) {
        throw 'Synthetic endpoint-security health failed or exposed management server names by default.'
    }
    if ($healthState.Baseline.PSObject.TypeNames[0] -ne 'KNAT.WindowsBaseline' -or
        $healthState.Baseline.StandardDesktopConfigurationVersion -ne 'SDC 26-01' -or $healthState.Baseline.ComplianceEvaluated) {
        throw 'Synthetic Windows baseline evidence failed or claimed compliance.'
    }
    if ($healthState.Assessment.PSObject.TypeNames[0] -ne 'KNAT.HealthAssessment' -or
        $healthState.Assessment.OverallState -ne 'Critical' -or $healthState.Assessment.AvailableComponentCount -ne 6 -or
        $healthState.Assessment.ComplianceEvaluated -or $healthState.Assessment.ScansInitiated -or $healthState.Assessment.RemediationAttempted) {
        throw 'Synthetic consolidated health assessment failed or claimed an action or compliance result.'
    }
    $healthReportPath = Join-Path -Path $inventoryTestRoot -ChildPath 'synthetic-health.csv'
    $healthArtifact = $healthState.Assessment | Export-KNATHealthReport -Path $healthReportPath -Format Csv
    if ($healthArtifact.PSObject.TypeNames[0] -ne 'KNAT.HealthReportArtifact' -or
        $healthArtifact.RecordCount -ne 1 -or -not (Test-Path -LiteralPath $healthReportPath -PathType Leaf)) {
        throw 'The local health report did not export successfully.'
    }
    $networkHealthReportRejected = $false
    try {
        $healthState.Assessment | Export-KNATHealthReport -Path '\\server\share\health.json' -Format Json -ErrorAction Stop | Out-Null
    }
    catch {
        $networkHealthReportRejected = $true
    }
    if (-not $networkHealthReportRejected) {
        throw 'A UNC health report path was not rejected before file access.'
    }

    $directoryState = & $module {
        $escaped = Escape-KNATLdapFilterValue -Value 'A*(B)\C'
        $userFilter = New-KNATADUserFilter -DisplayName 'A*(B)' -MatchMode StartsWith -Enabled $true
        $computerFilter = New-KNATADComputerFilter -Name 'PC-01' -MatchMode Exact
        $groupFilter = New-KNATADGroupFilter -Name 'Admins' -Category Security -Scope Global
        $enabledOnlyUserFilter = New-KNATADUserFilter -Enabled $true
        $disabledOnlyUserFilter = New-KNATADUserFilter -Enabled $false
        $enabledOnlyComputerFilter = New-KNATADComputerFilter -Enabled $true
        $disabledOnlyComputerFilter = New-KNATADComputerFilter -Enabled $false
        $mailEnabledGroupFilter = New-KNATADGroupFilter -Name 'Mail Group' -MailEnabled $true
        $mailDisabledGroupFilter = New-KNATADGroupFilter -Name 'Nonmail Group' -MailEnabled $false
        $profile = [pscustomobject]@{ Name='Test'; Domain='example.mil' }
        $guid = [guid]::NewGuid()
        $fileTime = [datetime]::UtcNow.AddDays(-1).ToFileTimeUtc()
        $user = ConvertTo-KNATADUserSearchResult -Row ([ordered]@{
            displayName=@('Doe, Test'); cn=@('Doe, Test'); sAMAccountName=@('1234567890a')
            userAccountControl=@([int64]512); distinguishedName=@('CN=Doe Test,DC=example,DC=mil')
            objectGUID=@($guid.ToByteArray()); lastLogonTimestamp=@($fileTime)
        }) -DomainProfile $profile
        $computer = ConvertTo-KNATADComputerSearchResult -Row ([ordered]@{
            name=@('PC-01'); dNSHostName=@('pc-01.example.mil'); userAccountControl=@([int64]4096)
            distinguishedName=@('CN=PC-01,DC=example,DC=mil'); objectGUID=@($guid.ToByteArray())
        }) -DomainProfile $profile
        $group = ConvertTo-KNATADGroupSearchResult -Row ([ordered]@{
            cn=@('Admins'); sAMAccountName=@('Admins'); groupType=@([int64]-2147483646)
            distinguishedName=@('CN=Admins,DC=example,DC=mil'); objectGUID=@($guid.ToByteArray())
        }) -DomainProfile $profile
        [pscustomobject]@{
            Escaped=$escaped; UserFilter=$userFilter; ComputerFilter=$computerFilter
            GroupFilter=$groupFilter; EnabledOnlyUserFilter=$enabledOnlyUserFilter
            DisabledOnlyUserFilter=$disabledOnlyUserFilter
            EnabledOnlyComputerFilter=$enabledOnlyComputerFilter
            DisabledOnlyComputerFilter=$disabledOnlyComputerFilter
            MailEnabledGroupFilter=$mailEnabledGroupFilter
            MailDisabledGroupFilter=$mailDisabledGroupFilter
            User=$user; Computer=$computer; Group=$group; ExpectedGuid=$guid
        }
    }
    if ($directoryState.Escaped -ne 'A\2a\28B\29\5cC') { throw 'LDAP filter escaping returned an unexpected value.' }
    if ($directoryState.UserFilter -match 'A\*\(B\)' -or $directoryState.UserFilter -notmatch '\\2a\\28B\\29') { throw 'User LDAP filter did not escape supplied values.' }
    if ($directoryState.ComputerFilter -notmatch '\(cn=PC-01\)' -or $directoryState.GroupFilter -notmatch '2147483648') { throw 'Computer or group LDAP filter construction failed.' }
    if ($directoryState.EnabledOnlyUserFilter -notmatch '!\(userAccountControl' -or
        $directoryState.DisabledOnlyUserFilter -notmatch '\(userAccountControl' -or
        $directoryState.DisabledOnlyUserFilter -match '!\(userAccountControl' -or
        $directoryState.EnabledOnlyComputerFilter -notmatch '!\(userAccountControl' -or
        $directoryState.DisabledOnlyComputerFilter -notmatch '\(userAccountControl' -or
        $directoryState.DisabledOnlyComputerFilter -match '!\(userAccountControl' -or
        $directoryState.MailEnabledGroupFilter -notmatch '\(mail=\*\)' -or
        $directoryState.MailEnabledGroupFilter -match '!\(mail=\*\)' -or
        $directoryState.MailDisabledGroupFilter -notmatch '!\(mail=\*\)') {
        throw 'Boolean Active Directory filters did not preserve true and false values.'
    }
    if ($directoryState.User.PSObject.TypeNames[0] -ne 'KNAT.AD.UserSearchResult' -or -not $directoryState.User.Enabled -or
        $directoryState.User.ObjectGuid -isnot [guid] -or $directoryState.User.ObjectGuid -ne $directoryState.ExpectedGuid) {
        throw 'Synthetic user result conversion failed.'
    }
    if ($directoryState.Computer.PSObject.TypeNames[0] -ne 'KNAT.AD.ComputerSearchResult' -or $directoryState.Computer.Name -ne 'PC-01' -or
        $directoryState.Computer.ObjectGuid -isnot [guid] -or $directoryState.Computer.ObjectGuid -ne $directoryState.ExpectedGuid) {
        throw 'Synthetic computer result conversion failed.'
    }
    if ($directoryState.Group.PSObject.TypeNames[0] -ne 'KNAT.AD.GroupSearchResult' -or $directoryState.Group.Category -ne 'Security' -or
        $directoryState.Group.Scope -ne 'Global' -or $directoryState.Group.ObjectGuid -isnot [guid] -or
        $directoryState.Group.ObjectGuid -ne $directoryState.ExpectedGuid) {
        throw 'Synthetic group result conversion failed.'
    }

    $providerState = @(Get-KNATADProvider)
    if ($providerState.Count -ne 2 -or @($providerState.Name) -notcontains 'NativeLdap') { throw 'AD provider discovery returned an unexpected result.' }

    $directoryConfigPath = Join-Path $configurationTestRoot 'knat.directory.json'
    [IO.File]::WriteAllText($directoryConfigPath, '{"ActiveDirectory":{"defaultDomainProfile":"Test","domainProfiles":[{"name":"Test","domain":"example.mil","server":"dc.example.mil","searchBase":"DC=example,DC=mil","enabled":true,"preferredProvider":"NativeLdap"}]}}', $encoding)
    $directoryValidation = Test-KNATConfiguration -Path $directoryConfigPath
    if (-not $directoryValidation.IsValid) { throw "Valid Active Directory profile was rejected: $($directoryValidation.Errors -join ' ')" }
    $configuredDirectory = Get-KNATConfiguration -UserConfigurationPath $directoryConfigPath -LastValidConfigurationPath (Join-Path $configurationTestRoot 'directory.last-valid.json')
    $resolvedDirectoryProfile = & $module { param($configuration) Get-KNATADDomainProfile -Configuration $configuration } $configuredDirectory
    if ($resolvedDirectoryProfile.Name -ne 'Test' -or $resolvedDirectoryProfile.SearchBase -ne 'DC=example,DC=mil') { throw 'Configured Active Directory profile did not resolve.' }


    $directoryDetailState = & $module {
        $guid=[guid]::NewGuid(); $profile=[pscustomobject]@{Name='Test';Domain='example.mil'}
        $row=[ordered]@{cn=@('Test User');displayName=@('Test User');sAMAccountName=@('test.user');distinguishedName=@('CN=Test User,DC=example,DC=mil');objectGUID=@($guid.ToByteArray());userAccountControl=@([int64]512);memberOf=@('CN=A,DC=example,DC=mil','CN=B,DC=example,DC=mil')}
        $resolution=[pscustomobject]@{ObjectType='User';Identity='test.user';Row=$row;DomainProfile=$profile;Provider='Synthetic'}
        $detail=ConvertTo-KNATADObjectDetail -Resolution $resolution -DetailLevel Standard -Properties @('cn','objectGUID','memberOf','userAccountControl')
        $identityFilter=New-KNATADIdentityFilter -ObjectType User -Identity 'A*(B)'
        $transitiveFilter=New-KNATADMembershipFilter -MemberDistinguishedName 'CN=Test,DC=example,DC=mil' -Mode Transitive
        $memberFilter=New-KNATADGroupMemberFilter -GroupDistinguishedName 'CN=Group,DC=example,DC=mil' -PrimaryGroupToken 513
        $member=ConvertTo-KNATADGroupMemberRecord -Row ([ordered]@{objectClass=@('top','person','organizationalPerson','user','computer');name=@('PC01');sAMAccountName=@('PC01$');userAccountControl=@([int64]4096)}) -DomainProfile $profile
        $primaryGroupSid=Get-KNATADPrimaryGroupSid -ObjectSid 'S-1-5-21-1-2-3-1104' -PrimaryGroupId 513
        $binarySid=ConvertTo-KNATADSIdString -Value ([byte[]](1,5,0,0,0,0,0,5,21,0,0,0,1,0,0,0,2,0,0,0,3,0,0,0,80,4,0,0))
        $a=[pscustomobject]@{GroupName='A';SamAccountName='A';DistinguishedName='CN=A,DC=x';ObjectGuid=[guid]::NewGuid();Category='Security';Scope='Global';MembershipType='Direct'}
        $b=[pscustomobject]@{GroupName='B';SamAccountName='B';DistinguishedName='CN=B,DC=x';ObjectGuid=[guid]::NewGuid();Category='Security';Scope='Global';MembershipType='Nested'}
        $c=[pscustomobject]@{GroupName='C';SamAccountName='C';DistinguishedName='CN=C,DC=x';ObjectGuid=[guid]::NewGuid();Category='Distribution';Scope='Universal';MembershipType='Direct'}
        $comparison=@(Compare-KNATADMembershipCollection -ReferenceMembership @($a,$b) -DifferenceMembership @($b,$c))
        [pscustomobject]@{Guid=$guid;Detail=$detail;IdentityFilter=$identityFilter;TransitiveFilter=$transitiveFilter;MemberFilter=$memberFilter;Member=$member;PrimaryGroupSid=$primaryGroupSid;BinarySid=$binarySid;Comparison=$comparison}
    }
    if ($directoryDetailState.Detail.PSObject.TypeNames[0] -ne 'KNAT.AD.ObjectDetail' -or $directoryDetailState.Detail.ObjectGuid -ne $directoryDetailState.Guid -or @($directoryDetailState.Detail.Attributes.memberOf).Count -ne 2) { throw 'Synthetic Active Directory detail conversion failed.' }
    if ($directoryDetailState.IdentityFilter -notmatch '\\2a\\28B\\29') { throw 'Exact Active Directory identity filter did not escape metacharacters.' }
    if ($directoryDetailState.TransitiveFilter -notmatch '1\.2\.840\.113556\.1\.4\.1941' -or $directoryDetailState.MemberFilter -notmatch 'primaryGroupID=513') { throw 'Membership LDAP filter construction failed.' }
    if ($directoryDetailState.Member.ObjectType -ne 'Computer') { throw 'Synthetic group member classification failed.' }
    if ($directoryDetailState.PrimaryGroupSid -ne 'S-1-5-21-1-2-3-513' -or $directoryDetailState.BinarySid -ne 'S-1-5-21-1-2-3-1104') { throw 'Primary group SID derivation failed.' }
    if (@($directoryDetailState.Comparison | Where-Object ComparisonState -eq 'Both').Count -ne 1 -or @($directoryDetailState.Comparison | Where-Object ComparisonState -eq 'ReferenceOnly').Count -ne 1 -or @($directoryDetailState.Comparison | Where-Object ComparisonState -eq 'DifferenceOnly').Count -ne 1) { throw 'Synthetic membership comparison failed.' }
    $invalidPropertyRejected=$false
    try { $null=& $module { Get-KNATADDetailPropertySet -ObjectType User -Property 'bad*name' } } catch { $invalidPropertyRejected=$true }
    if (-not $invalidPropertyRejected) { throw 'Invalid Active Directory detail property was accepted.' }

    foreach ($privateInventoryName in @(
        'New-KNATCimQueryContext', 'Remove-KNATCimQueryContext',
        'Invoke-KNATCimQuery', 'Get-KNATCimRegistryValue',
        'Invoke-KNATInventoryOperation', 'Get-KNATOperatingSystemInventoryTarget',
        'Get-KNATHardwareInventoryTarget', 'Get-KNATComputerSummaryTarget',
        'Get-KNATProcessInventoryTarget', 'Get-KNATServiceInventoryTarget',
        'Get-KNATPrinterInventoryTarget', 'Get-KNATPrintJobInventoryTarget',
        'Get-KNATBitLockerStatusTarget', 'Get-KNATObjectPropertyValue',
        'ConvertTo-KNATLogonEventRecord', 'Get-KNATEventDataValue'
    )) {
        if ($null -ne (Get-Command -Name $privateInventoryName -ErrorAction SilentlyContinue)) {
            throw "Private inventory function was unexpectedly exported: $privateInventoryName"
        }
    }

    foreach ($privateHealthName in @(
        'Get-KNATEndpointSecurityHealthTarget', 'Get-KNATWindowsBaselineTarget',
        'Get-KNATHealthAssessmentTarget', 'New-KNATEndpointSecurityHealthData',
        'New-KNATWindowsBaselineData', 'New-KNATHealthAssessmentData',
        'ConvertTo-KNATHealthReportRow', 'Resolve-KNATLocalHealthReportPath'
    )) {
        if ($null -ne (Get-Command -Name $privateHealthName -ErrorAction SilentlyContinue)) {
            throw "Private health function was unexpectedly exported: $privateHealthName"
        }
    }

    foreach ($privateDirectoryName in @(
        'Escape-KNATLdapFilterValue', 'ConvertTo-KNATLdapAssertion',
        'Get-KNATADDomainProfile', 'Invoke-KNATADSearch',
        'New-KNATADUserFilter', 'New-KNATADComputerFilter', 'New-KNATADGroupFilter',
        'New-KNATADIdentityFilter', 'Get-KNATADObjectRow', 'ConvertTo-KNATADObjectDetail',
        'Get-KNATADGroupMembershipInternal', 'Compare-KNATADMembershipCollection',
        'ConvertTo-KNATADSIdString', 'Get-KNATADPrimaryGroupSid',
        'Resolve-KNATADGroupSecurityIdentifier',
        'New-KNATADOrganizationalUnitFilter', 'New-KNATADAccountReportFilter',
        'New-KNATADAdministrativeAccountFilter', 'New-KNATADOrganizationalMailboxFilter',
        'ConvertTo-KNATADOrganizationalUnitResult', 'ConvertTo-KNATADAccountReportRecord',
        'ConvertTo-KNATADAdministrativeAccountResult', 'ConvertTo-KNATADOrganizationalMailboxResult',
        'Get-KNATDRACommand', 'Get-KNATDRACommandName', 'Get-KNATDRAObjectDistinguishedName',
        'Get-KNATDnsDomainFromDistinguishedName', 'Get-KNATDRAModuleState',
        'Invoke-KNATDRAGroupMoveCommand', 'Invoke-KNATDRARead', 'Split-KNATDistinguishedName',
        'Start-KNATDRAInstaller', 'Wait-KNATDRAGroupMoveVerification', 'New-KNATDRARequestRecord',
        'Get-KNATFileSha256', 'Get-KNATModuleIntegrity', 'Resolve-KNATLocalSupportBundlePath'
    )) {
        if ($null -ne (Get-Command -Name $privateDirectoryName -ErrorAction SilentlyContinue)) {
            throw "Private directory function was unexpectedly exported: $privateDirectoryName"
        }
    }

    $privateLoggingNames = @(
        'Get-KNATLogPath'
        'New-KNATLogEvent'
        'Protect-KNATLogData'
        'Test-KNATSensitiveLogName'
        'Write-KNATJsonLine'
        'Write-KNATLogEvent'
    )
    foreach ($privateLoggingName in $privateLoggingNames) {
        if ($null -ne (Get-Command -Name $privateLoggingName -ErrorAction SilentlyContinue)) {
            throw "Private logging function was unexpectedly exported: $privateLoggingName"
        }
    }

    $privateFactoryNames = @(
        'New-KNATErrorRecord'
        'New-KNATOperation'
        'New-KNATTargetResult'
    )
    foreach ($privateFactoryName in $privateFactoryNames) {
        if ($null -ne (Get-Command -Name $privateFactoryName -ErrorAction SilentlyContinue)) {
            throw "Private result factory was unexpectedly exported: $privateFactoryName"
        }
    }
    foreach ($privateHelperName in @('ConvertTo-KNATCsvSafeValue', 'Read-KNATSharedTextFile', 'Read-KNATJsonLinesFile', 'Get-KNATCsvRecordLineNumber', 'Resolve-KNATFileSystemPath', 'ConvertTo-KNATSafeJsonErrorDetail', 'Get-KNATGuiConfigurationNotice', 'ConvertTo-KNATGuiJsonValue', 'Get-KNATCimOperationTimeout', 'ConvertTo-KNATCimTimeoutException')) {
        if ($null -ne (Get-Command -Name $privateHelperName -ErrorAction SilentlyContinue)) {
            throw "Private file helper was unexpectedly exported: $privateHelperName"
        }
    }


    $launcherPath = Join-Path -Path $sourceRoot -ChildPath 'Launcher\KNAT.ps1'
    $launcherValidation = & $launcherPath -ValidateOnly
    $resolvedManifestPath = (Resolve-Path -LiteralPath $moduleManifest).ProviderPath
    if ($launcherValidation.PSObject.TypeNames[0] -ne 'KNAT.LauncherValidation' -or
        -not $launcherValidation.IsValid -or
        $launcherValidation.ModulePath -ne $resolvedManifestPath -or
        [version]$launcherValidation.ModuleVersion -ne $expectedModuleVersion) {
        throw 'The stable launcher did not resolve and validate the exact development module manifest.'
    }

    $null = New-Item -Path $applicationTestRoot -ItemType Directory -Force
    $applicationLogPath = Join-Path -Path $applicationTestRoot -ChildPath 'application.jsonl'
    $applicationUserPath = Join-Path -Path $applicationTestRoot -ChildPath 'knat.user.json'
    $applicationLastValidPath = Join-Path -Path $applicationTestRoot -ChildPath 'knat.last-valid.json'
    $applicationSession = Start-KNAT `
        -Mode 'CommandLine' `
        -UserConfigurationPath $applicationUserPath `
        -LastValidConfigurationPath $applicationLastValidPath `
        -LogPath $applicationLogPath `
        -PassThru

    if ($applicationSession.PSObject.TypeNames[0] -ne 'KNAT.ApplicationSession' -or
        $applicationSession.Status -ne 'Initialized' -or
        $applicationSession.SelectedMode -ne 'CommandLine' -or
        $applicationSession.ModeState -ne 'Ready' -or
        $applicationSession.Duration -isnot [timespan] -or
        $applicationSession.IdentityContext.PSObject.TypeNames[0] -ne 'KNAT.IdentityContext') {
        throw 'Start-KNAT did not return a valid command-line application session.'
    }

    $applicationEvents = @(Get-KNATLog -Path $applicationLogPath -Tail 10)
    $applicationEventTypes = @($applicationEvents.EventType)
    foreach ($expectedEventType in @('ApplicationStarted', 'ConfigurationLoaded', 'ApplicationClosed')) {
        if ($applicationEventTypes -notcontains $expectedEventType) {
            throw "Application lifecycle log is missing event type: $expectedEventType"
        }
    }
    $sessionEventIds = @($applicationEvents.OperationId | Select-Object -Unique)
    if ($sessionEventIds.Count -ne 1 -or [guid][string]$sessionEventIds[0] -ne $applicationSession.SessionId) {
        throw 'Application lifecycle events did not use the application session identifier consistently.'
    }

    $guiXamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
    [xml]$guiXaml = [IO.File]::ReadAllText($guiXamlPath)
    $guiNamespace = New-Object System.Xml.XmlNamespaceManager $guiXaml.NameTable
    $guiNamespace.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
    foreach ($requiredControlName in @(
        'SessionText', 'WorkspaceTabControl', 'TargetTextBox', 'SummaryButton',
        'EndpointWorkspaceTabItem', 'DirectoryWorkspaceTabItem', 'DiagnosticsWorkspaceTabItem', 'DirectoryViewTabControl',
        'CommandBar', 'CommandPaletteTextBox', 'GaugeItemsControl', 'EndpointConnectButton', 'EndpointElevateButton',
        'EndpointBackButton', 'EndpointConsoleTileButton', 'EndpointPowerTileButton', 'EndpointPolicyTileButton',
        'EndpointSoftwareTileButton', 'EndpointInventoryTileButton', 'EndpointHealthTileButton',
        'EndpointProcessTileButton', 'EndpointServiceTileButton', 'EndpointRestartButton', 'EndpointShutdownButton',
        'EndpointSessionComboBox', 'EndpointSessionsRefreshButton', 'EndpointLogOffButton', 'EndpointGroupPolicyButton',
        'EndpointTaniumRestartButton', 'EndpointServiceNameTextBox', 'EndpointServiceListButton',
        'EndpointServiceStartButton', 'EndpointServiceStopButton', 'EndpointServiceRestartButton',
        'EndpointProcessTextBox', 'EndpointProcessListButton', 'EndpointProcessEndButton', 'EndpointPrintClearButton',
        'EndpointDnsFlushButton', 'EndpointInventoryKindComboBox',
        'HealthAssessmentKindComboBox', 'HealthDiskWarningTextBox',
        'HealthDiskCriticalTextBox', 'HealthMaximumHotFixesTextBox', 'HealthAssessmentButton',
        'HealthIncludeTaniumServerCheckBox', 'HealthIncludeSecurityServerCheckBox',
        'HealthReportPathTextBox', 'HealthReportFormatComboBox', 'HealthCreateDirectoryCheckBox',
        'HealthOverwriteCheckBox', 'HealthReportButton',
        'EndpointFilterTextBox', 'EndpointProtocolComboBox', 'EndpointResultLimitComboBox',
        'EndpointLookbackDaysTextBox', 'EndpointIncludeOwnerCheckBox',
        'EndpointIncludeCommandLineCheckBox', 'EndpointIncludeUpdatesCheckBox',
        'EndpointIncludeSystemComponentsCheckBox', 'EndpointAutomaticNotRunningCheckBox',
        'EndpointInteractiveOnlyCheckBox', 'EndpointInventoryButton', 'DirectoryObjectTypeComboBox',
        'DirectoryQueryTextBox', 'DirectoryMatchModeComboBox', 'DirectoryResultLimitComboBox',
        'DirectorySearchButton', 'DirectoryToolObjectTypeComboBox', 'DirectoryIdentityTextBox',
        'DirectoryDifferenceIdentityTextBox', 'DirectoryDetailLevelComboBox',
        'DirectoryMembershipModeComboBox', 'DirectoryToolResultLimitComboBox',
        'DirectoryDetailButton', 'DirectoryMembershipButton', 'DirectoryCompareButton',
        'DirectoryReportKindComboBox', 'DirectoryReportObjectTypeComboBox',
        'DirectoryReportQueryTextBox', 'DirectoryReportMatchModeComboBox',
        'DirectoryReportResultLimitComboBox', 'DirectoryInactiveDaysTextBox',
        'DirectoryIncludeNeverLoggedOnCheckBox', 'DirectoryIncludeDisabledCheckBox',
        'DirectoryReportButton', 'DiagnosticStatusText', 'DiagnosticSnapshotButton',
        'SupportBundlePathTextBox', 'SupportIncludeLogsCheckBox',
        'SupportIncludeConfigurationCheckBox', 'SupportCreateDirectoryCheckBox',
        'SupportOverwriteCheckBox', 'SupportBundleButton',
        'DRAModuleStatusText', 'DRACheckModuleButton',
        'DRAInstallModuleButton', 'DRAQueryObjectTypeComboBox', 'DRAQueryDomainTextBox',
        'DRAQueryIdentityTextBox', 'DRARestServerTextBox', 'DRAQueryAttributesTextBox',
        'DRAQueryTimeoutTextBox', 'DRAVisiblePropertiesOnlyCheckBox', 'DRAQueryButton',
        'DRARequestTypeComboBox', 'DRATargetObjectTypeComboBox', 'DRATargetIdentityTextBox',
        'DRASummaryTextBox', 'DRAParametersTextBox', 'DRARequestRootTextBox', 'DRACreateButton',
        'TaniumWorkspaceTabItem', 'TaniumConnectionStatusText', 'TaniumServerText', 'TaniumApiTokenBox',
        'TaniumTestConnectionButton', 'TaniumTokenHintText', 'TaniumRememberTokenCheckBox',
        'TaniumForgetTokenButton', 'TaniumSmartCardCheckBox', 'TaniumCertificatePanel', 'TaniumCertificateComboBox',
        'TaniumFindCertificatesButton', 'TaniumComputerNameTextBox', 'TaniumEndpointButton',
        'TaniumIncludePrimaryUserCheckBox', 'TaniumApplicationFilterTextBox',
        'TaniumInstalledApplicationsButton', 'TaniumGroupNameTextBox', 'TaniumGroupNameMatchComboBox',
        'TaniumGroupsButton', 'TaniumGroupMembershipButton', 'TaniumQuestionHintText',
        'TaniumQuestionTargetsTextBox', 'TaniumQuestionSensorComboBox', 'TaniumQuestionButton',
        'ResultViewTabControl', 'ResultDataGrid', 'OutputTextBox', 'HistoryDataGrid',
        'ExportButton', 'ClearButton', 'StatusText'
    )) {
        if ($null -eq $guiXaml.SelectSingleNode("//*[@x:Name='$requiredControlName']", $guiNamespace)) {
            throw "The GUI XAML is missing required control: $requiredControlName"
        }
    }
    $guiAvailability = & $module { Get-KNATGuiAvailability }
    if ($guiAvailability.PSObject.TypeNames[0] -ne 'KNAT.GuiAvailability' -or
        [string]::IsNullOrWhiteSpace($guiAvailability.Message)) {
        throw 'GUI availability validation returned an invalid contract.'
    }
    $guiLogPath = Join-Path -Path $applicationTestRoot -ChildPath 'gui-validation.jsonl'
    $guiSession = Start-KNAT `
        -Mode 'Gui' `
        -NoGuiShow `
        -UserConfigurationPath $applicationUserPath `
        -LastValidConfigurationPath $applicationLastValidPath `
        -LogPath $guiLogPath `
        -PassThru
    if ($guiSession.SelectedMode -ne 'Gui' -or
        @('Ready', 'Unavailable') -notcontains $guiSession.ModeState -or
        [string]::IsNullOrWhiteSpace($guiSession.ModeMessage)) {
        throw 'The requested GUI mode did not return a valid readiness state.'
    }
    foreach ($privateGuiFunction in @(
        'Get-KNATGuiAvailability', 'Get-KNATGuiResultNotice', 'Show-KNATMainWindow',
        'Show-KNATMainWindowCore', 'Resolve-KNATLocalGuiExportPath', 'Export-KNATGuiResult',
        'ConvertTo-KNATGuiResultCollection', 'ConvertFrom-KNATGuiDRAParameters',
        'Resolve-KNATGuiOperationRoot', 'ConvertFrom-KNATGuiOperationRequest', 'ConvertTo-KNATGuiOperationRow',
        'Get-KNATGuiOperationList', 'Get-KNATGuiOperationDetail', 'Get-KNATGuiOperationProgress',
        'Get-KNATGuiOperationResult', 'ConvertTo-KNATGuiTargetError', 'Get-KNATGuiDriveType',
        'ConvertFrom-KNATGuiTaniumInput', 'Get-KNATGuiTaniumQuestionConfirmationText'
    )) {
        if ($null -ne (Get-Command -Name $privateGuiFunction -ErrorAction SilentlyContinue)) {
            throw "Private GUI function was unexpectedly exported: $privateGuiFunction"
        }
    }

$guiCoreSource = [IO.File]::ReadAllText((Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
foreach ($requiredGuiCommand in @('Get-KNATOperatingSystemInventory', 'Get-KNATHardwareInventory', 'Get-KNATNetworkInventory', 'Get-KNATSession', 'Test-KNATPendingRestart', 'Get-KNATInstalledSoftware', 'Get-KNATProcess', 'Get-KNATService', 'Get-KNATNetworkConnection', 'Get-KNATPrinter', 'Get-KNATPrintJob', 'Get-KNATBitLockerStatus', 'Get-KNATLogonEvent', 'Get-KNATWindowsUpdateEvent', 'Find-KNATADUser', 'Find-KNATADComputer', 'Find-KNATADGroup', 'Get-KNATADUserDetail', 'Get-KNATADComputerDetail', 'Get-KNATADGroupDetail', 'Get-KNATADGroupMembership', 'Get-KNATADGroupMember', 'Compare-KNATADGroupMembership', 'Get-KNATADOrganizationalUnit', 'Get-KNATADAccountReport', 'Find-KNATADAdministrativeAccount', 'Find-KNATADOrganizationalMailbox', 'Get-KNATDRAProvider', 'Get-KNATDRAObject', 'Start-KNATDRAInstaller', 'New-KNATDRARequest', 'Export-KNATGuiResult', 'Get-KNATEndpointHealth', 'Get-KNATConfigMgrClientHealth', 'Get-KNATTaniumClientHealth', 'Get-KNATWindowsUpdateStatus', 'Get-KNATEndpointSecurityHealth', 'Get-KNATWindowsBaseline', 'Get-KNATHealthAssessment', 'Export-KNATHealthReport', '-Configuration $Configuration')) {
    if (-not $guiCoreSource.Contains($requiredGuiCommand)) {
        throw "The GUI workspace is not wired to required command: $requiredGuiCommand"
    }
}
$guiJsonPath = Join-Path -Path $applicationTestRoot -ChildPath 'gui-results.json'
$guiCsvPath = Join-Path -Path $applicationTestRoot -ChildPath 'gui-results.csv'
$guiArtifacts = & $module {
    param($JsonPath, $CsvPath)
    $records = @(
        [pscustomobject]@{ Name='One'; State='Healthy'; Values=@('A','B') },
        [pscustomobject]@{ Name='Two'; State='Warning'; Values=@('C') }
    )
    @(
        Export-KNATGuiResult -InputObject $records -Path $JsonPath -Format Json
        Export-KNATGuiResult -InputObject $records -Path $CsvPath -Format Csv
    )
} $guiJsonPath $guiCsvPath
if ($guiArtifacts.Count -ne 2 -or $guiArtifacts[0].PSObject.TypeNames[0] -ne 'KNAT.GuiExportArtifact' -or
    $guiArtifacts[0].RecordCount -ne 2 -or -not (Test-Path -LiteralPath $guiCsvPath -PathType Leaf)) {
    throw 'GUI local result export failed.'
}
$networkGuiExportRejected = $false
try {
    $null = & $module {
        Export-KNATGuiResult -InputObject @([pscustomobject]@{ Value=1 }) -Path '\\server\share\results.json' -Format Json
    }
}
catch {
    $networkGuiExportRejected = ($_.Exception.Message -match 'local file-system path')
}
if (-not $networkGuiExportRejected) {
    throw 'GUI result export did not reject a network path.'
}
foreach ($requiredOperationsWiring in @('OperationsRefreshButton.Add_Click', 'OperationsDataGrid.Add_SelectionChanged', 'Get-KNATGuiOperationList', 'Get-KNATGuiOperationDetail', 'Get-KNATGuiOperationProgress', 'Get-KNATGuiOperationResult')) {
    if (-not $guiCoreSource.Contains($requiredOperationsWiring)) {
        throw "The GUI Operations workspace is not wired to: $requiredOperationsWiring"
    }
}
if ($guiCoreSource.Contains('Stop-KNATOperation')) {
    throw 'The GUI must not expose operation stop or cancellation controls.'
}
$guiOperationsRoot = Join-Path -Path $applicationTestRoot -ChildPath 'gui-operations'
$guiOperationsState = & $module {
    param($Root)
    $null = New-Item -Path $Root -ItemType Directory -Force
    $operationId = [guid]::NewGuid()
    $operation = New-KNATOperation -FunctionName 'Get-KNATComputerSummary' -Category Inventory -ReadOnly -OperationId $operationId -TargetCount 1 -CompletedCount 1 -SucceededCount 1 -Status Completed -EndTime ([datetime]::Now.AddSeconds(1))
    $null = Save-KNATOperationRecord -Operation $operation -OperationRoot $Root
    $listRequest = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText '5'
    $detailRequest = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $operationId.ToString() -RequireOperationId
    $networkRootRejected = $false
    try { $null = ConvertFrom-KNATGuiOperationRequest -OperationRootText ([string][char]92 + [char]92 + 'server\share\Operations') }
    catch { $networkRootRejected = ($_.Exception.Message -match 'local file-system path') }
    $tailRejected = $false
    try { $null = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText '1001' }
    catch { $tailRejected = ($_.Exception.Message -match 'Row limit') }
    [pscustomobject]@{
        OperationId         = $operationId.ToString('D')
        List                = Get-KNATGuiOperationList -Request $listRequest
        Detail              = Get-KNATGuiOperationDetail -Request $detailRequest
        NetworkRootRejected = $networkRootRejected
        TailRejected        = $tailRejected
    }
} $guiOperationsRoot
if (@($guiOperationsState.List.Items).Count -ne 1 -or
    @($guiOperationsState.List.Items)[0].OperationId -ne $guiOperationsState.OperationId -or
    $guiOperationsState.Detail.PSObject.TypeNames[0] -ne 'KNAT.GuiOperationDetail' -or
    $guiOperationsState.Detail.Status -ne 'Completed' -or
    -not $guiOperationsState.NetworkRootRejected -or
    -not $guiOperationsState.TailRejected) {
    throw 'The GUI Operations workspace did not list, inspect, and bound local operation history correctly.'
}


$guiNormalizationState = & $module {
    $one = [pscustomobject]@{ Name='One' }
    $two = [pscustomobject]@{ Name='Two' }
    $detail = [pscustomobject]@{ ObjectType='User'; Identity='test.user'; Attributes=[ordered]@{ cn='Test User' } }
    [pscustomobject]@{
        SearchRows     = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Items=@($one,$two) }))
        MembershipRows = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Memberships=@($one,$two) }))
        MemberRows     = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Members=@($one,$two) }))
        ComparisonRows = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Comparisons=@($one,$two) }))
        DetailRows     = @(ConvertTo-KNATGuiResultCollection -InputObject @($detail))
        Notice         = Get-KNATGuiResultNotice -InputObject @([pscustomobject]@{ Truncated=$true; IsComplete=$false; Warnings=@('Nested lookup failed.') })
        DraNotice      = Get-KNATGuiResultNotice -InputObject @([pscustomobject]@{ SubmissionState='NotSubmitted' })
        DraParameters  = ConvertFrom-KNATGuiDRAParameters -Json '{"Attribute":"title","Values":["One","Two"]}'
        DraNonObjectAccepted = @(foreach ($nonObjectJson in @('["not","an","object"]', '[{"Attribute":"title"}]', '"text"', '5')) {
            try { $null = ConvertFrom-KNATGuiDRAParameters -Json $nonObjectJson; $nonObjectJson } catch { }
        })
        InventoryRows = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Succeeded=$true; Data=[pscustomobject]@{ Processes=@($one,$two) } }))
        InventoryNotice = Get-KNATGuiResultNotice -InputObject @([pscustomobject]@{ Succeeded=$true; Data=[pscustomobject]@{ Truncated=$true } })
    }
}
if ($guiNormalizationState.SearchRows.Count -ne 2 -or
    $guiNormalizationState.MembershipRows.Count -ne 2 -or
    $guiNormalizationState.MemberRows.Count -ne 2 -or
    $guiNormalizationState.ComparisonRows.Count -ne 2) {
    throw 'GUI nested directory responses were not normalized into result rows.'
}
if ($guiNormalizationState.DetailRows.Count -ne 1 -or
    $guiNormalizationState.DetailRows[0].Identity -ne 'test.user' -or
    $guiNormalizationState.DetailRows[0].Attributes['cn'] -ne 'Test User') {
    throw 'GUI result normalization did not preserve a standalone directory detail object.'
}
if ($guiNormalizationState.Notice -notmatch 'result limit' -or
    $guiNormalizationState.Notice -notmatch 'incomplete directory results' -or
    $guiNormalizationState.Notice -notmatch 'Nested lookup failed') {
    throw 'GUI result notices did not preserve truncation, completeness, and provider warnings.'
}
if ($guiNormalizationState.DraNotice -notmatch 'local only' -or
    $guiNormalizationState.DraNotice -notmatch 'not been submitted') {
    throw 'GUI result notices did not preserve the local-only DRA submission state.'
}
if ($guiNormalizationState.InventoryRows.Count -ne 2 -or
    $guiNormalizationState.InventoryRows[1].Name -ne 'Two' -or
    $guiNormalizationState.InventoryNotice -notmatch 'result limit') {
    throw 'GUI endpoint inventory results or nested truncation notices were not normalized.'
}
if (-not $guiCoreSource.Contains('MaximumTargets=1') -or
    -not $guiCoreSource.Contains('MaxEvents = $request.ResultLimit') -or
    -not $guiCoreSource.Contains('MaxRecords = $request.ResultLimit') -or
    -not $guiCoreSource.Contains('if ($request.IncludeCommandLine)')) {
    throw 'GUI endpoint inventory bounds or opt-in process detail controls were not found.'
}

# Since 0.23.0 the health controls are the Health checks page of the Endpoint tab.
if (-not $guiXaml.OuterXml.Contains('x:Name="EndpointHealthView"') -or
    -not $guiXaml.OuterXml.Contains('Tag="Consolidated"') -or
    -not $guiXaml.OuterXml.Contains('Tag="EndpointSecurity"') -or
    -not $guiXaml.OuterXml.Contains('HealthReportButton')) {
    throw 'The GUI health assessment and reporting workspace controls are incomplete.'
}
if (-not $guiCoreSource.Contains('InputObject=@($request.Target); MaximumTargets=1') -or
    -not $guiCoreSource.Contains('Disk critical percent must be less than disk warning percent.') -or
    -not $guiCoreSource.Contains('Maximum hot fixes must be a whole number from 1 through 100.')) {
    throw 'The GUI health workspace does not preserve one-target bounds or validated assessment parameters.'
}
if (-not $guiCoreSource.Contains('if ($request.IncludeTaniumServerNames)') -or
    -not $guiCoreSource.Contains('if ($request.IncludeSecurityManagementServerNames)')) {
    throw 'The GUI health workspace does not keep management-server details opt-in.'
}
if (-not $guiCoreSource.Contains('Export-KNATHealthReport') -or
    -not $guiCoreSource.Contains('LastHealthResults') -or
    -not $guiCoreSource.Contains("PSObject.Properties['Succeeded']") -or
    -not $guiCoreSource.Contains('Run a successful health assessment before writing a health report.')) {
    throw 'The GUI health report workflow is not bound to successful health results and the local report exporter.'
}
foreach ($prohibitedHealthCommand in @('Repair-WindowsImage','Start-MpScan','Invoke-CMClientAction')) {
    if ($guiCoreSource.Contains($prohibitedHealthCommand)) {
        throw "The GUI health workspace contains prohibited remediation command: $prohibitedHealthCommand"
    }
}

# Endpoint fixes (0.23.0): the window never changes a computer itself. Every fix goes through
# Invoke-KNATEndpointAction in the worker, forced after the window's own signed-in question,
# not cancellable, and only on an elevated admin account; the tabs are the 0.23.0 set.
if (-not $guiCoreSource.Contains('@(Invoke-KNATEndpointAction @parameters)') -or
    -not $guiCoreSource.Contains('} -Variables @{ request = $Request } -NotCancellable') -or
    -not $guiCoreSource.Contains('if ($state.ActionRunning -or -not $state.AdminAvailable) { return }') -or
    -not $guiCoreSource.Contains("`$state.AdminAvailable = [bool](& `$readIdentityFlag `$identityContext 'AdministrativeFeaturesAvailable')") -or
    -not $guiCoreSource.Contains('$report = Get-KNATSignedInUser -ComputerName $target') -or
    $guiCoreSource.Contains('Invoke-CimMethod') -or
    -not $guiXaml.OuterXml.Contains('Header="Active Directory"') -or
    -not $guiXaml.OuterXml.Contains('Header="Search AD"') -or
    $guiXaml.OuterXml.Contains('Header="Health"') -or
    $null -ne $guiXaml.SelectSingleNode("//*[@x:Name='CloseButton']", $guiNamespace)) {
    throw 'The GUI endpoint workspace boundary is incomplete.'
}

foreach ($prohibitedEndpointCommand in @('Stop-Process', 'Stop-Service', 'Start-Service', 'Restart-Service', 'Remove-Printer', 'Remove-PrintJob', 'Disable-NetAdapter', 'Enable-NetAdapter', 'Restart-Computer', 'Install-WindowsUpdate', 'Start-WUScan')) {
    if ($guiCoreSource.Contains($prohibitedEndpointCommand)) {
        throw "The GUI endpoint workspace contains prohibited mutation command: $prohibitedEndpointCommand"
    }
}
if ($guiNormalizationState.DraParameters['Attribute'] -ne 'title' -or
    @($guiNormalizationState.DraParameters['Values']).Count -ne 2) {
    throw 'GUI DRA parameters were not parsed as a named-value object.'
}
if (@($guiNormalizationState.DraNonObjectAccepted).Count -ne 0) {
    throw "GUI DRA parameters accepted JSON that is not one top-level object: $(@($guiNormalizationState.DraNonObjectAccepted) -join ', ')"
}
foreach ($requiredReportCommand in @('Get-KNATADOrganizationalUnit', 'Get-KNATADAccountReport', 'Find-KNATADAdministrativeAccount', 'Find-KNATADOrganizationalMailbox')) {
    if (-not $guiCoreSource.Contains($requiredReportCommand)) {
        throw "The GUI directory reporting workspace is missing command: $requiredReportCommand"
    }
}
if (-not $guiCoreSource.Contains('New-KNATDRARequest') -or
    -not $guiCoreSource.Contains('MessageBoxButton]::YesNo') -or
    -not $guiCoreSource.Contains('Confirm=$false') -or
    -not $guiCoreSource.Contains('.DRA.requestTypes')) {
    throw 'The GUI DRA handoff workflow is missing confirmation, effective configuration, or local artifact creation wiring.'
}
if (-not $guiCoreSource.Contains('$draEnabled = ($effectiveConfiguration.DRA.enabled -is [bool] -and $effectiveConfiguration.DRA.enabled)') -or
    -not $guiCoreSource.Contains('if ($draEnabled) {') -or
    -not $guiCoreSource.Contains('No provider discovery or installation prompt was performed.') -or
    -not $guiXaml.OuterXml.Contains('Header="DRA (Parked)"') -or
    -not $guiCoreSource.Contains('Add_ContentRendered')) {
    throw 'The GUI DRA parking boundary is incomplete.'
}
# Tanium parking boundary (0.22.0): the tab ships parked and disabled, opens only for the Boolean
# true gates read through Get-KNATTaniumApiSettings, and the token box is a PasswordBox whose
# plain-text Password property the controller never reads.
$taniumTokenBoxNode = $guiXaml.SelectSingleNode("//*[@x:Name='TaniumApiTokenBox']", $guiNamespace)
if (-not $guiCoreSource.Contains('$taniumSettings = Get-KNATTaniumApiSettings -Configuration $effectiveConfiguration') -or
    -not $guiCoreSource.Contains('$taniumApiEnabled = ($taniumSettings.GateOpen -is [bool] -and $taniumSettings.GateOpen)') -or
    -not $guiCoreSource.Contains('if ($taniumApiEnabled) {') -or
    -not $guiXaml.OuterXml.Contains('Header="Tanium (Parked)"') -or
    $null -eq $taniumTokenBoxNode -or $taniumTokenBoxNode.LocalName -ne 'PasswordBox' -or
    $guiCoreSource -match 'TaniumApiTokenBox\.Password\b') {
    throw 'The GUI Tanium parking boundary is incomplete.'
}
if (-not $guiCoreSource.Contains('Get-KNATDiagnosticSnapshot') -or
    -not $guiCoreSource.Contains('Export-KNATSupportBundle') -or
    -not $guiXaml.OuterXml.Contains('Header="Diagnostics"')) {
    throw 'The GUI diagnostics and support-bundle workspace is incomplete.'
}
foreach ($prohibitedDraPrefix in @('Set-DRA', 'New-DRA', 'Remove-DRA', 'Move-DRA', 'Add-DRA')) {
    if ($guiCoreSource.Contains($prohibitedDraPrefix)) {
        throw "The GUI DRA workspace contains prohibited mutation command prefix: $prohibitedDraPrefix"
    }
}
foreach ($prohibitedGuiCommand in @('Set-ADUser', 'Set-ADComputer', 'Set-ADGroup', 'Add-ADGroupMember', 'Remove-ADGroupMember', 'Enable-ADAccount', 'Disable-ADAccount', 'Remove-ADObject')) {
    if ($guiCoreSource.Contains($prohibitedGuiCommand)) {
        throw "The GUI workspace contains prohibited directory mutation command: $prohibitedGuiCommand"
    }
}

    $null = New-Item -Path $operationTestRoot -ItemType Directory -Force
    $storedState = & $module {
        param([guid]$RequestedOperationId, [string]$Root)
        $start = [datetime]::UtcNow.AddSeconds(-1)
        $finish = [datetime]::UtcNow
        $operation = New-KNATOperation `
            -FunctionName 'Get-KNATComputerSummary' `
            -Category 'Inventory' `
            -ReadOnly `
            -OperationId $RequestedOperationId `
            -StartTime $start `
            -EndTime $finish `
            -TargetCount 2 `
            -CompletedCount 2 `
            -SucceededCount 1 `
            -FailedCount 1 `
            -Status 'CompletedWithErrors'
        $write = Save-KNATOperationRecord -Operation $operation -OperationRoot $Root
        [pscustomobject]@{ Operation = $operation; Write = $write }
    } $operationId $operationTestRoot

    if ($storedState.Write.PSObject.TypeNames[0] -ne 'KNAT.OperationWriteResult' -or
        -not (Test-Path -LiteralPath $storedState.Write.OperationPath -PathType Leaf) -or
        -not (Test-Path -LiteralPath $storedState.Write.HistoryPath -PathType Leaf)) {
        throw 'The operation-history service did not create its authoritative record and index.'
    }

    $storedOperation = Get-KNATOperation -OperationRoot $operationTestRoot -OperationId $operationId
    if ($storedOperation.PSObject.TypeNames[0] -ne 'KNAT.Operation' -or
        $storedOperation.OperationId -ne $operationId -or
        $storedOperation.StartTime -isnot [datetime] -or
        $storedOperation.Duration -isnot [timespan] -or
        $storedOperation.Status -ne 'CompletedWithErrors') {
        throw 'The stored operation did not round-trip with the required native types.'
    }

    $listedOperations = @(Get-KNATOperation -OperationRoot $operationTestRoot -FunctionName 'Get-KNATComputerSummary' -Status 'CompletedWithErrors' -Tail 1)
    if ($listedOperations.Count -ne 1 -or $listedOperations[0].OperationId -ne $operationId) {
        throw 'Operation-history filtering did not return the expected authoritative record.'
    }

    $historyLines = @([IO.File]::ReadAllLines($storedState.Write.HistoryPath))
    if ($historyLines.Count -ne 1) {
        throw 'The operation-history index did not contain one complete JSON Lines record.'
    }
    $historyRecord = ConvertFrom-Json -InputObject $historyLines[0] -ErrorAction Stop
    if ([string]$historyRecord.OperationId -ne $operationId.ToString('D')) {
        throw 'The operation-history index contains an unexpected operation identifier.'
    }

    foreach ($privateOperationFunction in @(
        'ConvertFrom-KNATOperationStorageRecord',
        'ConvertTo-KNATOperationStorageRecord',
        'Get-KNATOperationRoot',
        'Read-KNATOperationRecord',
        'Save-KNATOperationRecord'
    )) {
        if ($null -ne (Get-Command -Name $privateOperationFunction -ErrorAction SilentlyContinue)) {
            throw "Private operation function was unexpectedly exported: $privateOperationFunction"
        }
    }


    $identityContext = Get-KNATIdentityContext -Configuration $defaultConfiguration
    if ($identityContext.PSObject.TypeNames[0] -ne 'KNAT.IdentityContext' -or
        [string]::IsNullOrWhiteSpace([string]$identityContext.ProcessIdentity) -or
        [string]::IsNullOrWhiteSpace([string]$identityContext.AssociationState)) {
        throw 'Identity context did not return the required typed identity data.'
    }

    # 0.23.0: administrative accounts and the gate of the state-changing endpoint commands.
    foreach ($identityProperty in @('IsAdministrativeAccount', 'MatchedAdministrativeSuffix', 'AdministrativeFeaturesAvailable', 'ElevationRecommended')) {
        if ($null -eq $identityContext.PSObject.Properties[$identityProperty]) {
            throw "Identity context is missing the property $identityProperty."
        }
    }
    if ([bool]$identityContext.AdministrativeFeaturesAvailable -ne ([bool]$identityContext.IsAdministrativeAccount -and [bool]$identityContext.IsElevated) -or
        [bool]$identityContext.ElevationRecommended -ne ([bool]$identityContext.IsAdministrativeAccount -and -not [bool]$identityContext.IsElevated)) {
        throw 'Identity context reported an inconsistent administrative-account state.'
    }
    if ((@($defaultConfiguration.EffectiveConfiguration.Identity.administrativeAccountSuffixes) -join ',') -ne '.adw,.adf') {
        throw 'The shipped administrative-account suffixes are not .adw and .adf.'
    }
    # A -WhatIf request changes nothing and contacts no computer. Without an elevated
    # administrative account the gate refuses it; with one it returns a WhatIf result.
    $endpointActionOutcome = $null
    try {
        $endpointActionResult = Invoke-KNATEndpointAction -ComputerName '.' -Action ClearDnsCache -WhatIf -Configuration $defaultConfiguration -OperationRoot $operationTestRoot
        $endpointActionOutcome = [string]$endpointActionResult.Status
    }
    catch {
        $endpointActionOutcome = [string]$_.FullyQualifiedErrorId
    }
    $expectedEndpointActionOutcome = if ($identityContext.AdministrativeFeaturesAvailable) { 'WhatIf' }
    elseif ($identityContext.IsAdministrativeAccount) { 'KNAT_ELEVATION_REQUIRED' }
    else { 'KNAT_ADMIN_ACCOUNT_REQUIRED' }
    if ($endpointActionOutcome -ne $expectedEndpointActionOutcome) {
        throw "The endpoint-action gate returned '$endpointActionOutcome'; expected '$expectedEndpointActionOutcome'."
    }
    foreach ($privateEndpointFunction in @(
        'Assert-KNATAdministrativeSession', 'Get-KNATEndpointActionDefinition', 'Invoke-KNATEndpointCimMethod',
        'Start-KNATConsoleProcess', 'Get-KNATSignedInUserReport', 'Get-KNATEndpointOverviewTarget'
    )) {
        if ($null -ne (Get-Command -Name $privateEndpointFunction -ErrorAction SilentlyContinue)) {
            throw "Private endpoint function was unexpectedly exported: $privateEndpointFunction"
        }
    }

    $targets = @(
        Resolve-KNATTarget -InputObject @('.', 'localhost', 'TEST-PC', 'test-pc', 'bad/name', '192.0.2.1')
    )
    if ($targets.Count -ne 6 -or
        $targets[0].TargetType -ne 'LocalComputer' -or
        $targets[1].IsDuplicate -ne $true -or
        $targets[3].IsDuplicate -ne $true -or
        $targets[4].ValidationStatus -ne 'Invalid' -or
        $targets[5].ValidationStatus -ne 'Invalid') {
        throw 'Target normalization, validation, or duplicate handling returned an unexpected result.'
    }

    $ipTarget = @(Resolve-KNATTarget -InputObject '192.0.2.1' -AllowIPAddress)[0]
    if ($ipTarget.TargetType -ne 'IPAddress' -or
        $ipTarget.ValidationStatus -ne 'Valid') {
        throw 'AllowIPAddress did not permit a syntactically valid IP target.'
    }

    $null = New-Item -Path $phase2TestRoot -ItemType Directory -Force
    $csvPath = Join-Path -Path $phase2TestRoot -ChildPath 'targets.csv'
    [IO.File]::WriteAllText(
        $csvPath,
        "ComputerName,Group,Notes`r`nTEST-A,Alpha,First`r`nTEST-A,Alpha,Duplicate`r`nTEST-B,Beta,Second`r`n",
        $encoding
    )
    $csvTargets = @(Import-KNATTarget -Path $csvPath)
    if ($csvTargets.Count -ne 3 -or
        $csvTargets[0].Metadata.Group -ne 'Alpha' -or
        $csvTargets[1].IsDuplicate -ne $true -or
        $csvTargets[2].RowNumber -ne 4) {
        throw 'CSV target import did not preserve metadata, duplicate state, or source row numbers.'
    }

    $targetLimitRejected = $false
    try {
        $null = Resolve-KNATTarget -InputObject @('A', 'B') -MaximumTargets 1
    }
    catch {
        $targetLimitRejected = $true
    }
    if (-not $targetLimitRejected) {
        throw 'Target resolution accepted more than the configured maximum target count.'
    }

    $noProbe = @(Test-KNATTarget -InputObject @('TEST-A', 'bad/name') -ProbeLevel None)
    if ($noProbe.Count -ne 2 -or
        $noProbe[0].PSObject.TypeNames[0] -ne 'KNAT.TargetCapability' -or
        $noProbe[0].State -ne 'NotTested' -or
        $noProbe[1].State -ne 'InvalidTarget' -or
        @($noProbe[0].Capabilities | Where-Object { $_.State -ne 'NotTested' }).Count -ne 0) {
        throw 'No-probe target capability evaluation returned an unexpected result.'
    }

    $executionState = & $module {
        param($ResolvedTargets, $OperationRoot, [guid]$RequestedOperationId)
        $plan = New-KNATExecutionPlan `
            -FunctionName 'Test-KNATExecutionPlan' `
            -Category 'Test' `
            -ReadOnly `
            -Targets $ResolvedTargets `
            -OperationId $RequestedOperationId `
            -ThrottleLimit 2 `
            -BatchSize 1 `
            -TimeoutSeconds 30
        $states = @{ '1' = 'Succeeded'; '2' = 'Skipped'; '3' = 'Failed' }
        $write = Save-KNATExecutionCheckpoint `
            -ExecutionPlan $plan `
            -TargetStates $states `
            -OperationRoot $OperationRoot
        $loaded = Read-KNATExecutionCheckpoint -Path $write.CheckpointPath
        [pscustomobject]@{ Plan = $plan; Write = $write; Loaded = $loaded }
    } $csvTargets $phase2TestRoot $operationId

    if ($executionState.Plan.PSObject.TypeNames[0] -ne 'KNAT.ExecutionPlan' -or
        $executionState.Plan.TargetCount -ne 3 -or
        $executionState.Plan.EligibleCount -ne 2 -or
        $executionState.Plan.Batches.Count -ne 2) {
        throw 'Execution plan did not separate eligible targets or create bounded batches.'
    }
    if ($executionState.Loaded.PSObject.TypeNames[0] -ne 'KNAT.ExecutionCheckpoint' -or
        $executionState.Loaded.OperationId -ne $operationId -or
        $executionState.Loaded.TargetStates.Count -ne 3 -or
        $executionState.Loaded.TargetStates[0].State -ne 'Succeeded') {
        throw 'Execution checkpoint did not round-trip operation and target-state data.'
    }

    foreach ($privateName in @(
        'Get-KNATInteractiveIdentity', 'ConvertTo-KNATTarget',
        'New-KNATCapabilityResult', 'New-KNATExecutionPlan',
        'Save-KNATExecutionCheckpoint', 'Read-KNATExecutionCheckpoint'
    )) {
        if ($null -ne (Get-Command -Name $privateName -ErrorAction SilentlyContinue)) {
            throw "Private Phase 2 function was unexpectedly exported: $privateName"
        }
    }

    $downLevelIdentityFilter=& $module {
        New-KNATADIdentityFilter -ObjectType User -Identity 'EXAMPLE\test.user'
    }
    if ($downLevelIdentityFilter -notmatch 'sAMAccountName=test\.user' -or $downLevelIdentityFilter -match 'EXAMPLE') {
        throw 'Down-level Windows user identity normalization failed.'
    }
    $adsiPathEscaping=& $module {
        [pscustomobject]@{
            Raw=ConvertTo-KNATADsPathDistinguishedName -DistinguishedName 'CN=58SOW/SC Mailbox,DC=example,DC=mil'
            Escaped=ConvertTo-KNATADsPathDistinguishedName -DistinguishedName 'CN=58SOW\/SC Mailbox,DC=example,DC=mil'
        }
    }
    if ($adsiPathEscaping.Raw -ne 'CN=58SOW\/SC Mailbox,DC=example,DC=mil' -or
        $adsiPathEscaping.Escaped -ne 'CN=58SOW\/SC Mailbox,DC=example,DC=mil') {
        throw 'ADSI path distinguished-name slash escaping failed.'
    }
    $groupResolverSource=[IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Resolve-KNATADGroupDistinguishedNames.ps1'))
    if ($groupResolverSource.Contains("'(distinguishedName={0})'") -or
        -not $groupResolverSource.Contains('Get-ADObject -Identity $dn') -or
        -not $groupResolverSource.Contains('DirectoryEntry($path)') -or
        -not $groupResolverSource.Contains('ConvertTo-KNATADsPathDistinguishedName -DistinguishedName $dn') -or
        -not $groupResolverSource.Contains('([System.IDisposable]$entry).Dispose()')) {
        throw 'Direct group resolution still uses the rejected batched distinguishedName filter.'
    }
    $membershipSource=[IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Get-KNATADGroupMembershipInternal.ps1'))
    if (-not $membershipSource.Contains('Transitive membership could not be completed') -or
        -not $membershipSource.Contains('IsComplete=$isComplete')) {
        throw 'Partial membership warning behavior was not found.'
    }
    if ($membershipSource.Contains('(primaryGroupToken={0})') -or
        -not $membershipSource.Contains('Resolve-KNATADGroupSecurityIdentifier')) {
        throw 'Primary membership still uses a primaryGroupToken equality search.'
    }
    $primaryResolverSource=[IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Resolve-KNATADGroupSecurityIdentifier.ps1'))
    if (-not $primaryResolverSource.Contains('<SID={1}>') -or
        -not $primaryResolverSource.Contains('Get-ADGroup -Identity $SecurityIdentifier')) {
        throw 'Exact primary-group SID binding was not found.'
    }


    $nativeLdapSearchSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Invoke-KNATNativeLdapSearch.ps1'))
    $providerSelectionSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Select-KNATADProvider.ps1'))
    $directorySearchSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\Directory\Invoke-KNATADSearch.ps1'))
    $accountReportSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Public\Directory\Get-KNATADAccountReport.ps1'))
    $administrativeAccountSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Public\Directory\Find-KNATADAdministrativeAccount.ps1'))
    if ($nativeLdapSearchSource.Contains('DirectorySearcher') -or
        $nativeLdapSearchSource.Contains('.FindAll()') -or
        -not $nativeLdapSearchSource.Contains('System.DirectoryServices.Protocols.LdapConnection') -or
        -not $nativeLdapSearchSource.Contains('SendRequest($request, $remaining)') -or
        -not $nativeLdapSearchSource.Contains('$null = $request.Controls.Add($pageControl)') -or
        -not $nativeLdapSearchSource.Contains('$connection.Timeout = $clientTimeout') -or
        -not $providerSelectionSource.Contains("'NativeLdap' { @('NativeLdap', 'ActiveDirectoryModule') }") -or
        -not $directorySearchSource.Contains('-PreferredProvider $DomainProfile.PreferredProvider') -or
        -not $directorySearchSource.Contains('[AllowEmptyCollection()][object[]]$ConverterArguments = @()') -or
        -not $directorySearchSource.Contains('@ConverterArguments') -or
        -not $accountReportSource.Contains('-ConverterArguments $converterArguments') -or
        $accountReportSource.Contains('.GetNewClosure()') -or
        -not $administrativeAccountSource.Contains('-ConverterArguments $converterArguments') -or
        $administrativeAccountSource.Contains('.GetNewClosure()')) {
        throw 'Timeout-aware Native LDAP search, provider ordering, or explicit converter context was not found.'
    }

    $nextDirectoryState = & $module {
        $profile=[pscustomobject]@{Name='Test';Domain='example.mil'}
        $guid=[guid]::NewGuid()
        $reference=[datetime]::UtcNow
        $ou=ConvertTo-KNATADOrganizationalUnitResult -Row ([ordered]@{name=@('Operations');ou=@('Operations');objectGUID=@($guid.ToByteArray())}) -DomainProfile $profile
        $report=ConvertTo-KNATADAccountReportRecord -Row ([ordered]@{name=@('PC-01');sAMAccountName=@('PC-01$');userAccountControl=@([int64]4098);lastLogonTimestamp=@($reference.AddDays(-120).ToFileTimeUtc());objectGUID=@($guid.ToByteArray())}) -DomainProfile $profile -ObjectType Computer -ReportType Stale -ReferenceTime $reference
        $admin=ConvertTo-KNATADAdministrativeAccountResult -Row ([ordered]@{displayName=@('Test Admin');sAMAccountName=@('test.adw');personalTitle=@('Resource');userAccountControl=@([int64]512)}) -DomainProfile $profile -AdministrativeSuffix '.adw' -PersonalTitle Resource
        $mailbox=ConvertTo-KNATADOrganizationalMailboxResult -Row ([ordered]@{displayName=@('Unit Box');employeeType=@('G');userAccountControl=@([int64]512);msExchDelegateListLink=@('CN=A,DC=x','CN=B,DC=x')}) -DomainProfile $profile
        $safeRequest=New-KNATDRARequestRecord -RequestId ([guid]::NewGuid()) -RequestType Other -TargetObjectType User -TargetIdentity 'test.user' -Parameters ([ordered]@{Attribute='title';Value='Manager'}) -CreatedBy 'EXAMPLE\operator'
        $secretRejected=$false
        try { $null=New-KNATDRARequestRecord -RequestId ([guid]::NewGuid()) -RequestType ResetPassword -TargetObjectType User -TargetIdentity 'test.user' -Parameters ([ordered]@{NewPassword='NotAllowed'}) -CreatedBy 'EXAMPLE\operator' } catch { $secretRejected=$true }
        [pscustomobject]@{
            OuFilter=New-KNATADOrganizationalUnitFilter -Name 'Ops*(A)'
            Ou=$ou
            DisabledFilter=New-KNATADAccountReportFilter -ObjectType User -ReportType Disabled
            StaleFilter=New-KNATADAccountReportFilter -ObjectType Computer -ReportType Stale -Cutoff ($reference.AddDays(-90)) -IncludeNeverLoggedOn
            Report=$report
            AdminFilter=New-KNATADAdministrativeAccountFilter -DetectionMode Either -AdministrativeSuffix '.adw' -PersonalTitle Resource
            Admin=$admin
            MailboxFilter=New-KNATADOrganizationalMailboxFilter -DisplayName 'Unit Box'
            Mailbox=$mailbox
            SafeRequest=$safeRequest
            SecretRejected=$secretRejected
            Guid=$guid
        }
    }
    if ($nextDirectoryState.OuFilter -notmatch '\\2a\\28A\\29' -or $nextDirectoryState.Ou.ObjectGuid -ne $nextDirectoryState.Guid) { throw 'Organizational-unit discovery helpers failed.' }
    if ($nextDirectoryState.DisabledFilter -notmatch '\(userAccountControl:1\.2\.840\.113556\.1\.4\.803:=2\)' -or $nextDirectoryState.DisabledFilter -match '!\(userAccountControl' -or $nextDirectoryState.StaleFilter -notmatch 'lastLogonTimestamp<=' -or $nextDirectoryState.Report.DaysSinceLastLogon -lt 119) { throw 'Account-report helpers failed.' }
    if ($nextDirectoryState.AdminFilter -notmatch 'sAMAccountName=\*\.adw' -or @($nextDirectoryState.Admin.DetectionReasons).Count -ne 2) { throw 'Administrative-account discovery helpers failed.' }
    if ($nextDirectoryState.MailboxFilter -notmatch 'employeeType=G' -or $nextDirectoryState.Mailbox.DelegateCount -ne 2) { throw 'Organizational-mailbox discovery helpers failed.' }
    if ($nextDirectoryState.SafeRequest.SubmissionState -ne 'NotSubmitted' -or -not $nextDirectoryState.SecretRejected) { throw 'DRA request validation failed.' }
    $draArtifact=New-KNATDRARequest -RequestType Other -TargetObjectType Other -TargetIdentity 'Synthetic target' -Summary 'Synthetic self-test only' -Parameters ([ordered]@{Purpose='SelfTest'}) -RequestRoot $configurationTestRoot -Configuration $defaultConfiguration
    if (-not (Test-Path -LiteralPath $draArtifact.Path -PathType Leaf)) { throw 'The public DRA command did not create a local request artifact.' }
    $storedDraRequest=Get-Content -LiteralPath $draArtifact.Path -Raw | ConvertFrom-Json
    if ($storedDraRequest.SubmissionState -ne 'NotSubmitted' -or [string]$storedDraRequest.RequestId -ne [string]$draArtifact.RequestId) { throw 'The DRA request artifact did not round-trip.' }
    $draProvider=Get-KNATDRAProvider
    if ($draProvider.PSObject.TypeNames[0] -ne 'KNAT.DRA.Provider' -or @($draProvider.Commands).Count -ne 4) { throw 'DRA provider discovery did not return the expected local contract.' }
    $draSynthetic=& $module {
        param($TestConfiguration)
        function Get-DRAUser {
            [CmdletBinding()]
            param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[switch]$VisiblePropertiesOnly,[int]$Timeout)
            [pscustomobject]@{DisplayName='Synthetic DRA User';Domain=$Domain;Identifier=$Identifier;VisibleOnly=[bool]$VisiblePropertiesOnly;Timeout=$Timeout}
        }
        $previousDraEnabled = [bool]$TestConfiguration.EffectiveConfiguration.DRA.enabled
        try {
            $TestConfiguration.EffectiveConfiguration.DRA.enabled = $true
            @(Get-KNATDRAObject -ObjectType User -Identity synthetic.user -Domain example.test -Attribute DisplayName -TimeoutSeconds 30 -Configuration $TestConfiguration)
        }
        finally {
            $TestConfiguration.EffectiveConfiguration.DRA.enabled = $previousDraEnabled
            Remove-Item -LiteralPath Function:\Get-DRAUser -Force -ErrorAction SilentlyContinue
        }
    } $defaultConfiguration
    if (@($draSynthetic).Count -ne 1 -or $draSynthetic.Data.DisplayName -ne 'Synthetic DRA User' -or -not $draSynthetic.Data.VisibleOnly) { throw 'Synthetic DRA read-only query normalization failed.' }
    $badInstaller=Join-Path $configurationTestRoot 'not-an-installer.txt'
    Set-Content -LiteralPath $badInstaller -Value 'synthetic'
    $badInstallerMessage=''
    try { $null=& $module { param($Path) Start-KNATDRAInstaller -InstallerPath $Path -Confirm:$false -WhatIf } $badInstaller } catch { $badInstallerMessage=$_.Exception.Message }
    if ($badInstallerMessage -notlike '*must be an MSI or EXE*') { throw 'Unsupported DRA installer media was accepted.' }

    $movePlanPath = Join-Path $configurationTestRoot 'synthetic-moves.csv'
    @'
distinguishedName,MoveToOU,Ticket,Reason
"CN=Synthetic Group,OU=Old,DC=example,DC=test","OU=New,DC=example,DC=test",TEST-1,"Synthetic self-test"
'@ | Set-Content -LiteralPath $movePlanPath -Encoding UTF8
    $movePlan = Import-KNATDRAGroupMovePlan -Path $movePlanPath
    $moveOffline = Test-KNATDRAGroupMovePlan -Plan $movePlan -Configuration $defaultConfiguration
    if ($movePlan.PSObject.TypeNames[0] -ne 'KNAT.DRA.GroupMovePlan' -or
        $movePlan.EligibleCount -ne 1 -or $movePlan.ReadyForExecution -or
        $moveOffline.ValidationMode -ne 'Offline' -or $moveOffline.ReadyForExecution -or
        [bool]$defaultConfiguration.EffectiveConfiguration.DRA.allowGroupMove) {
        throw 'DRA group-move offline planning or shipped safety gate validation failed.'
    }
    $moveInvokeSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Public\DRA\Invoke-KNATDRAGroupMove.ps1'))
    $moveCommandSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\DRA\Invoke-KNATDRAGroupMoveCommand.ps1'))
    if (-not $moveInvokeSource.Contains('SupportsShouldProcess = $true') -or
        -not $moveInvokeSource.Contains("ConfirmImpact = 'High'") -or
        $moveInvokeSource.Contains('ShouldRetry') -or
        $moveCommandSource.Contains('IgnoreCertificateErrors')) {
        throw 'DRA group-move ShouldProcess, no-retry, or certificate-boundary validation failed.'
    }

    $diagnosticSnapshot = Get-KNATDiagnosticSnapshot -Configuration $defaultConfiguration
    if ($diagnosticSnapshot.PSObject.TypeNames[0] -ne 'KNAT.DiagnosticSnapshot' -or
        $diagnosticSnapshot.NetworkActivityPerformed -or
        $diagnosticSnapshot.RemoteActivityPerformed -or
        $diagnosticSnapshot.DRA.ModuleDiscoveryPerformed -or
        -not $diagnosticSnapshot.ModuleIntegrity.IsComplete) {
        throw 'Local diagnostic snapshot validation failed.'
    }

    # Tanium Gateway API (0.22.0): every gate ships closed, the provider report needs no network,
    # and only the single HTTP seam calls Invoke-WebRequest.
    $shippedTaniumApi = $defaultConfiguration.EffectiveConfiguration.Tanium.api
    $taniumProvider = Get-KNATTaniumProvider -Configuration $defaultConfiguration -SecretRoot (Join-Path $configurationTestRoot 'tanium-secrets')
    if ($shippedTaniumApi.enabled -isnot [bool] -or $shippedTaniumApi.enabled -or
        $shippedTaniumApi.allowTokenPersistence -isnot [bool] -or $shippedTaniumApi.allowTokenPersistence -or
        $shippedTaniumApi.allowLiveQuestions -isnot [bool] -or $shippedTaniumApi.allowLiveQuestions -or
        -not [string]::IsNullOrEmpty([string]$shippedTaniumApi.serverUrl) -or
        $taniumProvider.State -ne 'Disabled' -or $taniumProvider.NetworkActivityPerformed -or
        $diagnosticSnapshot.Tanium.ApiGateOpen -or $diagnosticSnapshot.Tanium.NetworkActivityPerformed) {
        throw 'The shipped Tanium Gateway API gates are not closed.'
    }
    $taniumDisabledRefused = $false
    try { $null = Test-KNATTaniumConnection -Configuration $defaultConfiguration } catch { $taniumDisabledRefused = ($_.FullyQualifiedErrorId -eq 'KNAT_TANIUM_DISABLED') }
    if (-not $taniumDisabledRefused) { throw 'Test-KNATTaniumConnection did not refuse to run with the shipped gates.' }
    # The data commands check the same gate before any name, token or network work, so these
    # calls need no mock and write no operation record.
    $taniumShippedOperationRoot = Join-Path $configurationTestRoot 'tanium-operations'
    foreach ($taniumDataCall in @(
            { Get-KNATTaniumEndpoint -ComputerName 'PC01' -Configuration $defaultConfiguration -OperationRoot $taniumShippedOperationRoot },
            { Get-KNATTaniumInstalledApplication -ComputerName 'PC01' -Configuration $defaultConfiguration -OperationRoot $taniumShippedOperationRoot },
            { Get-KNATTaniumComputerGroup -Configuration $defaultConfiguration -OperationRoot $taniumShippedOperationRoot },
            { Invoke-KNATTaniumQuestion -ComputerName 'PC01' -Sensor 'Computer Name' -Configuration $defaultConfiguration -OperationRoot $taniumShippedOperationRoot -Confirm:$false }
        )) {
        $taniumDataRefused = $false
        try { $null = & $taniumDataCall } catch { $taniumDataRefused = ($_.FullyQualifiedErrorId -eq 'KNAT_TANIUM_DISABLED') }
        if (-not $taniumDataRefused) { throw "A Tanium data command did not refuse to run with the shipped gates: $taniumDataCall" }
    }
    if (Test-Path -LiteralPath $taniumShippedOperationRoot) { throw 'A refused Tanium data command wrote an operation record.' }
    $webCallers = @(
        foreach ($sourceFile in @(Get-ChildItem -LiteralPath (Join-Path $sourceRoot 'Source\KNAT') -Filter '*.ps1' -File -Recurse)) {
            $sourceTokens = $null
            $sourceErrors = $null
            $sourceAst = [System.Management.Automation.Language.Parser]::ParseFile($sourceFile.FullName, [ref]$sourceTokens, [ref]$sourceErrors)
            foreach ($commandAst in $sourceAst.FindAll({ param ($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                if ($commandAst.GetCommandName() -in @('Invoke-WebRequest', 'Invoke-RestMethod')) { $sourceFile.Name }
            }
        }
    )
    if (($webCallers -join ',') -ne 'Invoke-KNATTaniumHttpRequest.ps1') {
        throw "Web requests must go through the Tanium HTTP seam only: $($webCallers -join ', ')"
    }
    foreach ($privateTaniumName in @('Invoke-KNATTaniumHttpRequest', 'Invoke-KNATTaniumGraphQL', 'Read-KNATTaniumSavedApiToken', 'Resolve-KNATTaniumApiToken', 'Get-KNATTaniumQueryText')) {
        if ($null -ne (Get-Command -Name $privateTaniumName -ErrorAction SilentlyContinue)) {
            throw "Private Tanium function was unexpectedly exported: $privateTaniumName"
        }
    }
    $supportBundlePath = Join-Path $configurationTestRoot 'synthetic-support.zip'
    $supportBundle = Export-KNATSupportBundle -Path $supportBundlePath -Configuration $defaultConfiguration -Confirm:$false
    if ($supportBundle.PSObject.TypeNames[0] -ne 'KNAT.SupportBundle' -or
        $supportBundle.FileCount -ne 2 -or
        -not (Test-Path -LiteralPath $supportBundle.Path -PathType Leaf)) {
        throw 'Minimal support-bundle creation failed.'
    }
    $badSupportPathRejected = $false
    try { $null = & $module { Resolve-KNATLocalSupportBundlePath -Path '\\server\share\support.zip' } } catch { $badSupportPathRejected = $true }
    if (-not $badSupportPathRejected) { throw 'A network support-bundle path was accepted.' }

    Write-Host '[PASS] DRA is parked in shipped configuration while its source remains available for future work.' -ForegroundColor Green
    Write-Host '[PASS] Local diagnostics report runtime, configuration, GUI, paths, and module integrity without remote activity.' -ForegroundColor Green
    Write-Host '[PASS] Tanium Gateway API gates ship closed, report without network activity, and web requests use only the Tanium HTTP seam.' -ForegroundColor Green
    Write-Host '[PASS] Minimal support bundles contain diagnostics and a content description.' -ForegroundColor Green
    Write-Host '[PASS] Support-bundle path validation rejects network destinations.' -ForegroundColor Green
    Write-Host '[PASS] Native LDAP searches use an explicit bind and request timeout without DirectorySearcher.FindAll().' -ForegroundColor Green
    Write-Host '[PASS] Organizational-unit discovery uses bounded escaped directory filters.' -ForegroundColor Green
    Write-Host '[PASS] Disabled and stale account reports use explicit replicated activity criteria.' -ForegroundColor Green
    Write-Host '[PASS] Administrative accounts use configured suffix and personal-title indicators.' -ForegroundColor Green
    Write-Host '[PASS] Organizational mailbox discovery uses the employeeType G directory indicator.' -ForegroundColor Green
    Write-Host '[PASS] DRA request records reject sensitive parameter names.' -ForegroundColor Green
    Write-Host '[PASS] The public DRA command created a local non-submitted JSON artifact.' -ForegroundColor Green
    Write-Host '[PASS] DRA provider discovery returned a typed local module state without contacting a server.' -ForegroundColor Green
    Write-Host '[PASS] Synthetic DRA read-only queries used only mapped Get-DRA commands.' -ForegroundColor Green
    Write-Host '[PASS] DRA installer validation rejected unsupported local media before process launch.' -ForegroundColor Green
    Write-Host '[PASS] Endpoint health classifies disk and restart evidence without changing the target.' -ForegroundColor Green
    Write-Host '[PASS] ConfigMgr client health uses read-only service and registry evidence.' -ForegroundColor Green
    Write-Host '[PASS] Tanium client health omits server names unless explicitly selected.' -ForegroundColor Green
    Write-Host '[PASS] Windows Update status does not initiate a scan or claim compliance.' -ForegroundColor Green
    Write-Host '[PASS] Endpoint-security health omits management server names and performs no scan or remediation.' -ForegroundColor Green
    Write-Host '[PASS] Windows baseline returns OEM and operating-system evidence without claiming compliance.' -ForegroundColor Green
    Write-Host '[PASS] Consolidated health assessment preserves component evidence and remains read-only.' -ForegroundColor Green
    Write-Host '[PASS] Local health report export created a flattened CSV artifact.' -ForegroundColor Green
    Write-Host '[PASS] Health report export rejects UNC paths before file access.' -ForegroundColor Green
    Write-Host '[PASS] Blocks 45 through 52 helpers remain private except approved health commands.' -ForegroundColor Green
    Write-Host '[PASS] Blocks 41 through 44 helpers remain private except approved public commands.' -ForegroundColor Green
    Write-Host '[PASS] KNAT foundation module imported successfully.' -ForegroundColor Green
    Write-Host '[PASS] DOMAIN\username user identities are normalized for directory lookup.' -ForegroundColor Green
    Write-Host '[PASS] Direct group DNs use exact object binding instead of batched DN filters.' -ForegroundColor Green
    Write-Host '[PASS] Exact native ADSI group binds escape forward slashes and use non-throwing cleanup.' -ForegroundColor Green
    Write-Host '[PASS] Combined membership preserves direct results when transitive lookup fails.' -ForegroundColor Green
    Write-Host '[PASS] Primary groups use exact SID binding instead of primaryGroupToken matching.' -ForegroundColor Green

    Write-Host '[PASS] Manifest exports match the implemented public commands.' -ForegroundColor Green
    Write-Host ("[PASS] Get-KNATVersion returned KNAT.ApplicationVersion $expectedModuleVersion.") -ForegroundColor Green
    Write-Host '[PASS] Get-KNATRuntime returned KNAT.RuntimeInfo.' -ForegroundColor Green
    Write-Host '[PASS] Application root resolves to the loaded module directory.' -ForegroundColor Green
    Write-Host '[PASS] Data root resolves beneath the current identity Documents folder.' -ForegroundColor Green
    Write-Host '[PASS] Operation temporary path was created beneath the Windows temporary directory.' -ForegroundColor Green
    Write-Host '[PASS] Empty operation identifiers are rejected.' -ForegroundColor Green
    Write-Host '[PASS] Shipped default configuration loaded.' -ForegroundColor Green
    Write-Host '[PASS] Valid user override passed validation and merged with defaults.' -ForegroundColor Green
    Write-Host '[PASS] Last-valid configuration was written and used for fallback.' -ForegroundColor Green
    Write-Host '[PASS] Unknown and out-of-range settings were rejected.' -ForegroundColor Green
    Write-Host '[PASS] Malformed user configuration fell back to shipped defaults.' -ForegroundColor Green
    Write-Host '[PASS] Existing JSON files were atomically replaced without leftover backup files.' -ForegroundColor Green
    Write-Host '[PASS] Operation factory returned a typed record with native duration data.' -ForegroundColor Green
    Write-Host '[PASS] Operation factory rejected an invalid identifier or count state.' -ForegroundColor Green
    Write-Host '[PASS] Target-result factory preserved native numbers, dates, and arrays.' -ForegroundColor Green
    Write-Host '[PASS] Target-result factory rejected an inconsistent read-only result.' -ForegroundColor Green
    Write-Host '[PASS] Manual error factory returned KNAT.ErrorRecord.' -ForegroundColor Green
    Write-Host '[PASS] Caught PowerShell error was normalized as KNAT.ErrorRecord.' -ForegroundColor Green
    Write-Host '[PASS] Result factories remain private module functions.' -ForegroundColor Green
    Write-Host '[PASS] Stable launcher resolved and validated the exact KNAT module manifest.' -ForegroundColor Green
    Write-Host '[PASS] Start-KNAT returned a typed command-line application session.' -ForegroundColor Green
    Write-Host '[PASS] Application start, configuration, and close events were logged.' -ForegroundColor Green
    Write-Host '[PASS] Application lifecycle events used one consistent session identifier.' -ForegroundColor Green
    Write-Host '[PASS] GUI mode returned an explicit ready or unavailable state without opening a window.' -ForegroundColor Green
    Write-Host '[PASS] WPF XAML contains every required named control.' -ForegroundColor Green
    Write-Host '[PASS] GUI availability and window-hosting helpers remain private.' -ForegroundColor Green
    Write-Host '[PASS] GUI Operations workspace lists and inspects bounded local operation history read-only and rejects network folders.' -ForegroundColor Green
    Write-Host '[PASS] GUI workspace navigation exposes endpoint and directory-search work areas.' -ForegroundColor Green
    Write-Host '[PASS] GUI directory search is wired to bounded user, computer, and group commands.' -ForegroundColor Green
    Write-Host '[PASS] GUI endpoint workspace exposes core, operational, network, device, and event inventory views.' -ForegroundColor Green
    Write-Host '[PASS] GUI endpoint inventory normalizes successful target data into structured rows.' -ForegroundColor Green
    Write-Host '[PASS] GUI endpoint event, network, and displayed results use explicit limits.' -ForegroundColor Green
    Write-Host '[PASS] GUI endpoint details remain opt-in and expose no endpoint mutation actions.' -ForegroundColor Green
    Write-Host '[PASS] GUI health workspace exposes selectable endpoint, management, update, security, baseline, and consolidated evidence.' -ForegroundColor Green
    Write-Host '[PASS] GUI health thresholds and hot-fix bounds are validated for one target.' -ForegroundColor Green
    Write-Host '[PASS] GUI health management-server details remain explicitly opt-in.' -ForegroundColor Green
    Write-Host '[PASS] GUI health reports use successful assessment results and the local CSV or JSON exporter.' -ForegroundColor Green
    Write-Host '[PASS] GUI structured table, JSON, and session-history views are present.' -ForegroundColor Green
    Write-Host '[PASS] GUI results export to local JSON and CSV while rejecting network paths.' -ForegroundColor Green
    Write-Host '[PASS] GUI nested directory responses normalize into structured result rows.' -ForegroundColor Green
    Write-Host '[PASS] GUI status and history preserve truncation, completeness, and provider warnings.' -ForegroundColor Green
    Write-Host '[PASS] GUI result normalization preserves standalone directory detail objects.' -ForegroundColor Green
    Write-Host '[PASS] GUI directory tools are wired to bounded detail, membership, member, and comparison commands.' -ForegroundColor Green
    Write-Host '[PASS] GUI directory reports expose bounded organizational-unit, account, administrative-account, and mailbox queries.' -ForegroundColor Green
    Write-Host '[PASS] GUI stale-account reporting preserves replicated-activity limitations and explicit query bounds.' -ForegroundColor Green
    Write-Host '[PASS] GUI DRA parameters accept only a named JSON object for validated handoff values.' -ForegroundColor Green
    Write-Host '[PASS] GUI DRA handoff creation is confirmed, local only, and explicitly NotSubmitted.' -ForegroundColor Green
    Write-Host '[PASS] GUI DRA integration is parked without startup discovery or installation prompts.' -ForegroundColor Green
    Write-Host '[PASS] DRA group-move planning, separate execution gate, and no-retry safety boundary are valid.' -ForegroundColor Green
    Write-Host '[PASS] GUI diagnostics expose local snapshots and protected support-bundle creation.' -ForegroundColor Green
    Write-Host '[PASS] GUI directory tools expose no Active Directory mutation commands.' -ForegroundColor Green
    Write-Host '[PASS] Operation record and history index were written.' -ForegroundColor Green
    Write-Host '[PASS] Stored operation round-trip preserved GUID, date, and duration types.' -ForegroundColor Green
    Write-Host '[PASS] Operation-history filtering returned the expected record.' -ForegroundColor Green
    Write-Host '[PASS] Operation-history index contains complete valid JSON Lines.' -ForegroundColor Green
    Write-Host '[PASS] Operation-storage functions remain private module functions.' -ForegroundColor Green
    Write-Host '[PASS] Identity context returned process, session, and association data.' -ForegroundColor Green
    Write-Host '[PASS] Target normalization recognized local aliases and valid computer names.' -ForegroundColor Green
    Write-Host '[PASS] Invalid and duplicate targets remained visible and were excluded from execution.' -ForegroundColor Green
    Write-Host '[PASS] IP targets require explicit AllowIPAddress selection.' -ForegroundColor Green
    Write-Host '[PASS] CSV target import preserved metadata and source row numbers.' -ForegroundColor Green
    Write-Host '[PASS] Target maximum limits were enforced.' -ForegroundColor Green
    Write-Host '[PASS] ProbeLevel None performed no capability probes.' -ForegroundColor Green
    Write-Host '[PASS] Invalid targets produced InvalidTarget capability results.' -ForegroundColor Green
    Write-Host '[PASS] Execution planning separated eligible and ineligible targets.' -ForegroundColor Green
    Write-Host '[PASS] Execution planning created bounded target batches.' -ForegroundColor Green
    Write-Host '[PASS] Execution checkpoint data round-tripped successfully.' -ForegroundColor Green
    Write-Host '[PASS] Phase 2 implementation functions remain private except approved public commands.' -ForegroundColor Green
    Write-Host '[PASS] Active Directory provider discovery completed without contacting a domain controller.' -ForegroundColor Green
    Write-Host '[PASS] LDAP assertion values escaped filter metacharacters.' -ForegroundColor Green
    Write-Host '[PASS] User search filters use bounded escaped LDAP criteria.' -ForegroundColor Green
    Write-Host '[PASS] Single criteria and boxed Boolean directory filters remain safe under strict mode.' -ForegroundColor Green
    Write-Host '[PASS] Computer and group search filters were constructed safely.' -ForegroundColor Green
    Write-Host '[PASS] Synthetic user search results preserved typed account state and object GUID.' -ForegroundColor Green
    Write-Host '[PASS] Synthetic computer search results returned the expected typed record.' -ForegroundColor Green
    Write-Host '[PASS] Synthetic group search results classified category and scope.' -ForegroundColor Green
    Write-Host '[PASS] Binary object GUID values survived user, computer, and group result conversion.' -ForegroundColor Green
    Write-Host '[PASS] Valid Active Directory domain profile passed configuration validation.' -ForegroundColor Green
    Write-Host '[PASS] Configured Active Directory domain profile resolved without network access.' -ForegroundColor Green
    Write-Host '[PASS] Active Directory implementation functions remain private except approved search commands.' -ForegroundColor Green
    Write-Host '[PASS] Active Directory detail conversion preserved typed GUID and multivalue attributes.' -ForegroundColor Green
    Write-Host '[PASS] Exact Active Directory identity filters escaped metacharacters.' -ForegroundColor Green
    Write-Host '[PASS] Direct, nested, and primary membership filters were constructed safely.' -ForegroundColor Green
    Write-Host '[PASS] Synthetic group members were classified by directory object class.' -ForegroundColor Green
    Write-Host '[PASS] Membership comparison returned common and account-specific groups.' -ForegroundColor Green
    Write-Host '[PASS] Invalid Active Directory detail property names were rejected.' -ForegroundColor Green
    Write-Host '[PASS] Shared inventory runtime carried collector context into bounded workers.' -ForegroundColor Green
    Write-Host '[PASS] Local operating-system inventory returned a successful read-only result.' -ForegroundColor Green
    Write-Host '[PASS] Operating-system inventory preserved version, date, and uptime types.' -ForegroundColor Green
    Write-Host '[PASS] Local hardware inventory returned a successful typed result.' -ForegroundColor Green
    Write-Host '[PASS] Hardware inventory returned core system and processor data.' -ForegroundColor Green
    Write-Host '[PASS] Hardware inventory preserved memory and fixed-disk collections.' -ForegroundColor Green
    Write-Host '[PASS] Quick computer summary combined operating-system and hardware data.' -ForegroundColor Green
    Write-Host '[PASS] Quick computer summary remained read-only.' -ForegroundColor Green
    Write-Host '[PASS] Inventory operations persisted operation records.' -ForegroundColor Green
    Write-Host '[PASS] Inventory operations persisted per-target result records.' -ForegroundColor Green
    Write-Host '[PASS] Inventory implementation functions remain private.' -ForegroundColor Green
    Write-Host '[PASS] Local operating-system inventory returned typed Windows data.' -ForegroundColor Green
    Write-Host '[PASS] Local network inventory returned typed adapter collections.' -ForegroundColor Green
    Write-Host '[PASS] Local session inventory returned a typed session collection.' -ForegroundColor Green
    Write-Host '[PASS] Pending-restart detection returned evidence and uncertainty state.' -ForegroundColor Green
    Write-Host '[PASS] Installed-software inventory returned registry-based application data.' -ForegroundColor Green
    Write-Host '[PASS] Installed-software inventory did not expose raw uninstall commands.' -ForegroundColor Green
    Write-Host '[PASS] Local process inventory returned the current process without optional sensitive fields.' -ForegroundColor Green
    Write-Host '[PASS] Local service inventory returned structured service configuration.' -ForegroundColor Green
    Write-Host '[PASS] Local printer inventory returned a typed collection.' -ForegroundColor Green
    Write-Host '[PASS] Local print-job inventory returned a typed collection.' -ForegroundColor Green
    Write-Host '[PASS] BitLocker status inventory excluded recovery secrets and protector identifiers.' -ForegroundColor Green
    Write-Host '[PASS] Local network-connection inventory returned a bounded typed result.' -ForegroundColor Green
    Write-Host '[PASS] Network-connection inventory performed no reverse DNS lookup.' -ForegroundColor Green
    Write-Host '[PASS] Generic event inventory returned a bounded typed result.' -ForegroundColor Green
    Write-Host '[PASS] Empty event result sets remain successful.' -ForegroundColor Green
    Write-Host '[PASS] Logon event preset returned data or an explicit authorization result based on Security-log access.' -ForegroundColor Green
    Write-Host '[PASS] Logon event queries remain bounded by MaxEvents when Security-log access is available.' -ForegroundColor Green
    Write-Host '[PASS] Synthetic logon event transformed into a typed structured record.' -ForegroundColor Green
    Write-Host '[PASS] Windows Update event preset returned a bounded typed result.' -ForegroundColor Green
    Write-Host '[PASS] Event inventory implementation functions remain private.' -ForegroundColor Green
    Write-Host '[PASS] Local inventory tests contacted no remote endpoint.' -ForegroundColor Green
    Write-Host '[PASS] Log-event factory returned KNAT.LogEvent.' -ForegroundColor Green
    Write-Host '[PASS] Sensitive log fields were recursively redacted.' -ForegroundColor Green
    Write-Host '[PASS] Application-log path uses the expected daily JSON Lines name.' -ForegroundColor Green
    Write-Host '[PASS] Unsupported log event types are rejected.' -ForegroundColor Green
    Write-Host '[PASS] Log-event outcome counts cannot exceed target counts.' -ForegroundColor Green
    Write-Host '[PASS] JSON Lines writer produced two valid UTF-8 events without a BOM.' -ForegroundColor Green
    Write-Host '[PASS] Get-KNATLog returned the requested bounded tail event.' -ForegroundColor Green
    Write-Host '[PASS] Logging implementation functions remain private.' -ForegroundColor Green
}
finally {
    if (Test-Path -LiteralPath $inventoryTestRoot) {
        Remove-Item -LiteralPath $inventoryTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $applicationTestRoot) {
        Remove-Item -LiteralPath $applicationTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $phase2TestRoot) {
        Remove-Item -LiteralPath $phase2TestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $operationTestRoot) {
        Remove-Item -LiteralPath $operationTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $loggingTestRoot) {
        Remove-Item -LiteralPath $loggingTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $configurationTestRoot) {
        Remove-Item -LiteralPath $configurationTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $expectedOperationRoot -PathType Container) {
        Remove-Item -LiteralPath $expectedOperationRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (-not $temporaryRootExisted -and (Test-Path -LiteralPath $expectedTemporaryRoot -PathType Container)) {
        $remainingItems = @(Get-ChildItem -LiteralPath $expectedTemporaryRoot -Force -ErrorAction SilentlyContinue)
        if ($remainingItems.Count -eq 0) {
            Remove-Item -LiteralPath $expectedTemporaryRoot -Force -ErrorAction SilentlyContinue
        }
    }
    if ($null -ne $module) {
        Remove-Module -Name $module.Name -Force -ErrorAction SilentlyContinue
    }
}
