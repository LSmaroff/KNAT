## Version 0.21.0 GUI look and UI rules

- Read `Documentation\UI-DESIGN-GUIDE.md` before changing `MainWindow.xaml` or the UI parts of `Show-KNATMainWindowCore.ps1`. It lists the theme tokens, component states, the High Contrast map, the motion and scaling rules, the controller's UI helpers, and how to verify a change.
- Colors, radii, fonts, and icons are resources at the top of `MainWindow.xaml`. Controls read colors with `{DynamicResource ...}` so the High Contrast block in `Show-KNATMainWindowCore` can swap them at launch. A new brush key must also be added to that block's map, or it keeps its dark color in a contrast theme.
- UI helpers (`$showToast`, `$openPalette`, `$openShortcutSheet`, `$fillRecentMenu`, `$copyToClipboard`, and the others listed in the guide) only read and change WPF state. The command list starts an action only by raising an enabled button's Click event, and it lists only the read-only buttons named in `$paletteActions`.
- WPF rules learned in this release: a storyboard cannot animate a transform written inside a `ControlTemplate`, so animated transforms come from a Style setter; values stored in a resource dictionary from PowerShell must be created with `[Type]::new()` (a `New-Object` value arrives wrapped and `DynamicResource` readers fail); a `CornerRadius` larger than half a control's height draws an ellipse, so pills use exactly half their height; and a `TextBox` template must not bind the `PART_ContentHost` margin to `Padding`, because WPF already applies it.

## Version 0.20.0 GUI threading and layout

- The window still runs in its own STA runspace. Actions run in a second, long-lived STA runspace created on first use by `New-KNATGuiActionWorker`; it imports `KNAT.psd1` once (about 0.7 seconds) and is closed when the window closes.
- Every handler follows three phases. **Prepare** runs on the UI thread, reads controls, and validates; it calls `$failInput <control> <message>` to mark a field and stop. **Work** runs in the worker. **OnComplete** (optional, `param($Outcome, $Context)`) runs on the UI thread before the controls are re-enabled.
- Work is sent as script text and re-created in the worker inside module scope, so it can call private helpers but cannot see variables from the window. Pass everything it needs with `-Variables` (copied by value). Never touch WPF objects, `$controls`, or `$state` from work code. `$ActionPayload` is a hashtable the work can fill for OnComplete.
- `Invoke-KNATGuiActionWork` normalizes results with `ConvertTo-KNATGuiResultCollection`, applies notices and the display limit, builds display rows and JSON, and returns a `KNAT.GuiActionOutcome`. Failures become an error row instead of an exception.
- A 150 ms `DispatcherTimer` polls for completion. Cancel calls `BeginStop`; if the action has not stopped five seconds later, the worker is abandoned (`CloseAsync`) and a new one is created for the next action. Cancellation stops PowerShell pipelines only; a blocked network call may finish in the background, and its result is discarded.
- Use `-NotCancellable` for anything that writes a file or submits work. Cancel and Esc are hidden for those actions and closing the window is refused until they finish.
- Only one action runs at a time. All action buttons, Export Results, and Clear Results are disabled while one runs.
- DRA group-move validation passes `-Context @{ Generation = ... }`. Changing the CSV path, ticket, or reason increments `DRAGroupMoveInputGeneration`, and an outcome from an older generation is ignored.
- The Table view binds to `ConvertTo-KNATGuiDisplayRow` output; `$state.LastResults` keeps the original objects for JSON and export.
- Tab content sits in a `ScrollViewer` whose child is bound to `ViewportWidth` with `MinWidth="700"`. Keep that pattern for new tabs so wide windows stretch and narrow windows scroll.
- `Tests\Unit\GuiResponsiveWorkspace.Tests.ps1` covers the display rows, the work envelope, a real worker (start, busy rejection, cancel within five seconds, reuse), markup, and controller guards. A real-window harness that drives the actual controls is kept outside the package (`dev-tools\gui-harness.ps1` in the development workspace).

