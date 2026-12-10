## 0.21.0 - 2026-12-08

- Restyled the WPF window with the "Ember" look: theme resources (colors, radii, fonts, icons) at the top of `MainWindow.xaml`, a custom title bar through `WindowChrome`, a pill-shaped tab bar, a raised results sheet with a segmented Table, JSON, and Session History control, tinted status pills, and a status-bar dot that follows the last outcome.
- Added a command list (Ctrl+K) limited to read-only actions, a keyboard shortcut sheet (F1), Ctrl+1 through Ctrl+7 tab switching, session-only recent targets (Recent button and Alt+Down), right-click copy for result cells with a confirmation toast, an error line under rejected fields, and a first-launch empty state.
- High Contrast themes map every theme brush to a system color; with Windows animation effects off, nothing fades or moves.
- `Show-KNATMainWindowCore` gained UI-only helpers for these features, and its status and result helpers take an optional tone and lead text. Actions run from the command list raise the existing button's Click event. Every control name, tab header, validation rule, confirmation, and DRA gate is unchanged.
- Added `Documentation\UI-DESIGN-GUIDE.md`. No public command, configuration key, schema, or DRA default changed, and no tests were added or removed.

## 0.20.0 - 2026-12-08

- GUI actions now run in a background runspace through new private helpers (`New-KNATGuiActionWorker`, `Start-KNATGuiAction`, `Receive-KNATGuiAction`, `Stop-KNATGuiAction`, `Close-KNATGuiActionWorker`, and `Invoke-KNATGuiActionWork`). The window stays responsive, shows progress and elapsed time, and offers Cancel and Esc for read-only actions. Write and submit actions cannot be cancelled and block closing the window until they finish.
- Replaced the fixed workspace/result layout with a draggable splitter and scrolling tabs. The Table view now shows about 16 rows at 1240x860 on every tab, and the window fits the screen's work area on start.
- Validation failures mark the field (border, tooltip, focus), keep the current results, and are recorded as `Rejected` in Session History.
- Inputs that do not apply to the selected endpoint inventory view, directory report, or health assessment are disabled and no longer validated.
- Added `ConvertTo-KNATGuiDisplayRow`, which flattens arrays, nested objects, and byte arrays for the Table view and builds a column union across rows. JSON and export are unchanged.
- Added a results summary line, a Session History Duration column, Enter-to-run for read-only query fields, access keys, accessible names for every input, and a high-contrast fallback for the primary button style.
- The Operations and Session History grids use explicit columns, and the Operations list is no longer capped at about five rows.
- DRA module check and read-only DRA query now run in the background worker. A guard ignores DRA group-move validation results that arrive after the plan inputs changed.
- Added `GuiResponsiveWorkspace.Tests.ps1` (21 Pester tests). No public command, configuration key, schema, or DRA default changed.

## 0.19.0 - 2026-12-08

- Added Blocks 93 through 96 for a read-only WPF Operations workspace over local operation history.
- Added bounded operation listing (row limit 1 through 1000, default 100) with optional exact function and status filters and an optional existing local operation-history folder.
- Added selection that fills the operation ID without reading history, plus Show Detail, Current Progress, Progress History, and Target Results actions through the existing public operation readers.
- Added detail fields for counts, timing, report and checkpoint paths, progress and result file availability, cancellation requests, and a bounded sample of failed or timed-out target errors. The sample is taken from at most the latest 1000 unsuccessful target results and is reported in `FailedTargets`, a flat `FailedTargetSummary` for the Table view, `FailedTargetTotal`, and `FailedTargetSampleCount`. Cancelled, skipped, declined, and similar rows without an error do not displace real failures, and notices report a truncated sample or scan.
- Added truncation notices for listing, progress history, and target results, and `Unreadable` rows that keep readable history visible when one stored record is damaged.
- Reused the shared Table, JSON, Session History, and Export Results behavior. No public command, configuration key, or DRA default changed.
- Added private helpers, a GUI operation-history Pester suite, and a foundation self-test check.
- Stored target-result errors missing `Category`, `Code`, or `Summary` no longer fail the Target Results and Show Detail actions under strict mode.
- Operations filter labels share one grid with their inputs, and the operation list is capped at about five rows so the shared Table view keeps room at the default window size.
- Fixed GUI DRA parameter JSON validation so arrays, one-element arrays, and scalar values are rejected in both Windows PowerShell 5.1 and PowerShell 7. Previously 5.1 accepted top-level arrays and both hosts accepted scalars.

