# KNAT DEVELOPMENT HANDOFF

Document status: development handoff for the cumulative KNAT 0.18.0 source package.
Prepared: 2026-12-08.
Source baseline: `KNAT-Source-0.18.0-GuiDRAGroupMove.zip`.

This file records the concrete source baseline, design decisions, operating boundaries, release history, validation state, build conventions, command surface, configuration, known gaps, and proposed next work used to continue KNAT development. It does not grant permission to enable DRA, perform directory changes, query systems, or release collected data. The receiving developer must use authorized systems, current credentials, applicable need-to-know, and organizational handling/release procedures.

## 1. Current baseline and integrity

- Product: Kirtland NIPR Admin Tool (KNAT).
- Current source version: `0.18.0`.
- Module GUID: `b8bc43cb-8baa-4612-9c5c-8d854403f33d`.
- Module root: `Source/KNAT/KNAT.psm1`.
- Manifest: `Source/KNAT/KNAT.psd1`.
- Minimum PowerShell version declared by the manifest: `5.1`.
- Compatible PowerShell editions: `Desktop` and `Core`.
- Preferred configured PowerShell version: `7.7`; Windows PowerShell 5.1 fallback is enabled.
- Source ZIP SHA-256: `1df706b2e4dd8028ac68409fd98beedfd965e920e650776f498458a2b1d602ab`.
- Source ZIP size: `376482` bytes.
- ZIP members: `269`; expanded content: `1096209` bytes; CRC failure: `None`.
- `foundation-file-inventory.json` records: `268`. The inventory excludes itself and hashes the other package files.
- Manifest `FileList` entries: `234`.
- Public command files: `60`; actual exported public functions: `60` unique names.
- Private implementation files: `166`.
- Unit test files: `19`; static count of Pester `It` cases: `134`.
- Named XAML controls: `104`.

Important count correction: the actual 0.18.0 module loader and manifest export 60 functions. Any earlier note stating 59 exports is incorrect; use the source-derived count of 60.

## 2. Validation state

- The isolated development environment used to package 0.18.0 did not contain Windows PowerShell or PowerShell 7, WPF, Active Directory, CIM/WSMan Windows providers, or DRA PowerShell Extensions. No claim is made that 0.18.0 was executed here.
- Static/package checks completed for 0.18.0: ZIP path safety, unique members, ZIP CRC, exact file inventory hashes/count, manifest/export comparison, XAML XML parsing/name checks, source/test inventory, and static Pester case counting.
- The user previously reported that all tests passed before development advanced to 0.18.0. Treat that as a user-reported result for the predecessor baseline, not as execution evidence for 0.18.0.
- 0.18.0 still requires execution on an authorized Windows workstation in both Windows PowerShell 5.1 and the approved PowerShell 7 version. DRA tests require a separately authorized DRA test environment and compatible installed vendor extensions.