## Version 0.19.0 GUI operation-history boundaries

- The Operations tab is read-only. It has no delete, purge, retention, stop, or cancellation control, and `Show-KNATMainWindowCore` does not reference `Stop-KNATOperation`.
- All operation data is read through `Get-KNATOperation`, `Get-KNATOperationProgress`, and `Get-KNATOperationResult`. The GUI helpers do not parse operation JSON themselves.
- The optional folder is resolved by `Resolve-KNATGuiOperationRoot`. Blank uses `Get-KNATOperationRoot` without creating it. A supplied folder must be an absolute path on a local drive that already exists; network, mapped-network, URI, provider-qualified, wildcard, relative, and drive-relative paths are rejected.
- Row limits are 1 through 1000 (default 100). Each reader asks for one extra row so the GUI can report truncation without reading more than the limit plus one. The underlying public readers still read each file in full, as they do from the command line.
- Selecting a row only fills in the operation ID. Every read starts from an explicit button.
- When the bulk list fails because one record is damaged, `Get-KNATGuiOperationList` reads each GUID-named folder through `Get-KNATOperation -OperationId` and returns an `Unreadable` row with the error for each folder it cannot read. Folders whose names are not operation IDs are reported, not read.
- Detail scans at most the latest 1000 unsuccessful target results (`-FailedTargetScanLimit`) and keeps the latest 10 rows that are failures (`-MaximumFailedTargets`). A row is a failure when it has an error record or its status names a failure, timeout, error, or unknown outcome (`Failed`, `TimedOut`, `VerificationFailed`, `SubmissionFailedOrUnknown`); `Cancelled`, `Skipped*`, `Declined`, and `WhatIf` rows without an error are not. The reader is asked for one extra row so the scan notice appears only when older unsuccessful rows exist. `FailedTargetTotal`, `FailedTargetSampleCount`, and the flat `FailedTargetSummary` sit next to the nested `FailedTargets` array, which the shared Table view cannot show. Truncation is reported against the larger of the error rows found and `FailedCount + TimedOutCount`.
- Stored error fields are read through `ConvertTo-KNATGuiTargetError`, which returns `$null` for a missing `Category`, `Code`, or `Summary` instead of failing under strict mode.
- Mapped-network detection goes through the private `Get-KNATGuiDriveType` helper so tests can simulate a network drive.
- Target-result rows rename `Data` to `ResultData` so the shared result normalizer does not expand collected inventory into many rows.
- Helper wrappers return `Items`, `Warnings`, and `Truncated` so the existing `ConvertTo-KNATGuiResultCollection` and `Get-KNATGuiResultNotice` handle display and notices without new view code.
- No public command, configuration key, or schema changed. DRA defaults are unchanged.

## Version 0.18.0 GUI DRA group-move boundaries

The GUI is a guarded adapter over the 0.17.0 public command workflow; it does not call `Move-DRAGroup` directly. The shipped DRA tab is disabled because `DRA.enabled` is false, while mutation also requires the independent `DRA.allowGroupMove` gate. Import and offline validation are local. Online validation is read-only. Actual execution requires a current online-ready plan, exact plan-specific typed confirmation, a final warning, and `Invoke-KNATDRAGroupMove -Confirm:$false` after the GUI has captured confirmation.

The GUI prevents repeat execution of the same in-memory plan, exposes `-WhatIf`, and refreshes only local KNAT operation records. It does not retry, parallelize, roll back, ignore certificate errors, accept alternate credentials, or bypass DRA powers. Runtime WPF and vendor integration still require authorized Windows testing.

## Version 0.17.0 DRA group-move boundaries