## 0.18.0 - 2026-12-08

- Added Blocks 89 through 92 for the guarded WPF DRA group-move workflow.
- Added local CSV selection, import, structured preview, and offline and online validation actions.
- Added plan-specific case-sensitive typed confirmation, a final warning prompt, and `-WhatIf` preview.
- Added submitted-operation refresh through existing operation, progress, and result services.
- Retained shipped-false `DRA.enabled` and `DRA.allowGroupMove` gates, no automatic retry, and no automatic rollback.
- Added private normalization and confirmation helpers plus Pester coverage.

## 0.17.0 - 2026-12-08

- Added bounded CSV import for DRA group-move plans with `MoveToOU` compatibility.
- Added duplicate, no-op, distinguished-name, OU, domain, ticket, and reason validation.
- Added optional online read-only preflight for DRA groups, OUs, and command metadata.
- Added the separate shipped-false `DRA.allowGroupMove` state-changing gate.
- Added sequential high-impact execution, structured per-row results, operation history, and bounded verification.
- Added synthetic example data, focused documentation, and Pester coverage.

# Changelog

## 0.16.0 - 2026-12-08

- Added Blocks 81 through 84 for DRA parking, local diagnostic snapshots, protected support-bundle ZIP export, and GUI diagnostics integration.
- Disabled DRA and its installer prompt in shipped defaults while retaining the source for later reactivation.
- Added `Get-KNATDiagnosticSnapshot` with no network, remote, or DRA provider activity.
- Added `Export-KNATSupportBundle` with local-path enforcement and opt-in protected configuration and bounded local logs.
- Added a WPF Diagnostics workspace and cumulative synthetic/Pester coverage.

## 0.15.0 - 2026-12-08

- Added Blocks 77 through 80 for optional DRA PowerShell provider discovery, import, read-only object queries, and GUI integration.
- Added `Get-KNATDRAProvider` and `Get-KNATDRAObject` without exposing DRA mutation commands.
- Added a user-confirmed GUI prompt to select and launch authorized local DRA MSI or EXE media when extensions are missing.
- Added configuration for DRA enablement, installer prompts, default domain, servers, ports, and bounded timeout.
- Retained local non-submitted DRA handoff artifacts and added synthetic tests that contact no DRA server.

## 0.14.0 - 2026-12-08

- Added Blocks 73 through 76.
- Added a dedicated GUI health workspace with selectable endpoint, ConfigMgr, Tanium, Windows Update, endpoint-security, Windows-baseline, and consolidated evidence views.
- Added validated disk warning/critical percentages and bounded recent-hot-fix controls for one operator-selected target.
- Kept Tanium and endpoint-security management server names explicitly opt-in.
- Added local CSV or JSON health-report creation from the most recent successful health result through `Export-KNATHealthReport`.
- Preserved CSV management-server omission and local-path enforcement from the existing health-report service.
- Added no public commands and exposed no scan, client action, repair, installation, restart, remediation, or compliance-certification operation.
- Added cumulative and Pester 3.4.0-compatible static coverage; live and remote health collection remains operational validation.

## 0.13.0 - 2026-12-08