Required Windows commands:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
.\Launcher\KNAT.ps1 -Mode Gui
```

Expected package test baseline stated in the 0.18.0 README: cumulative foundation and execution-runtime self-tests plus 134 Pester tests. Record actual Passed/Failed/Skipped totals, PowerShell version, Pester version, Windows release, and whether DRA extensions were present when testing.

## 3. Mission and functional scope

KNAT is a Windows administration support tool with a PowerShell module, launcher, WPF workspace, local operation/result storage, and tests. The current cumulative capabilities are:

- Local and remote Windows inventory through bounded execution and CIM/WSMan-oriented providers.
- Target import, resolution, capability checks, target-count bounds, warning thresholds, execution checkpoints, progress, results, cancellation requests, and local operation history.
- Active Directory user/computer/group search, details, membership, group-member enumeration, membership comparison, organizational-unit discovery, disabled/stale account reporting, administrative-account discovery, and organizational-mailbox discovery.
- Endpoint health evidence: disk/restart, ConfigMgr client, Tanium client, Windows Update status, endpoint-security evidence, Windows baseline evidence, and consolidated health assessment.
- Local JSON/CSV health report export, local GUI result export, diagnostic snapshots, and support-bundle ZIP creation.
- Optional DRA provider discovery/read support and guarded group-move command-line/GUI source. DRA remains disabled by default.

Non-capabilities and deliberate exclusions:

- No autonomous remediation, update installation, software installation, restart, shutdown, process termination, service changes, network changes, print changes, audit-policy changes, BitLocker recovery-material collection, reverse DNS, or broad Active Directory mutation workflow.
- DRA is not downloaded or bundled. KNAT does not silently install it, bypass certificate checks, accept alternate credentials, bypass DRA powers, retry uncertain move submissions, parallelize group moves, or perform automatic rollback.
- Health and baseline results are triage evidence, not compliance certification.
- Stale-account activity uses replicated `lastLogonTimestamp`, not an authoritative per-domain-controller last-logon calculation.
- GUI actions operate on one operator-selected target at a time in the current design.

## 4. Repository layout

```text
Build/README.md                         Build/release procedure and package checks
CHANGELOG.md                            Full cumulative release history
Documentation/DEVELOPMENT.md            Design boundaries and validation notes
Documentation/DRA-GROUP-MOVE.md         DRA move gates, CSV contract, workflow
Examples/DRA/MoveToOU_Grps.csv          Synthetic group-move CSV example
Launcher/KNAT.ps1                       Development/installed launcher
Launcher/README.md                      Launcher notes
README.md                               Operator/developer overview and validation
Source/KNAT/Config/                     Default configuration and config notes
Source/KNAT/Private/                    Internal implementation, recursively dot-sourced
Source/KNAT/Public/                     Exported command implementation
Source/KNAT/UI/MainWindow.xaml          WPF window
Source/KNAT/KNAT.psd1                   Module manifest and FileList
Source/KNAT/KNAT.psm1                   Loader, public-command assertion, export list
Tests/Invoke-KNATAllSelfTests.ps1       Cumulative self-test entry point
Tests/Invoke-KNATFoundationSelfTest.ps1 Foundation/static/local checks
Tests/Invoke-KNATExecutionRuntimeSelfTest.ps1 Execution-runtime checks
Tests/Unit/*.Tests.ps1                  Pester unit/regression suites
foundation-file-inventory.json          SHA-256 and byte size for package files
```

Private source counts by component:

- `Application`: 1 files.
- `Capabilities`: 7 files.
- `Configuration`: 6 files.
- `DRA`: 11 files.
- `Directory`: 45 files.
- `Execution`: 13 files.
- `Health`: 16 files.
- `Identity`: 1 files.
- `Inventory`: 32 files.
- `Logging`: 6 files.
- `Operations`: 5 files.
- `Paths`: 3 files.
- `Results`: 3 files.
- `Support`: 3 files.
- `Targets`: 3 files.
- `UI`: 11 files.

Public source counts by component:

- `Application`: 3 files.
- `Configuration`: 2 files.
- `DRA`: 6 files.
- `Directory`: 14 files.
- `Health`: 8 files.
- `Identity`: 1 files.
- `Inventory`: 16 files.
- `Logging`: 1 files.
- `Operations`: 4 files.
- `Support`: 2 files.
- `Targets`: 3 files.

## 5. Module loading and interface rules

- `KNAT.psm1` enables `Set-StrictMode -Version Latest`.
- It recursively finds and sorts every `*.ps1` file below `Private` and `Public`, then dot-sources private files followed by public files using the combined sorted lists.
- Load failure throws with the failing source-file path and original exception message.
- The module maintains an explicit `$script:KNATPublicFunctions` list, asserts every listed function exists, and exports only that list.
- `KNAT.psd1` maintains a second explicit `FunctionsToExport` list. Keep the manifest and module-loader lists identical.
- Keep the manifest `FileList` synchronized with every module file. Keep `foundation-file-inventory.json` synchronized with the entire release package except the inventory file itself.
- Do not silently rename commands, change existing parameter contracts, remove result properties, change schemas, or upgrade runtime/dependency requirements.
- No third-party PowerShell dependency is bundled. The ActiveDirectory module, Windows providers, WPF, PrintManagement, and DRA extensions are optional/runtime-dependent providers.

## 6. Launcher behavior

`Launcher/KNAT.ps1` requires PowerShell 5.1 and accepts `ModulePath`, `Mode`, `UserConfigurationPath`, `LastValidConfigurationPath`, `LogPath`, `NoGuiShow`, `ValidateOnly`, and `PassThru`.

Module resolution order:

1. Explicit `-ModulePath`; if it is a directory, append `KNAT.psd1`.
2. `Launcher/Application/Current.json`, schema `1.0`, using `activeVersion` to resolve `Launcher/Application/Versions/<version>/KNAT.psd1`.
3. Development fallback `Launcher/../Source/KNAT/KNAT.psd1`.
4. Throw if none exists.

The launcher runs `Test-ModuleManifest`, requires module name `KNAT`, can return a validation object without importing under `-ValidateOnly`, imports with `-Force`, then calls `Start-KNAT`. Valid modes are `Auto`, `CommandLine`, and `Gui`. `Auto` currently selects the command-line foundation; it does not automatically open WPF.

## 7. Data, logs, operations, and path rules

- Default data root mode is fixed to the current identity's Windows Documents known folder, with child folder `KNAT`: `<Documents>\KNAT`.
- Default operation root: `<Documents>\KNAT\Operations`. Each operation uses a GUID-named directory.
- Operation files include `operation.json`, `results.jsonl`, `progress.json`, `progress.jsonl`, and checkpoint/cancellation files used by the execution runtime.
- Default application log root: `<Documents>\KNAT\Logs\Application`. Logging is JSON Lines. If the normal log path cannot be used, the writer can fall back below the KNAT temporary root.
- Default log maximum size: 25 MB; retention: 90 days. Operation history retention: 180 days. Startup removal of expired data is disabled.
- Local exporters reject UNC paths, forward-slash network paths, URI paths, provider-qualified paths, wildcard paths, and mapped network drives. Preserve this rule for health reports, GUI exports, support bundles, and DRA local artifacts.
- Support bundle minimum content is `diagnostics.json` and `README.txt`. Effective configuration and bounded logs are explicit opt-in content. A bundle must be reviewed before release because optional content can contain operational details.
- GUI session history is in-memory and separate from persisted operation history.

## 8. Result and execution conventions

- Public collectors return structured objects with KNAT type names. Preserve status, target, timing, provider, truncation, warning, and error information rather than flattening away partial-state evidence.
- Multi-target execution is bounded by configuration. Current defaults: maximum targets 1000; warning threshold 100; default throttle 15; maximum throttle 64; timeout 60 seconds; retry count 1; checkpoint batch size 25.
- Execution checkpoints recognize target states: `Pending`, `InProgress`, `Succeeded`, `Failed`, `Skipped`, `TimedOut`, `Cancelled`, `VerificationFailed`, and `Unknown`.
- Progress records include operation ID, timestamp, function, status, total/completed and per-outcome counts, percent, batch information, current target, and message.
- Cancellation is cooperative through persisted cancellation-request state. Do not describe `Stop-KNATOperation` as forcibly terminating arbitrary PowerShell processes.
- DRA group moves are intentionally sequential and do not use the general retry behavior after submission.

## 9. GUI architecture and current tabs

- WPF readiness requires Windows, FullLanguage mode, loadable WPF assemblies, well-formed XAML, and a dedicated STA runspace.
- Window creation/import does not start endpoint, network, directory, or DRA queries. Actions begin only after operator input.
- `-NoGuiShow` validates GUI readiness without displaying the window.
- XAML file: `Source/KNAT/UI/MainWindow.xaml`; named controls: 104.
- Current tab headers: `Endpoint`, `Health`, `Directory Search`, `Directory Tools`, `Directory Reports`, `Diagnostics`, `DRA (Parked)`, `Table`, `JSON`, `Session History`.
- The final Table, JSON, and Session History tabs are shared result views.
- Process owner and process command-line fields are opt-in. Tanium and endpoint-security server names are opt-in. Result limits and lookback selections must continue to bound GUI calls and exports.
- The DRA tab is labeled `DRA (Parked)` and disabled while effective `DRA.enabled` is false.

## 10. DRA integration and group-move contract

DRA remains source-present but shipped-disabled. Three independent default flags are false: `DRA.enabled`, `DRA.allowInstallPrompt`, and `DRA.allowGroupMove`. Do not change these defaults without explicit authorization and a reviewed release decision.

Provider behavior:

- Discovers installed DRA modules by expected exported `Get-DRA*` read commands.
- May import through Windows PowerShell compatibility when the host supports it.
- Does not bundle vendor software. Optional installation UI accepts only an explicitly selected local MSI or EXE and relies on the vendor installer and Windows UAC.
- Read wrapper supports user, computer, group, and organizational-unit objects using the current Windows identity and runtime-inspected vendor parameters.
- `Move-DRAGroup` is inspected separately before group-move use.

CSV plan contract:

- Required: `distinguishedName`.
- Required destination: either `TargetContainer` or legacy `MoveToOU`.
- Optional: `Domain`, `Ticket`, `Reason`.
- Destination must be a full OU distinguished name in the same DNS domain as the source group.
- Import/validation reject malformed rows, duplicate sources, cross-domain moves, and oversized plans; no-op moves are reported.
- Offline import and validation perform no DRA or Active Directory activity.
- Online validation is read-only and verifies exact source group, exact target OU, and required command readiness.

Execution gates, all required:

1. Effective `DRA.enabled = true`.
2. Effective `DRA.allowGroupMove = true`.
3. Compatible DRA read commands and `Move-DRAGroup` are available and pass parameter checks.
4. Plan has passed current `Test-KNATDRAGroupMovePlan -Online`.
5. `Invoke-KNATDRAGroupMove` receives ShouldProcess approval; command has high confirmation impact.

Execution behavior:

- Re-preflights online immediately before execution.
- Processes rows sequentially.
- Does not retry a submitted move and does not roll back.
- Polls `Get-DRAGroup` for bounded post-call verification of the expected distinguished name.
- Stores operation, progress, and result records locally.
- `SubmissionFailedOrUnknown` and `MovedVerificationFailed` require operator review in DRA and Active Directory before any follow-on action. Do not resubmit automatically.

GUI-specific gates:

- Selects/imports a local CSV; shows structured preview; supports offline and read-only online validation.
- Requires ticket and reason entry in the GUI workflow.
- Online-ready plan generates exact case-sensitive phrase `MOVE <count> GROUPS <plan-prefix>`.
- Actual execution requires the exact phrase and a final high-impact warning. The GUI then calls the public command with `-Confirm:$false` only because confirmation was already captured by the GUI adapter.
- Changing CSV path, ticket, or reason invalidates validation/readiness.
- Prevents repeat execution of the same in-memory plan.
- Supports `-WhatIf` preview and local operation/progress/result refresh.
- The GUI never calls `Move-DRAGroup` directly.

## 11. Effective default configuration

The shipped default configuration is copied below exactly. User configuration is merged/validated by the configuration layer; do not add a key without updating defaults, merge/validation logic, tests, documentation, and inventory.

```json
{
  "schemaVersion": "1.0",
  "Application": {
    "displayName": "Kirtland NIPR Admin Tool",
    "shortName": "KNAT",
    "preferredPowerShellVersion": "7.7",
    "minimumPowerShellVersion": "5.1",
    "supportedWindowsReleases": [
      "24H2",
      "25H2"
    ]
  },
  "Paths": {
    "dataRootMode": "DocumentsKnownFolder",
    "dataFolderName": "KNAT"
  },
  "Runtime": {
    "preferPowerShell7": true,
    "allowWindowsPowerShell51Fallback": true
  },
  "Identity": {
    "mappingMode": "NotConfigured",
    "administrativeAccountSuffix": ".adw",
    "allowDirectAdministrativeSession": true,
    "requireVerifiedAssociationForPrivilegedActions": true
  },
  "Logging": {
    "format": "JsonLines",
    "maximumFileSizeMB": 25,
    "retentionDays": 90,
    "diagnosticLogging": false
  },
  "Operations": {
    "historyRetentionDays": 180,
    "checkpointBatchSize": 25
  },
  "Targeting": {
    "maximumTargets": 1000,
    "warningThreshold": 100
  },
  "Remoting": {
    "defaultThrottleLimit": 15,
    "maximumThrottleLimit": 64,
    "defaultTimeoutSeconds": 60,
    "retryCount": 1,
    "enableCimDcomFallback": false
  },
  "Safety": {
    "confirmOncePerBatch": true,
    "requireTicket": false,
    "requireReason": false
  },
  "Inventory": {
    "defaultDetailLevel": "Standard",
    "fullInventoryWarningThreshold": 50
  },
  "Profiles": {
    "excludedFolderNames": [
      "Default",
      "Public",
      "Administrator",
      "SDC_Admin",
      "USAF_Admin"
    ],
    "excludedSids": [],
    "excludedAccounts": [],
    "includeRoamingProfiles": false,
    "protectDisconnectedSessions": true,
    "profileRoots": [
      "C:\\Users"
    ]
  },
  "ActiveDirectory": {
    "domainProfiles": [],
    "defaultDomainProfile": "",
    "defaultProvider": "Auto",
    "defaultResultLimit": 100,
    "maximumResultLimit": 500,
    "serverTimeLimitSeconds": 20,
    "clientTimeoutSeconds": 30
  },
  "DRA": {
    "enabled": false,
    "allowInstallPrompt": false,
    "allowGroupMove": false,
    "defaultDomain": "",
    "restServer": "",
    "restPort": 0,
    "hostServer": "",
    "hostPort": 0,
    "timeoutSeconds": 100,
    "requestTypes": [
      "UnlockAccount",
      "EnableAccount",
      "DisableAccount",
      "ResetPassword",
      "AddGroupMember",
      "RemoveGroupMember",
      "UpdateAttribute",
      "MoveObject",
      "UpdateOrganizationalMailbox",
      "Other"
    ]
  },
  "Health": {
    "diskWarningFreePercent": 15,
    "diskCriticalFreePercent": 5,
    "defaultCollectionLevel": "Standard"
  },
  "ConfigMgr": {
    "enabled": true
  },
  "Tanium": {
    "enabled": true,
    "displayServerNames": false
  },
  "WindowsUpdate": {
    "applicableScanThrottle": 5,
    "installThrottle": 5
  },
  "Packages": {
    "deploymentThrottle": 5,
    "batchSize": 25,
    "defaultTimeoutMinutes": 60,
    "defaultCleanupPolicy": "RemoveOnSuccess"
  },
  "Tools": {
    "repositories": [],
    "allowLooseScripts": true,
    "followReparsePoints": false,
    "maximumScriptSizeMB": 10,
    "maximumPackageSizeMB": 500,
    "cacheMetadata": true
  },
  "RSAT": {
    "allowInstall": true,
    "featureSource": ""
  },
  "Reports": {
    "defaultFormat": "Json",
    "includeTechnicalErrors": false
  },
  "Maintenance": {
    "removeExpiredDataAtStartup": false,
    "maximumReleaseZipMB": 500,
    "maximumExpandedReleaseMB": 2048
  }
}
```

## 12. Public command catalog

The authoritative export list contains the following 60 commands. Parameter names are extracted from the source; consult each file for validation attributes, defaults, parameter sets, output types, and full behavior.

### `Get-KNATRuntime`

- Component: `Application`.
- Source: `Source/KNAT/Public/Application/Get-KNATRuntime.ps1`.
- Synopsis: Returns information about the current KNAT PowerShell runtime.
- Parameters: none.

### `Get-KNATVersion`

- Component: `Application`.
- Source: `Source/KNAT/Public/Application/Get-KNATVersion.ps1`.
- Synopsis: Returns information about the loaded KNAT module version.
- Parameters: none.

### `Start-KNAT`

- Component: `Application`.
- Source: `Source/KNAT/Public/Application/Start-KNAT.ps1`.
- Synopsis: Initializes a KNAT application session.
- Parameters: `Mode`, `UserConfigurationPath`, `LastValidConfigurationPath`, `LogPath`, `NoGuiShow`, `PassThru`

### `Get-KNATConfiguration`

- Component: `Configuration`.
- Source: `Source/KNAT/Public/Configuration/Get-KNATConfiguration.ps1`.
- Synopsis: Loads the effective KNAT configuration.
- Parameters: `UserConfigurationPath`, `LastValidConfigurationPath`, `DoNotUpdateLastValid`

### `Test-KNATConfiguration`

- Component: `Configuration`.
- Source: `Source/KNAT/Public/Configuration/Test-KNATConfiguration.ps1`.
- Synopsis: Validates a KNAT user-configuration override.
- Parameters: `Path`

### `Get-KNATDRAObject`

- Component: `DRA`.
- Source: `Source/KNAT/Public/DRA/Get-KNATDRAObject.ps1`.
- Synopsis: Retrieves an object through installed DRA PowerShell Extensions.
- Parameters: `ObjectType`, `Identity`, `Domain`, `Attribute`, `PowersForOperations`, `VisiblePropertiesOnly`, `DRARestServer`, `DRARestPort`, `DRAHostServer`, `DRAHostPort`, `TimeoutSeconds`, `Configuration`

### `Get-KNATDRAProvider`

- Component: `DRA`.
- Source: `Source/KNAT/Public/DRA/Get-KNATDRAProvider.ps1`.
- Synopsis: Reports local availability of the vendor DRA PowerShell Extensions.
- Parameters: `Import`

### `Import-KNATDRAGroupMovePlan`

- Component: `DRA`.
- Source: `Source/KNAT/Public/DRA/Import-KNATDRAGroupMovePlan.ps1`.
- Synopsis: Imports and structurally validates a bounded CSV plan for DRA group moves.
- Parameters: `Path`, `DistinguishedNameColumn`, `TargetContainerColumn`, `DomainColumn`, `TicketColumn`, `ReasonColumn`, `MaximumRows`

### `Invoke-KNATDRAGroupMove`

- Component: `DRA`.
- Source: `Source/KNAT/Public/DRA/Invoke-KNATDRAGroupMove.ps1`.
- Synopsis: Executes an online-validated DRA group-move plan with confirmation and audit records.
- Parameters: `Plan`, `DRARestServer`, `DRARestPort`, `DRAHostServer`, `DRAHostPort`, `TimeoutSeconds`, `VerificationTimeoutSeconds`, `VerificationPollSeconds`, `OperationRoot`, `Configuration`

### `New-KNATDRARequest`

- Component: `DRA`.
- Source: `Source/KNAT/Public/DRA/New-KNATDRARequest.ps1`.
- Synopsis: Creates a local JSON handoff artifact for an authorized DRA workflow.
- Parameters: `RequestType`, `TargetObjectType`, `TargetIdentity`, `DomainProfile`, `Summary`, `Parameters`, `RequestRoot`, `Configuration`

### `Test-KNATDRAGroupMovePlan`

- Component: `DRA`.
- Source: `Source/KNAT/Public/DRA/Test-KNATDRAGroupMovePlan.ps1`.
- Synopsis: Validates an imported DRA group-move plan offline or against DRA.
- Parameters: `Plan`, `Online`, `Ticket`, `Reason`, `DRARestServer`, `DRARestPort`, `DRAHostServer`, `DRAHostPort`, `TimeoutSeconds`, `Configuration`

### `Compare-KNATADGroupMembership`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Compare-KNATADGroupMembership.ps1`.
- Synopsis: No comment-based synopsis present.
- Parameters: `ReferenceIdentity`, `DifferenceIdentity`, `ObjectType`, `DomainProfile`, `Provider`, `MembershipMode`, `ResultLimit`, `Configuration`

### `Find-KNATADAdministrativeAccount`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Find-KNATADAdministrativeAccount.ps1`.
- Synopsis: Finds administrative accounts using configured suffix and directory-title indicators.
- Parameters: `DetectionMode`, `AdministrativeSuffix`, `PersonalTitle`, `SearchText`, `MatchMode`, `Enabled`, `DomainProfile`, `Provider`, `ResultLimit`, `Configuration`

### `Find-KNATADComputer`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Find-KNATADComputer.ps1`.
- Synopsis: Searches computers through a configured read-only Active Directory profile.
- Parameters: `DomainProfile`, `Provider`, `Name`, `OperatingSystem`, `OperatingSystemVersion`, `Location`, `Description`, `MatchMode`, `Enabled`, `ResultLimit`, `Configuration`

### `Find-KNATADGroup`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Find-KNATADGroup.ps1`.
- Synopsis: Searches groups through a configured read-only Active Directory profile.
- Parameters: `DomainProfile`, `Provider`, `Name`, `SamAccountName`, `Category`, `Scope`, `MailEnabled`, `MatchMode`, `ResultLimit`, `Configuration`

### `Find-KNATADOrganizationalMailbox`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Find-KNATADOrganizationalMailbox.ps1`.
- Synopsis: Finds organizational mailbox accounts through a configured Active Directory profile.
- Parameters: `DisplayName`, `SamAccountName`, `EmailAddress`, `Base`, `MatchMode`, `Enabled`, `DomainProfile`, `Provider`, `ResultLimit`, `Configuration`

### `Find-KNATADUser`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Find-KNATADUser.ps1`.
- Synopsis: Searches users through a configured read-only Active Directory profile.
- Parameters: `DomainProfile`, `Provider`, `SamAccountName`, `DisplayName`, `GivenName`, `Surname`, `Organization`, `Office`, `OfficePhone`, `DutyTitle`, `EmailAddress`, `Base`, `MatchMode`, `Enabled`, `ResultLimit`, `Configuration`

### `Get-KNATADAccountReport`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Get-KNATADAccountReport.ps1`.
- Synopsis: Returns a bounded disabled- or stale-account report for users or computers.
- Parameters: `ObjectType`, `ReportType`, `InactiveDays`, `IncludeNeverLoggedOn`, `IncludeDisabled`, `DomainProfile`, `Provider`, `ResultLimit`, `Configuration`

### `Get-KNATADComputerDetail`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Get-KNATADComputerDetail.ps1`.
- Synopsis: Returns a bounded read-only Active Directory computer detail record.
- Parameters: `Identity`, `DomainProfile`, `Provider`, `DetailLevel`, `Property`, `Configuration`

### `Get-KNATADGroupDetail`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Get-KNATADGroupDetail.ps1`.
- Synopsis: Returns a bounded read-only Active Directory group detail record.
- Parameters: `Identity`, `DomainProfile`, `Provider`, `DetailLevel`, `Property`, `Configuration`

### `Get-KNATADGroupMember`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Get-KNATADGroupMember.ps1`.
- Synopsis: No comment-based synopsis present.
- Parameters: `Identity`, `DomainProfile`, `Provider`, `MembershipMode`, `ResultLimit`, `Configuration`

### `Get-KNATADGroupMembership`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Get-KNATADGroupMembership.ps1`.
- Synopsis: No comment-based synopsis present.
- Parameters: `Identity`, `ObjectType`, `DomainProfile`, `Provider`, `MembershipMode`, `ResultLimit`, `Configuration`

### `Get-KNATADOrganizationalUnit`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Get-KNATADOrganizationalUnit.ps1`.
- Synopsis: Returns bounded organizational-unit records from a configured Active Directory profile.
- Parameters: `DomainProfile`, `Provider`, `Name`, `MatchMode`, `ResultLimit`, `Configuration`

### `Get-KNATADProvider`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Get-KNATADProvider.ps1`.
- Synopsis: Returns local availability of KNAT read-only Active Directory providers.
- Parameters: none.

### `Get-KNATADUserDetail`

- Component: `Directory`.
- Source: `Source/KNAT/Public/Directory/Get-KNATADUserDetail.ps1`.
- Synopsis: Returns a bounded read-only Active Directory user detail record.
- Parameters: `Identity`, `DomainProfile`, `Provider`, `DetailLevel`, `Property`, `Configuration`

### `Export-KNATHealthReport`

- Component: `Health`.
- Source: `Source/KNAT/Public/Health/Export-KNATHealthReport.ps1`.
- Synopsis: Exports health-assessment results to a local CSV or JSON report.
- Parameters: `InputObject`, `Path`, `Format`, `CreateDirectory`, `Force`

### `Get-KNATConfigMgrClientHealth`

- Component: `Health`.
- Source: `Source/KNAT/Public/Health/Get-KNATConfigMgrClientHealth.ps1`.
- Synopsis: Returns read-only Microsoft Configuration Manager client health evidence.
- Parameters: `InputObject`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATEndpointHealth`

- Component: `Health`.
- Source: `Source/KNAT/Public/Health/Get-KNATEndpointHealth.ps1`.
- Synopsis: Returns a read-only endpoint health assessment.
- Parameters: `InputObject`, `DiskWarningFreePercent`, `DiskCriticalFreePercent`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATEndpointSecurityHealth`

- Component: `Health`.
- Source: `Source/KNAT/Public/Health/Get-KNATEndpointSecurityHealth.ps1`.
- Synopsis: Returns read-only Trellix or McAfee endpoint-security client evidence.
- Parameters: `InputObject`, `IncludeManagementServerNames`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATHealthAssessment`

- Component: `Health`.
- Source: `Source/KNAT/Public/Health/Get-KNATHealthAssessment.ps1`.
- Synopsis: Returns a consolidated read-only endpoint health assessment.
- Parameters: `InputObject`, `DiskWarningFreePercent`, `DiskCriticalFreePercent`, `MaximumHotFixes`, `IncludeTaniumServerNames`, `IncludeSecurityManagementServerNames`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATTaniumClientHealth`

- Component: `Health`.
- Source: `Source/KNAT/Public/Health/Get-KNATTaniumClientHealth.ps1`.
- Synopsis: Returns read-only Tanium client health evidence.
- Parameters: `InputObject`, `IncludeServerNames`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATWindowsBaseline`

- Component: `Health`.
- Source: `Source/KNAT/Public/Health/Get-KNATWindowsBaseline.ps1`.
- Synopsis: Returns read-only Windows and OEM baseline evidence.
- Parameters: `InputObject`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATWindowsUpdateStatus`

- Component: `Health`.
- Source: `Source/KNAT/Public/Health/Get-KNATWindowsUpdateStatus.ps1`.
- Synopsis: Returns bounded read-only Windows Update operational status.
- Parameters: `InputObject`, `MaximumHotFixes`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATIdentityContext`

- Component: `Identity`.
- Source: `Source/KNAT/Public/Identity/Get-KNATIdentityContext.ps1`.
- Synopsis: Returns the current KNAT process and interactive-session identity context.
- Parameters: `Configuration`

### `Get-KNATBitLockerStatus`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATBitLockerStatus.ps1`.
- Synopsis: Returns BitLocker volume status without recovery secrets.
- Parameters: `InputObject`, `MountPoint`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATComputerSummary`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATComputerSummary.ps1`.
- Synopsis: Returns a quick structured computer summary.
- Parameters: `InputObject`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATEvent`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATEvent.ps1`.
- Synopsis: Returns bounded Windows event-log records.
- Parameters: `InputObject`, `LogName`, `ProviderName`, `Id`, `Level`, `StartTime`, `EndTime`, `MaxEvents`, `ExcludeMessage`, `ExcludeEventData`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATHardwareInventory`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATHardwareInventory.ps1`.
- Synopsis: Returns structured Windows hardware inventory.
- Parameters: `InputObject`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATInstalledSoftware`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATInstalledSoftware.ps1`.
- Synopsis: Returns registry-based installed-software inventory.
- Parameters: `InputObject`, `IncludeUpdates`, `IncludeSystemComponents`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATLogonEvent`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATLogonEvent.ps1`.
- Synopsis: Returns bounded Windows logon and logoff audit events.
- Parameters: `InputObject`, `EventType`, `StartTime`, `EndTime`, `MaxEvents`, `InteractiveOnly`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATNetworkConnection`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATNetworkConnection.ps1`.
- Synopsis: Returns bounded TCP and UDP endpoint inventory.
- Parameters: `InputObject`, `Protocol`, `State`, `LocalAddress`, `LocalPort`, `RemoteAddress`, `RemotePort`, `OwningProcess`, `ExcludeProcessName`, `IncludeOwner`, `MaxRecords`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATNetworkInventory`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATNetworkInventory.ps1`.
- Synopsis: Returns structured network-adapter and IP configuration inventory.
- Parameters: `InputObject`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATOperatingSystemInventory`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATOperatingSystemInventory.ps1`.
- Synopsis: Returns structured Windows operating-system inventory.
- Parameters: `InputObject`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATPrintJob`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATPrintJob.ps1`.
- Synopsis: Returns structured print-job inventory.
- Parameters: `InputObject`, `PrinterName`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATPrinter`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATPrinter.ps1`.
- Synopsis: Returns structured installed-printer inventory.
- Parameters: `InputObject`, `Name`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATProcess`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATProcess.ps1`.
- Synopsis: Returns structured Windows process inventory.
- Parameters: `InputObject`, `Name`, `ProcessId`, `IncludeOwner`, `IncludeCommandLine`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATService`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATService.ps1`.
- Synopsis: Returns structured Windows service inventory.
- Parameters: `InputObject`, `Name`, `State`, `StartMode`, `AutomaticNotRunning`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATSession`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATSession.ps1`.
- Synopsis: Returns interactive Windows session inventory.
- Parameters: `InputObject`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATWindowsUpdateEvent`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Get-KNATWindowsUpdateEvent.ps1`.
- Synopsis: Returns bounded Windows Update Client events.
- Parameters: `InputObject`, `Id`, `StartTime`, `EndTime`, `MaxEvents`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Test-KNATPendingRestart`

- Component: `Inventory`.
- Source: `Source/KNAT/Public/Inventory/Test-KNATPendingRestart.ps1`.
- Synopsis: Tests Windows restart evidence on local or remote computers.
- Parameters: `InputObject`, `ThrottleLimit`, `TimeoutSeconds`, `MaximumTargets`, `OperationRoot`

### `Get-KNATLog`

- Component: `Logging`.
- Source: `Source/KNAT/Public/Logging/Get-KNATLog.ps1`.
- Synopsis: Reads a bounded set of KNAT application-log events.
- Parameters: `Path`, `Date`, `Tail`, `EventType`

### `Get-KNATOperation`

- Component: `Operations`.
- Source: `Source/KNAT/Public/Operations/Get-KNATOperation.ps1`.
- Synopsis: Reads KNAT operation records from local operation history.
- Parameters: `OperationId`, `OperationRoot`, `FunctionName`, `Status`, `Tail`

### `Get-KNATOperationProgress`

- Component: `Operations`.
- Source: `Source/KNAT/Public/Operations/Get-KNATOperationProgress.ps1`.
- Synopsis: Reads current or historical progress for a KNAT operation.
- Parameters: `OperationId`, `Path`, `OperationRoot`, `History`, `Tail`

### `Get-KNATOperationResult`

- Component: `Operations`.
- Source: `Source/KNAT/Public/Operations/Get-KNATOperationResult.ps1`.
- Synopsis: Reads persisted per-target results for a KNAT operation.
- Parameters: `OperationId`, `Path`, `OperationRoot`, `Status`, `Succeeded`, `Tail`

### `Stop-KNATOperation`

- Component: `Operations`.
- Source: `Source/KNAT/Public/Operations/Stop-KNATOperation.ps1`.
- Synopsis: Requests cancellation of a running KNAT operation.
- Parameters: `OperationId`, `OperationRoot`

### `Export-KNATSupportBundle`

- Component: `Support`.
- Source: `Source/KNAT/Public/Support/Export-KNATSupportBundle.ps1`.
- Synopsis: Creates a local KNAT diagnostic support bundle.
- Parameters: `Path`, `Configuration`, `IncludeConfiguration`, `IncludeLogs`, `LogTail`, `CreateDirectory`, `Force`

### `Get-KNATDiagnosticSnapshot`

- Component: `Support`.
- Source: `Source/KNAT/Public/Support/Get-KNATDiagnosticSnapshot.ps1`.
- Synopsis: Returns a local KNAT diagnostic snapshot.
- Parameters: `Configuration`

### `Import-KNATTarget`

- Component: `Targets`.
- Source: `Source/KNAT/Public/Targets/Import-KNATTarget.ps1`.
- Synopsis: Imports KNAT targets from a CSV file.
- Parameters: `Path`, `ComputerNameColumn`, `AllowIPAddress`, `KeepDuplicates`, `MaximumTargets`

### `Resolve-KNATTarget`

- Component: `Targets`.
- Source: `Source/KNAT/Public/Targets/Resolve-KNATTarget.ps1`.
- Synopsis: Normalizes and validates local or remote computer targets.
- Parameters: `InputObject`, `AllowIPAddress`, `KeepDuplicates`, `MaximumTargets`, `InputSource`

### `Test-KNATTarget`

- Component: `Targets`.
- Source: `Source/KNAT/Public/Targets/Test-KNATTarget.ps1`.
- Synopsis: Performs bounded, read-only capability probes for KNAT targets.
- Parameters: `InputObject`, `ProbeLevel`, `RequiredCapability`, `TimeoutSeconds`, `AllowIPAddress`

## 13. Test suite inventory

- `Tests/Unit/Application.Tests.ps1`: 1 `It` cases.
- `Tests/Unit/Configuration.Tests.ps1`: 5 `It` cases.
- `Tests/Unit/DRA.Tests.ps1`: 7 `It` cases.
- `Tests/Unit/DRAGroupMove.Tests.ps1`: 8 `It` cases.
- `Tests/Unit/Directory.Tests.ps1`: 26 `It` cases.
- `Tests/Unit/Execution.Tests.ps1`: 1 `It` cases.
- `Tests/Unit/ExecutionRuntime.Tests.ps1`: 2 `It` cases.
- `Tests/Unit/Gui.Tests.ps1`: 27 `It` cases.
- `Tests/Unit/GuiDRAGroupMove.Tests.ps1`: 4 `It` cases.
- `Tests/Unit/Health.Tests.ps1`: 14 `It` cases.
- `Tests/Unit/Identity.Tests.ps1`: 1 `It` cases.
- `Tests/Unit/Inventory.Tests.ps1`: 18 `It` cases.
- `Tests/Unit/Launcher.Tests.ps1`: 1 `It` cases.
- `Tests/Unit/Logging.Tests.ps1`: 2 `It` cases.
- `Tests/Unit/Operations.Tests.ps1`: 1 `It` cases.
- `Tests/Unit/Paths.Tests.ps1`: 4 `It` cases.
- `Tests/Unit/Results.Tests.ps1`: 5 `It` cases.
- `Tests/Unit/Support.Tests.ps1`: 5 `It` cases.
- `Tests/Unit/Targets.Tests.ps1`: 2 `It` cases.

Additional entry points:

- `Tests/Invoke-KNATAllSelfTests.ps1`: runs the foundation and execution-runtime self-tests.
- `Tests/Invoke-KNATFoundationSelfTest.ps1`: cumulative module/config/path/result/logging/target/inventory/directory/health/GUI/DRA static and local tests.
- `Tests/Invoke-KNATExecutionRuntimeSelfTest.ps1`: execution plan, persistence, progress, result, checkpoint, and cancellation behavior.
- `Tests/Contract`, `Tests/Fixtures`, and `Tests/Integration` currently contain README placeholders rather than full test suites. Expanding these is unfinished work.

Pester compatibility decisions to preserve:

- Tests have been kept compatible with older Pester behavior, including explicit try/catch for throw assertions where needed.
- Version assertions derive from the current manifest rather than embedding an old release number.
- UNC regression fixtures use explicit literals and validate the expected leading character codes where needed.

## 14. Release lineage

- `0.1.0`: Foundation.
- `0.1.1`: Path service.
- `0.1.2`: Configuration.
- `0.1.3`: Results.
- `0.1.4`: Logging.
- `0.1.5`: Targets foundation.
- `0.1.6`: Capabilities foundation.
- `0.1.7`: Launcher, lifecycle, and operations.
- `0.2.0`: Identity, targets, capabilities, and execution.
- `0.2.4`: Execution runtime.
- `0.2.5`: Execution-runtime hotfix.
- `0.3.0`: Core inventory.
- `0.3.1`: Core-inventory hotfix.
- `0.3.2`: Core-inventory hotfix.
- `0.3.6`: Extended inventory.
- `0.4.0`: Operational inventory.
- `0.4.4`: Network and event inventory.
- `0.4.5`: Network/events hotfix.
- `0.5.0`: Directory search.
- `0.5.1`: Directory-search hotfix.
- `0.5.2`: Directory-search hotfix.
- `0.5.3`: Directory-search hotfix.
- `0.5.7`: Directory details and membership.
- `0.5.8`: Directory-membership hotfix.
- `0.5.9`: Primary-group SID hotfix.
- `0.5.10`: ADsPath slash hotfix.
- `0.6.0`: Directory reports and local DRA handoff.
- `0.6.1`: Native LDAP timeout hotfix.
- `0.6.2`: Converter-scope hotfix.
- `0.7.0`: Endpoint health.
- `0.7.1`: Windows Update hotfix.
- `0.8.0`: Health assessment and reporting.
- `0.8.1`: Health-report path hotfix.
- `0.8.2`: Foundation-version/path hotfix.
- `0.8.3`: Pester UNC regression hotfix.
- `0.8.4`: Pester throw compatibility hotfix.
- `0.9.0`: GUI foundation.
- `0.9.1`: Pester version compatibility hotfix.
- `0.10.0`: GUI workspace/search/export.
- `0.11.0`: GUI directory details/membership.
- `0.12.0`: GUI directory reports/local DRA handoff.
- `0.13.0`: GUI endpoint inventory.
- `0.14.0`: GUI health assessment/reporting.
- `0.15.0`: Optional DRA PowerShell integration.
- `0.16.0`: Diagnostics/support and parked DRA.
- `0.17.0`: DRA group-move command-line foundation.
- `0.18.0`: Guarded GUI DRA group-move workflow.

The package is cumulative. Continue from 0.18.0 rather than applying old release ZIPs as patches. Older ZIPs are useful only for regression comparison and identifying when behavior changed.

## 15. Known issues, gaps, and risks

1. **0.18.0 runtime validation is pending.** Static checks do not prove PowerShell parsing, WPF event wiring, provider behavior, or DRA compatibility on Windows.
2. **DRA vendor compatibility is unproven in this environment.** Exact module names, versions, command parameter sets, returned object shapes, REST/host behavior, powers, and verification timing must be tested against the installed authorized DRA release.
3. **DRA enablement is intentionally parked.** Source availability is not approval to enable it. Keep all three shipped flags false unless an authorized release decision says otherwise.
4. **The test tree lacks substantive contract/integration suites.** Most coverage is foundation scripts and unit/regression tests; live AD, CIM/WSMan, Security log, WPF, and DRA behaviors require environment-specific validation.
5. **Remote behavior varies by access and endpoint configuration.** WinRM/WSMan, firewall, WMI/CIM classes, registry access, event-log permissions, PrintManagement, BitLocker providers, ConfigMgr, Tanium, endpoint-security products, and AD provider availability can alter results.
6. **Security-log access is token-dependent.** Expected behavior is bounded structured data when allowed or a structured `AccessDenied`/authorization result when denied.
7. **PowerShell pipeline scalar unrolling and strict mode have caused prior regressions.** Continue forcing arrays before `.Count` and result-limit operations when zero/one/many values are possible.
8. **Nullable Boolean and binary AD values have caused prior regressions.** Preserve explicit null handling and byte-array normalization for GUID/SID fields.
9. **Local output may contain operational or personal data.** Keep collection bounded, expose sensitive optional fields only by explicit choice, avoid unnecessary repetition, and require operator review before sharing exports or support bundles.
10. **Current source package is not an installer.** The launcher has installed-layout support, but release deployment/rollback/signing procedures are not completed in this source baseline.

## 16. Planned next release: 0.19.0 GUI Operation History

This is the concrete proposed next increment. It was planned after 0.18.0 but is not implemented in the current archive.

Objective: expose existing local persisted operation records in a read-only WPF workspace so operators can inspect prior operations without using the DRA-specific refresh controls or PowerShell commands.

Planned blocks 93-96:

- **Block 93 — Operations tab foundation:** add a WPF `Operations` tab; optional local operation-root field; Refresh/List button; bounded Tail field; function and status filters; operations DataGrid; selected-operation ID binding.
- **Block 94 — Operation detail:** read a selected `operation.json` through `Get-KNATOperation`; display status, function, counts, start/end/duration, report/checkpoint paths, and error information in the shared Table/JSON views.
- **Block 95 — Progress and result drill-down:** buttons for current progress, bounded progress history, and bounded result rows through `Get-KNATOperationProgress` and `Get-KNATOperationResult`. No provider or network calls.
- **Block 96 — Local export and regression coverage:** reuse `Export-KNATGuiResult` for selected local rows; add GUI control-presence/event-wiring tests, filter/tail validation tests, local-path rejection tests, and synthetic operation-directory fixtures.

0.19.0 design constraints:

- Read-only in the first increment. Do not add delete/purge or force-stop controls.
- Do not expose arbitrary provider paths. The optional root must resolve to an existing local file-system directory and must reject UNC, URI, provider-qualified, wildcard, and mapped-network paths.
- Default to `Get-KNATOperationRoot`/`<Documents>\KNAT\Operations` when no root is supplied.
- Use existing public operation readers; do not duplicate JSON parsing in the GUI.
- Keep list/history/result reads bounded. Proposed GUI Tail default 100 and maximum 1000 unless existing command validation requires a smaller value.
- Selection changes should populate the operation ID without executing any query until the operator presses a detail/progress/results action.
- Reuse shared Table, JSON, Session History, and local export behavior.
- DRA remains parked and its defaults remain unchanged in 0.19.0.
- No new public commands are expected for 0.19.0. If implementation demonstrates a missing reusable operation API, stop and review the public-interface change before adding it.

0.19.0 acceptance criteria:

1. Existing 0.18.0 self-tests and 134 Pester tests remain green.
2. New tests cover controls, event wiring, input bounds, local-path restrictions, zero/one/many operation rows, malformed/missing operation files, current progress, history tailing, and results tailing.
3. `-NoGuiShow -PassThru` succeeds on Windows PowerShell 5.1 and PowerShell 7.
4. Interactive GUI can list and inspect synthetic local operation records without AD, endpoint, or DRA activity.
5. Manifest version, both export lists, FileList, README, CHANGELOG, DEVELOPMENT notes, test expectations, package root name, and `foundation-file-inventory.json` are synchronized.
6. Final ZIP passes safe-path, uniqueness, CRC, exact inventory, and source-count checks.

## 17. Work after 0.19.0

These are sequenced follow-on tasks, not implemented commitments:

1. Build real contract fixtures for public result schemas and stored `operation.json`, `progress.json[l]`, `results.jsonl`, configuration, and DRA plan objects.
2. Add authorized Windows integration runs for local and remote CIM/WSMan providers, ActiveDirectory module provider, native LDAP fallback, event logs, GUI STA behavior, and local exporters.
3. Establish a DRA compatibility matrix containing vendor module name/version, PowerShell host, command names, parameter metadata, returned DN properties, required powers, endpoint mode, timeout behavior, and move-verification observations.
4. Define installed release layout and atomic version activation around `Application/Versions/<version>` and `Application/Current.json`, including rollback and integrity checks.
5. Decide whether code signing, publisher verification, package signing, and approved deployment packaging are required; implement only after requirements and certificate handling are supplied.
6. Define data-retention maintenance commands separately. Do not automatically purge data at startup until retention, records, and operator-confirmation behavior are reviewed.
7. Review accessibility, keyboard navigation, high-DPI behavior, long-row rendering, and large result-set responsiveness in the WPF interface.
8. After DRA compatibility testing, decide whether DRA should remain parked, be enabled only by site configuration, or be distributed as a separate optional extension. Do not make this decision in code alone.

## 18. Development and packaging procedure

For each release:

1. Start from the latest cumulative source tree.
2. Make the smallest complete change; preserve all behavior outside the requested increment.
3. Keep Windows PowerShell 5.1 syntax compatibility. Do not use syntax unavailable in 5.1 unless isolated behind a version check and tested in both editions.
4. Maintain strict-mode safety: initialize variables, handle zero/one/many pipeline outputs explicitly, and use specific exception handling.
5. Update production source and add focused regression tests. Include one normal case and relevant edge/failure cases.
6. Update `README.md`, `CHANGELOG.md`, and `Documentation/DEVELOPMENT.md`; update feature-specific docs/examples when affected.
7. Increment `ModuleVersion` and any displayed/application version values found by repository search.
8. Keep `KNAT.psm1` public list and `KNAT.psd1` `FunctionsToExport` identical. Add no public export accidentally.
9. Regenerate manifest `FileList` from exact files below `Source/KNAT`, relative to the module root, excluding nothing that ships.
10. Regenerate `foundation-file-inventory.json` last. Record relative path, lowercase SHA-256, and byte size for every package file except the inventory itself.
11. Run Windows self-tests and Pester. Run `-NoGuiShow`, then interactive smoke tests for affected tabs/providers.
12. Package one top-level versioned directory in a ZIP. Reject absolute paths, `..`, duplicate member paths, symlinks/reparse-point surprises, and unexpected files.
13. Reopen the exact ZIP, run CRC, compare members to the intended tree, recompute inventory validation and SHA-256, and record all counts.
14. Clearly separate tests actually run from static inspection and user-reported results.

Suggested package name for the planned increment: `KNAT-Source-0.19.0-GuiOperationHistory.zip`.

## 19. Release checklist

- [ ] Confirm the requested scope and whether any state-changing behavior is authorized.
- [ ] Confirm source starts from 0.18.0 or a later formally accepted cumulative baseline.
- [ ] Search for stale version literals and expected test counts.
- [ ] Validate defaults and schema changes.
- [ ] Validate public exports and manifest FileList.
- [ ] Run all self-tests in Windows PowerShell 5.1.
- [ ] Run all self-tests in approved PowerShell 7.
- [ ] Run Pester and record version and totals.
- [ ] Run GUI `-NoGuiShow` in both hosts.
- [ ] Run interactive smoke tests for changed tabs.
- [ ] If provider code changed, test on authorized representative systems.
- [ ] If DRA code changed, test with the exact authorized vendor extension and keep shipped gates false unless separately approved.
- [ ] Regenerate inventory and package ZIP.
- [ ] Reopen and verify exact deliverable bytes; record SHA-256.
- [ ] Preserve organizational review for security, records, privacy, release, and deployment decisions.

## 20. Full source-file inventory by component

The authoritative hashes and byte sizes are in `foundation-file-inventory.json`. The component filenames below are included so a receiving developer can identify implementation boundaries without relying on unstated repository knowledge.

### Private/Application

- `Source/KNAT/Private/Application/New-KNATApplicationSession.ps1`

### Private/Capabilities

- `Source/KNAT/Private/Capabilities/New-KNATCapabilityResult.ps1`
- `Source/KNAT/Private/Capabilities/New-KNATTargetCapability.ps1`
- `Source/KNAT/Private/Capabilities/Test-KNATDnsCapability.ps1`
- `Source/KNAT/Private/Capabilities/Test-KNATIcmpCapability.ps1`
- `Source/KNAT/Private/Capabilities/Test-KNATSmbCapability.ps1`
- `Source/KNAT/Private/Capabilities/Test-KNATTcpPort.ps1`
- `Source/KNAT/Private/Capabilities/Test-KNATWSManCapability.ps1`

### Private/Configuration

- `Source/KNAT/Private/Configuration/ConvertTo-KNATDictionary.ps1`
- `Source/KNAT/Private/Configuration/Import-KNATConfiguration.ps1`
- `Source/KNAT/Private/Configuration/Merge-KNATConfigurationData.ps1`
- `Source/KNAT/Private/Configuration/Read-KNATJsonFile.ps1`
- `Source/KNAT/Private/Configuration/Test-KNATConfigurationData.ps1`
- `Source/KNAT/Private/Configuration/Write-KNATJsonFile.ps1`

### Private/DRA

- `Source/KNAT/Private/DRA/Get-KNATDRACommand.ps1`
- `Source/KNAT/Private/DRA/Get-KNATDRACommandName.ps1`
- `Source/KNAT/Private/DRA/Get-KNATDRAModuleState.ps1`
- `Source/KNAT/Private/DRA/Get-KNATDRAObjectDistinguishedName.ps1`
- `Source/KNAT/Private/DRA/Get-KNATDnsDomainFromDistinguishedName.ps1`
- `Source/KNAT/Private/DRA/Invoke-KNATDRAGroupMoveCommand.ps1`
- `Source/KNAT/Private/DRA/Invoke-KNATDRARead.ps1`
- `Source/KNAT/Private/DRA/New-KNATDRARequestRecord.ps1`
- `Source/KNAT/Private/DRA/Split-KNATDistinguishedName.ps1`
- `Source/KNAT/Private/DRA/Start-KNATDRAInstaller.ps1`
- `Source/KNAT/Private/DRA/Wait-KNATDRAGroupMoveVerification.ps1`

### Private/Directory

- `Source/KNAT/Private/Directory/Compare-KNATADMembershipCollection.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADAccountReportRecord.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADAdministrativeAccountResult.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADComputerSearchResult.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADDateTime.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADDisplayValue.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADGroupMemberRecord.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADGroupSearchResult.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADGuid.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADMembershipRecord.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADObjectDetail.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADOrganizationalMailboxResult.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADOrganizationalUnitResult.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADSIdString.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADUserSearchResult.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATADsPathDistinguishedName.ps1`
- `Source/KNAT/Private/Directory/ConvertTo-KNATLdapAssertion.ps1`
- `Source/KNAT/Private/Directory/Escape-KNATLdapFilterValue.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADAccountState.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADAttributeValues.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADDetailPropertySet.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADDomainProfile.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADFirstAttribute.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADGroupMembershipInternal.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADGroupType.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADObjectDetailInternal.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADObjectRow.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADPrimaryGroupSid.ps1`
- `Source/KNAT/Private/Directory/Get-KNATADProviderState.ps1`
- `Source/KNAT/Private/Directory/Invoke-KNATADModuleSearch.ps1`
- `Source/KNAT/Private/Directory/Invoke-KNATADSearch.ps1`
- `Source/KNAT/Private/Directory/Invoke-KNATNativeLdapSearch.ps1`
- `Source/KNAT/Private/Directory/New-KNATADAccountReportFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADAdministrativeAccountFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADComputerFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADGroupFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADGroupMemberFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADIdentityFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADMembershipFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADOrganizationalMailboxFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADOrganizationalUnitFilter.ps1`
- `Source/KNAT/Private/Directory/New-KNATADUserFilter.ps1`
- `Source/KNAT/Private/Directory/Resolve-KNATADGroupDistinguishedNames.ps1`
- `Source/KNAT/Private/Directory/Resolve-KNATADGroupSecurityIdentifier.ps1`
- `Source/KNAT/Private/Directory/Select-KNATADProvider.ps1`

### Private/Execution

- `Source/KNAT/Private/Execution/ConvertFrom-KNATProgressRecord.ps1`
- `Source/KNAT/Private/Execution/ConvertFrom-KNATTargetResultStorageRecord.ps1`
- `Source/KNAT/Private/Execution/ConvertTo-KNATTargetResultStorageRecord.ps1`
- `Source/KNAT/Private/Execution/Get-KNATCancellationRequestPath.ps1`
- `Source/KNAT/Private/Execution/Get-KNATRetryDecision.ps1`
- `Source/KNAT/Private/Execution/Invoke-KNATExecutionPlan.ps1`
- `Source/KNAT/Private/Execution/New-KNATExecutionPlan.ps1`
- `Source/KNAT/Private/Execution/New-KNATProgressEvent.ps1`
- `Source/KNAT/Private/Execution/Read-KNATExecutionCheckpoint.ps1`
- `Source/KNAT/Private/Execution/Save-KNATExecutionCheckpoint.ps1`
- `Source/KNAT/Private/Execution/Save-KNATProgressEvent.ps1`
- `Source/KNAT/Private/Execution/Save-KNATTargetResult.ps1`
- `Source/KNAT/Private/Execution/Test-KNATCancellationRequested.ps1`

### Private/Health

- `Source/KNAT/Private/Health/ConvertTo-KNATHealthReportRow.ps1`
- `Source/KNAT/Private/Health/Get-KNATConfigMgrClientHealthTarget.ps1`
- `Source/KNAT/Private/Health/Get-KNATEndpointHealthTarget.ps1`
- `Source/KNAT/Private/Health/Get-KNATEndpointSecurityHealthTarget.ps1`
- `Source/KNAT/Private/Health/Get-KNATHealthAssessmentTarget.ps1`
- `Source/KNAT/Private/Health/Get-KNATTaniumClientHealthTarget.ps1`
- `Source/KNAT/Private/Health/Get-KNATWindowsBaselineTarget.ps1`
- `Source/KNAT/Private/Health/Get-KNATWindowsUpdateStatusTarget.ps1`
- `Source/KNAT/Private/Health/New-KNATConfigMgrClientHealthData.ps1`
- `Source/KNAT/Private/Health/New-KNATEndpointHealthData.ps1`
- `Source/KNAT/Private/Health/New-KNATEndpointSecurityHealthData.ps1`
- `Source/KNAT/Private/Health/New-KNATHealthAssessmentData.ps1`
- `Source/KNAT/Private/Health/New-KNATTaniumClientHealthData.ps1`
- `Source/KNAT/Private/Health/New-KNATWindowsBaselineData.ps1`
- `Source/KNAT/Private/Health/New-KNATWindowsUpdateStatusData.ps1`
- `Source/KNAT/Private/Health/Resolve-KNATLocalHealthReportPath.ps1`

### Private/Identity

- `Source/KNAT/Private/Identity/Get-KNATInteractiveIdentity.ps1`

### Private/Inventory

- `Source/KNAT/Private/Inventory/ConvertFrom-KNATEventXmlData.ps1`
- `Source/KNAT/Private/Inventory/ConvertTo-KNATDateTime.ps1`
- `Source/KNAT/Private/Inventory/ConvertTo-KNATLogonEventRecord.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATBitLockerStatusTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATCimRegistryMultiStringValue.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATCimRegistryValue.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATComputerSummaryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATEventDataValue.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATEventInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATHardwareInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATInstalledSoftwareTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATLogonEventTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATNetworkConnectionInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATNetworkInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATObjectPropertyValue.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATOperatingSystemInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATPendingRestartTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATPrintJobInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATPrinterInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATProcessInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATRemoteRegistryValue.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATServiceInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATSessionInventoryTarget.ps1`
- `Source/KNAT/Private/Inventory/Get-KNATWindowsUpdateEventTarget.ps1`
- `Source/KNAT/Private/Inventory/Initialize-KNATWtsApi.ps1`
- `Source/KNAT/Private/Inventory/Invoke-KNATCimQuery.ps1`
- `Source/KNAT/Private/Inventory/Invoke-KNATCimRegistryMethod.ps1`
- `Source/KNAT/Private/Inventory/Invoke-KNATInventoryOperation.ps1`
- `Source/KNAT/Private/Inventory/New-KNATCimQueryContext.ps1`
- `Source/KNAT/Private/Inventory/New-KNATInventoryProviderResult.ps1`
- `Source/KNAT/Private/Inventory/Remove-KNATCimQueryContext.ps1`
- `Source/KNAT/Private/Inventory/Test-KNATCimRegistryKey.ps1`

### Private/Logging

- `Source/KNAT/Private/Logging/Get-KNATLogPath.ps1`
- `Source/KNAT/Private/Logging/New-KNATLogEvent.ps1`
- `Source/KNAT/Private/Logging/Protect-KNATLogData.ps1`
- `Source/KNAT/Private/Logging/Test-KNATSensitiveLogName.ps1`
- `Source/KNAT/Private/Logging/Write-KNATJsonLine.ps1`
- `Source/KNAT/Private/Logging/Write-KNATLogEvent.ps1`

### Private/Operations

- `Source/KNAT/Private/Operations/ConvertFrom-KNATOperationStorageRecord.ps1`
- `Source/KNAT/Private/Operations/ConvertTo-KNATOperationStorageRecord.ps1`
- `Source/KNAT/Private/Operations/Get-KNATOperationRoot.ps1`
- `Source/KNAT/Private/Operations/Read-KNATOperationRecord.ps1`
- `Source/KNAT/Private/Operations/Save-KNATOperationRecord.ps1`

### Private/Paths

- `Source/KNAT/Private/Paths/Get-KNATApplicationRoot.ps1`
- `Source/KNAT/Private/Paths/Get-KNATDataRoot.ps1`
- `Source/KNAT/Private/Paths/Get-KNATTemporaryRoot.ps1`

### Private/Results

- `Source/KNAT/Private/Results/New-KNATErrorRecord.ps1`
- `Source/KNAT/Private/Results/New-KNATOperation.ps1`
- `Source/KNAT/Private/Results/New-KNATTargetResult.ps1`

### Private/Support

- `Source/KNAT/Private/Support/Get-KNATFileSha256.ps1`
- `Source/KNAT/Private/Support/Get-KNATModuleIntegrity.ps1`
- `Source/KNAT/Private/Support/Resolve-KNATLocalSupportBundlePath.ps1`

### Private/Targets

- `Source/KNAT/Private/Targets/ConvertTo-KNATTarget.ps1`
- `Source/KNAT/Private/Targets/Get-KNATTargetInput.ps1`
- `Source/KNAT/Private/Targets/Resolve-KNATTargetCollection.ps1`

### Private/UI

- `Source/KNAT/Private/UI/ConvertFrom-KNATGuiDRAParameters.ps1`
- `Source/KNAT/Private/UI/ConvertTo-KNATGuiDRAGroupMovePlanRow.ps1`
- `Source/KNAT/Private/UI/ConvertTo-KNATGuiResultCollection.ps1`
- `Source/KNAT/Private/UI/Export-KNATGuiResult.ps1`
- `Source/KNAT/Private/UI/Get-KNATGuiAvailability.ps1`
- `Source/KNAT/Private/UI/Get-KNATGuiDRAGroupMoveConfirmationText.ps1`
- `Source/KNAT/Private/UI/Get-KNATGuiResultNotice.ps1`
- `Source/KNAT/Private/UI/Resolve-KNATLocalGuiExportPath.ps1`
- `Source/KNAT/Private/UI/Show-KNATMainWindow.ps1`
- `Source/KNAT/Private/UI/Show-KNATMainWindowCore.ps1`
- `Source/KNAT/Private/UI/Test-KNATGuiDRAGroupMoveConfirmation.ps1`

### Public/Application

- `Source/KNAT/Public/Application/Get-KNATRuntime.ps1` — `Get-KNATRuntime`
- `Source/KNAT/Public/Application/Get-KNATVersion.ps1` — `Get-KNATVersion`
- `Source/KNAT/Public/Application/Start-KNAT.ps1` — `Start-KNAT`

### Public/Configuration

- `Source/KNAT/Public/Configuration/Get-KNATConfiguration.ps1` — `Get-KNATConfiguration`
- `Source/KNAT/Public/Configuration/Test-KNATConfiguration.ps1` — `Test-KNATConfiguration`

### Public/DRA

- `Source/KNAT/Public/DRA/Get-KNATDRAObject.ps1` — `Get-KNATDRAObject`
- `Source/KNAT/Public/DRA/Get-KNATDRAProvider.ps1` — `Get-KNATDRAProvider`
- `Source/KNAT/Public/DRA/Import-KNATDRAGroupMovePlan.ps1` — `Import-KNATDRAGroupMovePlan`
- `Source/KNAT/Public/DRA/Invoke-KNATDRAGroupMove.ps1` — `Invoke-KNATDRAGroupMove`
- `Source/KNAT/Public/DRA/New-KNATDRARequest.ps1` — `New-KNATDRARequest`
- `Source/KNAT/Public/DRA/Test-KNATDRAGroupMovePlan.ps1` — `Test-KNATDRAGroupMovePlan`

### Public/Directory

- `Source/KNAT/Public/Directory/Compare-KNATADGroupMembership.ps1` — `Compare-KNATADGroupMembership`
- `Source/KNAT/Public/Directory/Find-KNATADAdministrativeAccount.ps1` — `Find-KNATADAdministrativeAccount`
- `Source/KNAT/Public/Directory/Find-KNATADComputer.ps1` — `Find-KNATADComputer`
- `Source/KNAT/Public/Directory/Find-KNATADGroup.ps1` — `Find-KNATADGroup`
- `Source/KNAT/Public/Directory/Find-KNATADOrganizationalMailbox.ps1` — `Find-KNATADOrganizationalMailbox`
- `Source/KNAT/Public/Directory/Find-KNATADUser.ps1` — `Find-KNATADUser`
- `Source/KNAT/Public/Directory/Get-KNATADAccountReport.ps1` — `Get-KNATADAccountReport`
- `Source/KNAT/Public/Directory/Get-KNATADComputerDetail.ps1` — `Get-KNATADComputerDetail`
- `Source/KNAT/Public/Directory/Get-KNATADGroupDetail.ps1` — `Get-KNATADGroupDetail`
- `Source/KNAT/Public/Directory/Get-KNATADGroupMember.ps1` — `Get-KNATADGroupMember`
- `Source/KNAT/Public/Directory/Get-KNATADGroupMembership.ps1` — `Get-KNATADGroupMembership`
- `Source/KNAT/Public/Directory/Get-KNATADOrganizationalUnit.ps1` — `Get-KNATADOrganizationalUnit`
- `Source/KNAT/Public/Directory/Get-KNATADProvider.ps1` — `Get-KNATADProvider`
- `Source/KNAT/Public/Directory/Get-KNATADUserDetail.ps1` — `Get-KNATADUserDetail`

### Public/Health

- `Source/KNAT/Public/Health/Export-KNATHealthReport.ps1` — `Export-KNATHealthReport`
- `Source/KNAT/Public/Health/Get-KNATConfigMgrClientHealth.ps1` — `Get-KNATConfigMgrClientHealth`
- `Source/KNAT/Public/Health/Get-KNATEndpointHealth.ps1` — `Get-KNATEndpointHealth`
- `Source/KNAT/Public/Health/Get-KNATEndpointSecurityHealth.ps1` — `Get-KNATEndpointSecurityHealth`
- `Source/KNAT/Public/Health/Get-KNATHealthAssessment.ps1` — `Get-KNATHealthAssessment`
- `Source/KNAT/Public/Health/Get-KNATTaniumClientHealth.ps1` — `Get-KNATTaniumClientHealth`
- `Source/KNAT/Public/Health/Get-KNATWindowsBaseline.ps1` — `Get-KNATWindowsBaseline`
- `Source/KNAT/Public/Health/Get-KNATWindowsUpdateStatus.ps1` — `Get-KNATWindowsUpdateStatus`

### Public/Identity

- `Source/KNAT/Public/Identity/Get-KNATIdentityContext.ps1` — `Get-KNATIdentityContext`

### Public/Inventory

- `Source/KNAT/Public/Inventory/Get-KNATBitLockerStatus.ps1` — `Get-KNATBitLockerStatus`
- `Source/KNAT/Public/Inventory/Get-KNATComputerSummary.ps1` — `Get-KNATComputerSummary`
- `Source/KNAT/Public/Inventory/Get-KNATEvent.ps1` — `Get-KNATEvent`
- `Source/KNAT/Public/Inventory/Get-KNATHardwareInventory.ps1` — `Get-KNATHardwareInventory`
- `Source/KNAT/Public/Inventory/Get-KNATInstalledSoftware.ps1` — `Get-KNATInstalledSoftware`
- `Source/KNAT/Public/Inventory/Get-KNATLogonEvent.ps1` — `Get-KNATLogonEvent`
- `Source/KNAT/Public/Inventory/Get-KNATNetworkConnection.ps1` — `Get-KNATNetworkConnection`
- `Source/KNAT/Public/Inventory/Get-KNATNetworkInventory.ps1` — `Get-KNATNetworkInventory`
- `Source/KNAT/Public/Inventory/Get-KNATOperatingSystemInventory.ps1` — `Get-KNATOperatingSystemInventory`
- `Source/KNAT/Public/Inventory/Get-KNATPrintJob.ps1` — `Get-KNATPrintJob`
- `Source/KNAT/Public/Inventory/Get-KNATPrinter.ps1` — `Get-KNATPrinter`
- `Source/KNAT/Public/Inventory/Get-KNATProcess.ps1` — `Get-KNATProcess`
- `Source/KNAT/Public/Inventory/Get-KNATService.ps1` — `Get-KNATService`
- `Source/KNAT/Public/Inventory/Get-KNATSession.ps1` — `Get-KNATSession`
- `Source/KNAT/Public/Inventory/Get-KNATWindowsUpdateEvent.ps1` — `Get-KNATWindowsUpdateEvent`
- `Source/KNAT/Public/Inventory/Test-KNATPendingRestart.ps1` — `Test-KNATPendingRestart`

### Public/Logging

- `Source/KNAT/Public/Logging/Get-KNATLog.ps1` — `Get-KNATLog`

### Public/Operations

- `Source/KNAT/Public/Operations/Get-KNATOperation.ps1` — `Get-KNATOperation`
- `Source/KNAT/Public/Operations/Get-KNATOperationProgress.ps1` — `Get-KNATOperationProgress`
- `Source/KNAT/Public/Operations/Get-KNATOperationResult.ps1` — `Get-KNATOperationResult`
- `Source/KNAT/Public/Operations/Stop-KNATOperation.ps1` — `Stop-KNATOperation`

### Public/Support

- `Source/KNAT/Public/Support/Export-KNATSupportBundle.ps1` — `Export-KNATSupportBundle`
- `Source/KNAT/Public/Support/Get-KNATDiagnosticSnapshot.ps1` — `Get-KNATDiagnosticSnapshot`

### Public/Targets

- `Source/KNAT/Public/Targets/Import-KNATTarget.ps1` — `Import-KNATTarget`
- `Source/KNAT/Public/Targets/Resolve-KNATTarget.ps1` — `Resolve-KNATTarget`
- `Source/KNAT/Public/Targets/Test-KNATTarget.ps1` — `Test-KNATTarget`

## 21. Handoff decisions requiring a human owner

- Who accepts 0.18.0 after Windows runtime validation.
- Which PowerShell 7 release is actually approved if configured `7.7` is unavailable or not an approved production version.
- Which Windows 24H2/25H2 editions and management configurations are in the supported test matrix.
- Whether DRA integration is authorized for test only, site-configured production use, or continued parking.
- Exact DRA extension version/module identity, REST/host endpoints, ports, certificate requirements, powers, timeout, and return-object contract.
- Whether ticket and reason must become global command-line requirements (`Safety.requireTicket`/`requireReason`) rather than GUI-only requirements for group moves.
- Records retention, export review, support-bundle handling, code-signing, deployment, rollback, and release-approval owners.
- Whether the proposed 0.19.0 Operation History workspace is accepted as the next increment or replaced by a different priority.

End of handoff.