- Shipped `DRA.enabled`, `DRA.allowInstallPrompt`, and `DRA.allowGroupMove` remain false.
- Plan import and offline validation perform no DRA or Active Directory activity.
- Online validation is read-only and checks source groups, target OUs, and command metadata.
- Live moves require a separately enabled gate, online validation, and high-impact ShouldProcess approval.
- State-changing operations are sequential and never automatically retried.
- Verification polling may repeat read-only `Get-DRAGroup` queries but never resubmits a move.
- KNAT never supplies `IgnoreCertificateErrors` and does not implement automatic rollback.

# KNAT Development Notes

## Version 0.16.0 diagnostics and support boundaries

- Shipped `DRA.enabled` and `DRA.allowInstallPrompt` defaults are false. The WPF DRA tab is visible as parked but disabled, and startup skips DRA provider discovery.
- DRA source and public commands are retained for later controlled reactivation; this release adds no DRA capability.
- `Get-KNATDiagnosticSnapshot` performs local inspection only and records that no network, remote, or DRA discovery activity occurred.
- Module-integrity checks are bounded by the manifest FileList and reject paths outside the module root.
- `Export-KNATSupportBundle` accepts local ZIP destinations only. UNC, URI, provider-qualified, wildcard, and mapped-network paths are rejected.
- Effective configuration and bounded local application logs are opt-in. Existing sensitive-name protection is applied before those records are serialized.
- Support bundles require organizational handling and release review before external sharing.

## Version 0.15.0 DRA PowerShell integration boundaries

- DRA integration is optional and discovered by exported read-only `Get-DRA*` commands rather than a hard-coded vendor module name.
- `Get-KNATDRAProvider` performs local discovery; `-Import` may use Windows PowerShell compatibility when the runtime provides it.
- `Get-KNATDRAObject` supports user, computer, group, and organizational-unit reads and never passes `IgnoreCertificateErrors`, alternate credentials, or mutation commands.
- The GUI asks before opening a file selector for local authorized MSI or EXE media. It does not download software or perform an unattended installation.
- Installer paths must be absolute local paths; UNC paths, mapped network drives, and unsupported extensions are rejected.
- DRA powers and vendor-side policy remain authoritative. Automated tests use synthetic `Get-DRAUser` behavior and do not contact DRA.
- The existing JSON handoff remains local and explicitly `NotSubmitted`.

## Version 0.14.0 GUI health-assessment and reporting boundaries

Blocks 73 through 76 expose the existing read-only health providers and local report
service through a dedicated private WPF workspace.

- Each assessment accepts one operator-selected target and uses the current Windows identity.
- Endpoint and consolidated disk thresholds require a critical percentage lower than the warning percentage.
- Windows Update and consolidated recent-hot-fix evidence is bounded from 1 through 100 records.
- Tanium and endpoint-security management server names remain omitted unless explicitly selected.
- Health report creation requires a successful assessment in the current GUI session and an explicit local path.
- CSV reporting omits management-server names. JSON retains nested evidence subject to the selected opt-in values.
- Existing report-path enforcement rejects network, URI, provider-qualified, wildcard, and mapped-network paths.
- No health action initiates a scan, policy cycle, client action, repair, installation, restart, remediation, or compliance determination.
- Automated tests use XAML/source assertions and existing synthetic health/report coverage; live remote collection remains operational validation.

## Version 0.12.0 GUI directory-report and DRA boundaries

Blocks 65 through 68 continue the private WPF layer by exposing existing bounded
organizational-unit, account-report, administrative-account, organizational-mailbox,
and local DRA handoff commands.

- Every directory report uses the effective startup configuration and a result limit from 25 through 500.
- Stale reports use replicated `lastLogonTimestamp`; the interface does not describe the value as authoritative last-logon data.
- The GUI DRA request-type list comes from effective `DRA.requestTypes` configuration.
- DRA parameters must be one JSON object and pass the existing sensitive-name, credential, nesting, count, type, and size checks.
- A Yes/No confirmation precedes local handoff creation.
- Created artifacts retain `SubmissionState = NotSubmitted`, and that state is surfaced in status and session history.
- The GUI does not connect to DRA, submit requests, use alternate credentials, or modify Active Directory.
- DRA output remains restricted to an absolute local drive path by `New-KNATDRARequest`.
- Automated tests use synthetic records and parser inputs; they contact neither a domain controller nor a DRA service.