- Added Blocks 69 through 72.
- Expanded the existing Endpoint GUI workspace across core, operational, network, device, and event inventory.
- Added one-target operating-system, hardware, network-adapter, session, pending-restart, software, process, service, connection, printer, print-job, BitLocker, logon-event, and Windows Update event views.
- Added comma-separated filters, bounded event/network/display limits, and bounded event lookback validation.
- Kept process owner and command-line collection opt-in and preserved existing omission of BitLocker recovery material and reverse-DNS behavior.
- Normalized successful target-result Data and common inventory collections into table, JSON, history, and export rows.
- Preserved failed target results as explicit failure rows and surfaced nested truncation notices.
- Added no public commands and exposed no endpoint mutation, update scan, remediation, or restart operation.
- Added cumulative and Pester 3.4.0-compatible static/synthetic coverage; live remote inventory remains operational validation.

## 0.12.0 - 2026-12-08

- Added Blocks 65 through 68.
- Added bounded GUI organizational-unit discovery.
- Added disabled and stale user/computer reports with explicit replicated lastLogonTimestamp limitations.
- Added administrative-account and organizational-mailbox discovery in the GUI workspace.
- Added configured request-type loading and confirmed local JSON DRA handoff creation.
- Preserved `SubmissionState = NotSubmitted` in GUI status and session history.
- Added JSON named-value parsing while retaining existing sensitive-name, credential, nesting, count, size, and local-path validation.
- Added no public commands and exposed no Active Directory mutation or DRA submission operation.
- Added synthetic cumulative and Pester 3.4.0 coverage without contacting a domain controller or DRA service.

## 0.11.0 - 2026-12-08

- Added Blocks 61 through 64.
- Added GUI result normalization for nested directory search, membership, member, and comparison response collections.
- Preserved truncation, incomplete-result, and provider warnings in GUI status and session history.
- Added bounded read-only user, computer, and group detail lookup in the Directory Tools workspace.
- Added user/computer group-membership lookup and group-member enumeration with explicit result limits.
- Added user/computer membership comparison while explicitly rejecting unsupported group comparison.
- Added synthetic cumulative and Pester 3.4.0 coverage without contacting a domain controller.
- Added no public commands and retained all Blocks 1 through 60 behavior and interfaces.

## 0.10.0 - 2026-12-08

- Added Blocks 57 through 60.
- Added endpoint and directory workspace navigation without changing the public command surface.
- Added bounded GUI searches for Active Directory users, computers, and groups using the effective configuration loaded at startup.
- Added table, JSON, and session-history result views.
- Added private local JSON and flattened CSV export services with network-path rejection.
- Expanded cumulative self-tests and optional Pester coverage for the new GUI behaviors.

## 0.9.1 - 2026-12-08

- Corrected the health Pester suite to derive its expected imported-module version from the module manifest instead of retaining the `0.8.4` literal.
- Preserved the cross-version module-import guard and Pester 3.4.0 compatibility.
- Retained all Blocks 1 through 56 capabilities, production behavior, and public command interfaces unchanged.

## 0.9.0 - 2026-12-08

- Added Blocks 53 through 56 as the first functional WPF application layer.
- Added explicit Windows, language-mode, assembly, and XAML availability validation.
- Added a dedicated STA GUI runspace so PowerShell 7 MTA callers can open WPF safely.
- Added one-target read-only computer-summary and consolidated-health actions.
- Kept management server names opt-in and exposed no restart, repair, installation, remediation, deletion, credential, or directory-change actions.
- Added launcher `-NoGuiShow` support and synthetic XAML, privacy-boundary, readiness, and export-surface tests.
- Retained all Blocks 1 through 52 capabilities and existing public command interfaces.

## 0.8.4 - 2026-12-08

- Replaced the four health-report `Should Throw` assertions with explicit try/catch exception capture compatible with the project's Pester 3.4.0 baseline.
- Executes each prohibited-path check inside the imported 0.8.4 module session state so the test cannot resolve a stale or shadowing command.
- Verifies both that each path is rejected and that the rejection identifies the local file-system-path requirement.
- Retained the production report exporter, report-path validator, all Blocks 1 through 52 capabilities, and public interfaces unchanged.