## Version 0.11.0 GUI directory-tool boundaries

Blocks 61 through 64 continue the private WPF layer. Nested directory response objects
are expanded only for presentation so the table, JSON view, history count, and export
operate on individual records. Standalone detail records remain intact, and response-level
truncation, completeness, and provider warnings remain visible in status and history.

- Detail lookup uses only `Get-KNATADUserDetail`, `Get-KNATADComputerDetail`, or `Get-KNATADGroupDetail`.
- Membership lookup uses only `Get-KNATADGroupMembership` or `Get-KNATADGroupMember`.
- Membership comparison uses only `Compare-KNATADGroupMembership` and is limited to users or computers.
- Result limits remain operator-selected and bounded from 25 through 500.
- The effective configuration loaded at application startup is passed to every directory action.
- No Active Directory create, set, enable, disable, add-member, remove-member, delete, credential, or alternate-identity operation is exposed.
- Automated tests use synthetic response containers and do not contact a domain controller.

## Current validation batch

Version 0.9.1 is a corrective release for the health Pester suite's imported-module
version guard. The suite now derives the expected version from the module manifest
instead of retaining the prior 0.8.4 literal. Production behavior is unchanged.

Version 0.9.0 begins Implementation Phase 7 with Blocks 53 through 56. It adds
explicit GUI availability validation, a declarative WPF main window, an STA-hosted
window controller compatible with Windows PowerShell 5.1 and PowerShell 7 callers,
and launcher integration. The first interface exposes only the existing read-only
computer-summary and consolidated-health commands for one operator-selected target.

## Boundaries

- Module import performs no remote activity and writes no logs by itself.
- The stable launcher imports the exact resolved KNAT manifest.
- Start-KNAT writes lifecycle events only when explicitly invoked.
- Auto mode currently selects the command-line foundation.
- GUI mode validates and loads the WPF shell only when explicitly selected.
- Operation history is local and uses one authoritative operation.json per operation.
- history.jsonl is an index and can be rebuilt later from operation directories.
- No credentials, alternate authentication, execution-policy changes, or unblocking are used.

## Compatibility

The source targets Windows PowerShell 5.1 and PowerShell 7. Source files use ASCII
characters and CRLF line endings. The isolated build environment cannot execute
PowerShell, so the included self-test must be run on an authorized Windows workstation.


## Phase 2 foundation batch

Blocks 9 through 12 add identity context integrated into application startup, target ingestion, operation-specific
capability probes, execution planning, and checkpoint persistence. The identity
provider permits direct elevated sessions only when the configured administrative
account suffix matches. Verified association cannot be disabled through user configuration, but does not infer the
relationship between a standard user and an alternate adw account. ProbeLevel None
performs validation only. Full and Required probes are read-only but may contact DNS,
ICMP, WSMan, or the administrative SMB share when explicitly requested.

The execution-plan block creates deterministic bounded batches but does not yet run
arbitrary work in parallel. A later execution-engine block will add worker scheduling,
cancellation, retries, and progress events against the plan contract.


## Blocks 13-16 execution runtime

The internal executor uses a bounded local runspace pool and accepts worker scripts
only from KNAT provider code. Public commands do not expose arbitrary scriptblock
execution. Cancellation is cooperative: it stops new scheduling, while work already
submitted is allowed to finish unless a later provider defines a safe stop method.

Retry decisions require an explicit retryable signal. Submitted state-changing work
is never automatically retried. Progress and per-target results are stored beneath
the authoritative operation directory. Sensitive result property names are redacted
before JSON Lines persistence.

Optional unit tests now target the installed Pester 3.4.0 assertion syntax. The
no-dependency self-tests remain the primary compatibility checks.


## 0.2.5 corrective release

`Write-KNATJsonFile` now supplies a same-directory backup path to
`System.IO.File.Replace` when replacing an existing file. This preserves the
atomic replacement model and avoids the empty-path failure observed under the
operational PowerShell 7 runtime. Optional tests are written for the installed
Pester 3.4.0 assertion behavior.

## 0.3.0 core inventory batch

Blocks 17 through 20 add a read-only CIM provider, operating-system and hardware
inventory, and a quick summary. The local self-test uses only the current workstation.
Remote inventory uses CIM over WSMan with the current token and no credential prompt.


## 0.3.1 operating-system inventory correction

The Win32_OperatingSystem CIM class exposes the registered company value as `Organization`. KNAT maps that valid source property into the public `RegisteredOrganization` field. Requesting `RegisteredOrganization` directly from Get-CimInstance caused the entire mandatory operating-system query to fail in 0.3.0.


## 0.3.2 corrective release

The cumulative execution-runtime test now reads `ModuleVersion` from the loaded
release manifest. This prevents a valid later release from failing because a
standalone regression script retained an older literal version number.


## Blocks 21 through 24

The extended inventory batch adds network, session, restart-evidence, and installed
software collectors. Local tests use the current workstation only. Remote network,
session, restart, and software inventory remain operational-validation items.


## Blocks 25 through 28

Version 0.4.0 adds operational read-only inventory for processes, services, printers,
print jobs, and BitLocker status. Command-line process data is opt-in. BitLocker
status deliberately excludes recovery passwords, key material, and protector IDs.
Printer providers prefer PrintManagement and fall back to CIM where necessary.


## Blocks 29 through 32

Network endpoint inventory uses Get-NetTCPConnection and Get-NetUDPEndpoint when
available, with StandardCimv2 fallback. Process owners are opt-in and reverse DNS
is not performed. Event inventory uses Get-WinEvent FilterHashtable criteria with
an explicit MaxEvents bound. Logon and Windows Update commands are typed presets
over the generic event provider. No event command modifies audit policy or logs.


## 0.4.5 Security-log testing

Live Security-log access is environment dependent. Tests preflight access with the
current token. If access is available, KNAT must return bounded structured logon data.
If access is denied, KNAT must return `Status = AccessDenied` with an Authorization
error. A synthetic event independently verifies event-data extraction and logon-record
conversion in every environment.


## Blocks 33 through 36

The directory layer uses configured domain profiles and the current Windows security
context. Raw LDAP filters are not accepted by public commands. User input is escaped,
queries are bounded, and both the ActiveDirectory module and native DirectoryServices
providers are read-only. Live directory testing remains operational validation.


## 0.5.1 corrective release

PowerShell unrolls pipeline output when only one object is emitted. Under strict
mode, a scalar string does not expose the Count property expected by the original
filter builders. Filter criteria and provider rows are now explicitly captured as
arrays before Count or result-limit logic is used.


## 0.5.2 corrective release

The directory Boolean filters distinguish an omitted nullable parameter from an
explicit true or false value. After the null check, the bound value is converted
with `[bool]` because PowerShell may box it as `System.Boolean` rather than expose
a `Nullable[bool].Value` property under strict mode.


## 0.5.3 corrective release

Directory binary values are kept as single objects. `objectGUID` extraction accepts
direct byte arrays, nested byte arrays, and validated flattened 16-byte sequences.


## Blocks 37 through 40

Directory detail properties are selected from bounded profiles or explicitly named
attributes. Membership supports direct, nested, and primary group records. Group
member enumeration uses directory searches rather than modifying groups. Comparison
records are keyed by distinguished name. Live directory behavior remains an
operational validation item.


## Blocks 41 through 44