## 0.8.3 - 2026-12-08

- Corrected the Pester UNC-path regression fixture to use the same explicit PowerShell UNC literal already validated by the cumulative self-test.
- Added assertions that the test path begins with two backslash characters before invoking the public export command.
- Removed the generated-path variable from the throw assertion so Pester executes the exact UNC literal under test.
- Retained the production health-report path validator, all Blocks 1 through 52 capabilities, and public command interfaces unchanged.

## 0.8.2 - 2026-12-08

- Corrected the cumulative foundation self-test to derive the expected KNAT version from the module manifest instead of retaining 0.8.0.
- Removed previously loaded KNAT modules before cumulative and health-unit imports to prevent cross-version command resolution.
- Replaced string-prefix UNC checks with explicit leading-character validation for backslash and forward-slash network forms.
- Constructed the UNC regression path independently of source-code escaping and retained URI and provider-path coverage.
- Retained all Blocks 1 through 52 capabilities and public command interfaces.

## 0.8.1 - 2026-12-08

- Corrected health-report UNC-path rejection by replacing the ambiguous regular-expression prefix check with an explicit ordinal prefix check.
- Added post-normalization UNC validation and mapped-network-drive rejection before report file access.
- Added URI, provider-qualified path, and cumulative UNC regression coverage.
- Avoided the obsolete `NoTypeInformation` warning on PowerShell 6 and later while preserving Windows PowerShell 5.1 CSV behavior.
- Retained all Blocks 1 through 52 capabilities and public command interfaces.

## 0.8.0 - 2026-12-08

- Added Blocks 49 through 52 as read-only endpoint health assessment and local reporting services.
- Added Trellix or McAfee endpoint-security service and registry evidence with management-server names omitted by default.
- Added Windows and OEM baseline evidence, including the legacy Standard Desktop Configuration label stored in OEMInformation Model.
- Added consolidated six-component health assessments that preserve partial evidence and aggregate findings.
- Added local UTF-8 CSV and JSON report export; CSV omits management-server names and network output paths are rejected.
- Hardened empty service and fixed-disk query handling under strict mode.
- Added synthetic Pester 3.4.0 and cumulative self-test coverage.
- Retained all Blocks 1 through 48 capabilities and public command interfaces.

## 0.7.1 - 2026-12-08

- Corrects `New-KNATWindowsUpdateStatusData` so an empty hotfix collection returns a null latest-hotfix value instead of indexing an empty array under strict mode.
- Adds explicit regression assertions for the empty-hotfix result.
- Retains all Blocks 1 through 48 capabilities and public command interfaces.

## 0.7.0 - 2026-12-08

- Added Blocks 45 through 48 as read-only endpoint and management health services.
- Added endpoint health assessment using operating-system, fixed-disk, and pending-restart evidence.
- Added ConfigMgr client health using CcmExec service and selected client registry values without triggering client actions.
- Added Tanium client health with server names excluded unless explicitly requested.
- Added bounded Windows Update service, policy, hot-fix, and restart status without initiating a scan or claiming compliance.
- Added synthetic Pester 3.4.0 and cumulative self-test coverage.

## 0.6.2 - 2026-12-08

- Corrected account-report converter execution after Native LDAP searches.
- Removed `GetNewClosure()` from directory converters because its dynamic module session state could not resolve KNAT private conversion functions.
- Added explicit converter argument passing through `Invoke-KNATADSearch`.
- Applied the same correction to administrative-account discovery, which used the same closure pattern.
- Added static self-test and Pester regression coverage without changing public command interfaces.

## 0.6.1 - 2026-12-08

- Replaced Native LDAP `DirectorySearcher.FindAll()` calls with timeout-aware `LdapConnection.SendRequest()` operations.
- Applied one wall-clock client budget across LDAP bind and search request processing.
- Disabled referral chasing for configured-domain subtree searches.
- Preserved bounded result collection with one LDAP page of at most 501 records.
- Honored the configured domain-profile provider preference and defaulted automatic selection to Native LDAP before the unbounded Active Directory module fallback.
- Added static self-test and Pester regression coverage for the reported disabled-user search hang.