Version 0.6.0 adds organizational-unit discovery, disabled and stale account
reports, administrative-account and organizational-mailbox discovery, and local
DRA handoff artifacts. Directory functions accept structured criteria only and
remain bounded by the configured maximum result limit. Stale activity is based on
replicated `lastLogonTimestamp`, not a per-domain-controller authoritative query.
DRA artifacts are local JSON files with `SubmissionState = NotSubmitted`; KNAT does
not connect to DRA or modify Active Directory. Sensitive parameter names and
credential objects are rejected before the artifact is written.


## Blocks 45 through 48 boundaries

- Endpoint health is triage based on available disk and restart evidence; it is not compliance certification.
- ConfigMgr collection does not invoke policy, evaluation, repair, or installation methods.
- Tanium server names are omitted unless IncludeServerNames is selected.
- Windows Update collection does not initiate a scan, install updates, or evaluate applicability/compliance.
- All commands use the existing bounded target execution and CIM over WSMan paths.


## Blocks 49 through 52 boundaries

- Endpoint-security collection reads the masvc service and selected Trellix or McAfee registry evidence only.
- Endpoint-security management server names remain omitted unless explicitly selected.
- Windows baseline collection reports operating-system, hardware, and OEMInformation evidence; it does not certify an approved baseline.
- Consolidated assessments call existing bounded collectors and preserve partial evidence when a component is unavailable.
- Health reporting writes only local CSV or JSON files. CSV omits management-server names; network and URI output paths are rejected.
- No command invokes policy, update, scan, repair, install, restart, remediation, or compliance-evaluation actions.

## Blocks 53 through 56 boundaries

- GUI startup validates Windows, FullLanguage mode, WPF assemblies, and well-formed XAML before opening a window.
- The window is hosted in a dedicated STA runspace; no endpoint query starts during import or window creation.
- The initial interface invokes only existing read-only computer-summary and health-assessment commands.
- The initial interface accepts one target per action and retains the underlying command timeouts and result contracts.
- Tanium and endpoint-security management server names remain omitted unless selected for that health query.
- No restart, shutdown, repair, installation, remediation, profile deletion, credential, or directory-change action is exposed.
- `-NoGuiShow` validates readiness without displaying a window for automated testing and noninteractive consoles.


## 0.8.1 health-report path hotfix

The report-path resolver now uses an explicit ordinal UNC prefix check before path
normalization, repeats the UNC check after normalization, and rejects mapped network
drives through `System.IO.DriveInfo`. URI and provider-qualified paths remain
rejected. CSV conversion uses `NoTypeInformation` only on Windows PowerShell 5.1.

Windows validation:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected validation for 0.8.1: 124 foundation PASS messages, 12 execution-runtime PASS
messages (136 total), and its then-current Pester suite.

## Version 0.10.0 GUI workspace boundaries

Blocks 57 through 60 expand the private WPF layer. The GUI may invoke only existing
read-only endpoint and directory commands. The GUI result-export helpers remain private,
write only JSON or CSV to validated local file-system paths, and reject network, URI,
provider-qualified, wildcard, or mapped-network destinations. Any future state-changing
administrative workflow requires a separate design and review boundary.


## Blocks 69 through 72 boundaries

- The Endpoint GUI invokes existing inventory commands for one target and adds no public command.
- Operating-system, hardware, network-adapter, session, restart, software, process, service, connection, printer, print-job, BitLocker, logon-event, and Windows Update event collection remains read-only.
- The GUI limit is passed to network and event providers and also bounds displayed/exportable rows after result normalization.
- Process owner and command-line data remain opt-in because they can require additional access and expose sensitive operational details.
- BitLocker recovery passwords, protector identifiers, and key material remain excluded by the underlying provider.
- Network connection collection performs no reverse DNS and does not alter connections or owning processes.
- Event collection uses explicit lookback and result bounds; Windows Update event collection does not initiate a scan or evaluate compliance.
- Live and remote provider behavior requires validation on authorized Windows endpoints with the current user token.