## 0.6.0 - 2026-12-08

- Added bounded organizational-unit discovery under configured domain profiles.
- Added disabled and stale user/computer reports with explicit lastLogonTimestamp approximation metadata.
- Added administrative-account discovery using configured suffix and personal-title indicators.
- Added organizational-mailbox discovery using the directory employeeType G indicator.
- Added local JSON DRA handoff artifacts that do not submit or execute directory changes.
- Rejected sensitive DRA parameter names, credentials, nested objects, network output paths, and oversized values.
- Added synthetic and local-artifact regression coverage for Blocks 41 through 44.

## 0.5.10 - 2026-12-08

- Escaped unescaped forward slashes when constructing exact native LDAP ADSI paths from distinguished names.
- Preserved already escaped slash sequences to avoid changing valid distinguished names.
- Cached the directory property collection after binding and added a clear failure if properties are unavailable.
- Made `DirectoryEntry` cleanup non-throwing so disposal cannot mask the original provider error.
- Added regression coverage for group names such as `58SOW/SC Mailbox`.

## 0.5.9 - 2026-12-07

- Replaced the rejected `primaryGroupToken` equality search with exact primary-group SID binding.
- Derived the primary group SID from the account `objectSid` and `primaryGroupID` values.
- Added Active Directory module and native ADSI SID-binding paths without alternate credentials.
- Preserved available direct membership results and emitted a warning if primary-group resolution fails.
- Added string, binary SID, and source-regression checks.

## 0.5.8 - 2026-12-07

- Replaced batched distinguished-name equality filters with exact group-object binds for direct membership resolution.
- Added `DOMAIN\username` normalization for user identity lookup.
- Preserved direct and primary results with explicit warnings when a combined transitive membership query fails.
- Added completeness and warning fields to membership and comparison responses.
- Added regression checks for the live-directory failures reported against 0.5.7.

## 0.5.7 - 2026-12-07

- Added bounded user, computer, and group detail records.
- Added direct, nested, and primary group-membership reporting.
- Added direct and transitive group-member enumeration.
- Added structured group-membership comparison.
- Added synthetic tests that perform no live directory query.

## 0.5.3 - 2026-12-07

- Corrected binary objectGUID preservation through directory attribute extraction.
- Added conversion support for direct byte arrays and flattened 16-byte sequences.
- Updated native LDAP row collection to retain binary property values as single objects.
- Added user, computer, and group GUID regression coverage.

## 0.5.2 - 2026-12-07

- Corrected boxed Nullable Boolean handling in user and computer enabled-state filters.
- Corrected boxed Nullable Boolean handling in group mail-enabled filters.
- Added true and false regression coverage for all three Boolean filter families.
- Preserved the read-only LDAP search behavior and public command interfaces.

## 0.5.1 - 2026-12-07

- Corrected user and computer filter criteria so zero or one matching input remains an array under strict mode.
- Corrected Active Directory search collection handling when a provider returns exactly one row.
- Added regression coverage for single-field and enabled/disabled-only directory filters.

## 0.5.0 - 2026-12-04

- Added Active Directory provider discovery without network contact.
- Added validated domain profiles and provider selection.
- Added safe LDAP escaping, bounded native LDAP paging, and AD module fallback.
- Added read-only user, computer, and group searches.
- Added synthetic directory tests that require no live domain access.

## 0.4.5 - 2026-12-04

- Corrected the live logon-event tests so Security-log authorization is treated as an environment capability rather than a universal prerequisite.
- Added explicit Authorization and AccessDenied classification for inventory access failures.
- Added robust case-insensitive event-data extraction and a separately testable logon-event transformation helper.
- Added synthetic logon-event regression coverage that runs without Security-log access.

## 0.4.4 - 2026-12-04

- Added bounded TCP and UDP network connection inventory.
- Added generic source-filtered Windows event-log inventory.
- Added structured logon/logoff audit event presets.
- Added Windows Update Client event presets.
- Added local no-change regression and Pester tests.

## 0.4.0 - 2026-12-04

- Added read-only process inventory with opt-in owner and command-line data.
- Added structured Windows service inventory.
- Added printer and print-job inventory with PrintManagement and CIM providers.
- Added BitLocker status inventory without recovery secrets or protector identifiers.
- Added cumulative local tests for Blocks 25 through 28.


## 0.3.6 - 2026-12-04

- Added network adapter and IP configuration inventory.
- Added Terminal Services session inventory with a bounded fallback.
- Added evidence-based pending-restart detection.
- Added registry-based installed-software inventory without Win32_Product.
- Added primary IP address to the quick computer summary.

## 0.3.2 - 2026-12-04

- Corrected the cumulative execution-runtime self-test to derive its expected version from the module manifest.
- Added a regression test preventing future stale hard-coded runtime-test versions.
- Preserved the validated 0.3.1 inventory implementation without functional changes.

## 0.3.1 - 2026-12-04

- Corrected the Win32_OperatingSystem property selection from the invalid RegisteredOrganization name to Organization.
- Preserved the public RegisteredOrganization output field by mapping it from Win32_OperatingSystem.Organization.
- Added operating-system inventory regression checks.

## 0.3.0 - 2026-12-04

- Added shared local and remote CIM inventory query services.
- Added operating-system inventory with build and uptime data.
- Added hardware, BIOS, processor, memory, and fixed-disk inventory.
- Added a quick computer summary that reuses one CIM context per target.
- Added local inventory regression tests; remote paths remain operational-test items.

## 0.2.5 - 2026-12-04

- Corrected atomic replacement of existing JSON files by supplying a real backup path to File.Replace.
- Added an atomic JSON replacement regression test.
- Corrected Pester 3.4.0 collection containment assertions.
- Replaced fragile Pester 3 module-scope throw assertions with explicit exception checks.
- Corrected array type testing so PowerShell pipeline enumeration does not alter the assertion.

## 0.2.4 - 2026-12-04

- Added bounded local runspace worker scheduling.
- Added cooperative cancellation requests and safe retry decisions.
- Added structured progress snapshots and history.
- Added per-target result persistence and retrieval.
- Added a combined no-dependency test entry point.
- Converted optional unit tests to Pester 3.4.0 assertion syntax.

## 0.2.0 - 2026-12-04

- Added identity and interactive-session context reporting.
- Added target normalization, validation, duplicate handling, and CSV import.
- Added bounded read-only DNS, ICMP, WSMan, and SMB capability probes.
- Added execution-plan batching and operation checkpoint storage.
- Added regression and optional Pester tests for Phase 2 foundations.


## 0.1.7 - 2026-12-03

- Added authoritative local operation records and a JSON Lines history index.
- Added Get-KNATOperation with identifier, function, status, and tail filtering.

## 0.1.6 - 2026-12-03

- Added Start-KNAT application initialization and lifecycle logging.
- Added command-line mode and a clearly identified future-GUI placeholder.

## 0.1.5 - 2026-12-03

- Added the stable KNAT launcher and exact manifest resolution.
- Added installed-version pointer and development-tree resolution paths.

## 0.1.4 - 2026-12-03

- Added structured JSON Lines application logging.
- Added sensitive-field filtering, temporary fallback, and Get-KNATLog.

## 0.1.3 - 2026-12-03

- Added operation, target-result, and normalized error-record factories.

## 0.1.2 - 2026-12-03

- Added shipped defaults, user overrides, validation, and last-valid fallback.

## 0.1.1 - 2026-12-03

- Added application, user-data, and operation-temporary path services.

## 0.1.0 - 2026-12-03

- Created the KNAT module foundation, version/runtime commands, and self-test.
