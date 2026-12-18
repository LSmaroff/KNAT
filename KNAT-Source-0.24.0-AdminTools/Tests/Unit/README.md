# Optional Pester Tests

These tests use Pester 3-compatible assertion syntax because Windows includes
Pester 3.4.0 in the target environment. They remain optional; KNAT does not depend
on Pester at runtime.

Run:

```powershell
Invoke-Pester -Path .\Tests\Unit
```

Unit tests must not read or write the operator's `Documents\KNAT` folder (configuration,
`knat.last-valid.json`, application logs, or operation records). Pass `$TestDrive`
configuration and log paths, or use `Mock -ModuleName KNAT Get-KNATDataRoot { $TestDrive }`.
With Pester 3.4.0, a mock declared inside an `It` belongs to the enclosing `Context` and
leaks into the later `It` blocks of that `Context`, so give each mocked test its own `Context`.

- `Health.Tests.ps1` validates synthetic endpoint, ConfigMgr, Tanium, and Windows Update status transformations.

- `Application.Tests.ps1` validates command-line and GUI session lifecycle logging, including
  GUI session failures.

- `Launcher.Tests.ps1` validates development and installed resolution, bracketed install
  folders (including refusal when the bracket wildcard matches another module folder), and
  malformed active-version pointers.

- `SharedHelpers.Tests.ps1` validates CSV formula neutralization (`ConvertTo-KNATCsvSafeValue`)
  and shared reads of a file that another handle is still writing (`Read-KNATSharedTextFile`).

- `Directory.Tests.ps1` builds genuine `System.DirectoryServices.Protocols` search results
  offline (see `Documentation\DEVELOPMENT.md`, 0.21.1) and checks the exact enabled and
  disabled polarity of generated LDAP filters. Nothing contacts a domain controller.

- `Gui.Tests.ps1` validates XAML controls, GUI readiness, bounded read-only command wiring,
  nested directory response normalization, local export restrictions, and absence of
  Active Directory mutation commands. Since 0.21.1 it also covers CSV formula neutralization
  and stable nested-value export, collector-warning notices, DRA parameter date text, and
  GUI-mode validation that uses only test-drive paths and loads only shipped defaults.

- `GuiDRAGroupMove.Tests.ps1` validates the parked DRA group-move workspace: its controls,
  plan-specific case-sensitive confirmation text, preview statuses, and guarded wiring.
  Since 0.21.1 it drives the real group-move handlers with real WPF controls that are never
  shown: path binding, import and validation races, required ticket and reason, idle gating,
  preview readiness, and plan-level reasons. DRA cmdlets are mocked; nothing contacts DRA.

- `GuiOperationHistory.Tests.ps1` validates the read-only Operations tab: controls and wiring,
  that row selection reads nothing, row-limit, filter, and operation-ID validation, local-folder
  rejection (including a mocked mapped-network drive), zero, one, many, and malformed history,
  failed-target sampling that ignores cancelled, skipped, and declined rows, partial stored
  errors, progress and result tailing, and shared view and export integration.

- `GuiResponsiveWorkspace.Tests.ps1` validates the 0.20.0 background action worker (start,
  busy rejection, cancel within five seconds, reuse), the work envelope and failure rows,
  Table display rows (arrays, nested objects, byte arrays, long text, column union), the
  splitter, progress, and cancel markup, accessible names, Enter-to-run mapping to read-only
  buttons only, non-cancellable write actions, and the DRA validation generation guard.
  Since 0.21.1 it also covers the `$completeAction` failure and rendering paths (taken out
  with the PowerShell parser and run under strict mode), a real worker with a broken module,
  busy-worker release in-process and in a child process (PowerShell must exit), per-call
  `-NotCancellable` checks through the syntax tree, the Closing and Esc handlers,
  `$requestCancel`, `$fillRecentMenu`, and XAML accessibility checks (one loads the window
  without showing it).

- `TaniumConfiguration.Tests.ps1` validates the 0.22.0 `Tanium.api` settings: shipped
  defaults (every gate closed), accepted and rejected values, configuration warnings, and that
  the Tanium API gates return to their shipped values when the user file is invalid.
- `TaniumGateway.Tests.ps1` validates the Tanium transport and GraphQL layer with a mocked HTTP
  seam: the TLS protocol decision (including `SystemDefault`), redirect refusal, HTTP and
  GraphQL error mapping for both PowerShell hosts' exception shapes, busy (503) retry, the
  constant-query guard (no mutation, every introspection field aliased), paging, strict-mode
  accessors, the token redaction canary, the token format check, and static source checks
  (only the seam calls `Invoke-WebRequest`; no `[string]` token or session parameter).
- `TaniumCommands.Tests.ps1` validates the exported Tanium commands, `Get-KNATTaniumProvider`
  and diagnostics without network, the DPAPI saved token under TestDrive, token resolution,
  client-certificate selection, `Test-KNATTaniumConnection`, and the support-bundle canary.
- `TaniumReadCommands.Tests.ps1` validates `Get-KNATTaniumEndpoint`,
  `Get-KNATTaniumInstalledApplication` and `Get-KNATTaniumComputerGroup` against queued
  synthetic responses: closed gates, name rules, paging and result caps, not-found and
  ambiguous names, partial errors, and operation records.
- `TaniumLiveQuestion.Tests.ps1` validates `Invoke-KNATTaniumQuestion`: its own gate, the
  sensor allow-list, the target cap, `-WhatIf` sending nothing, the bounded wait, and stopping a
  question the way Ctrl+C and the GUI Cancel do.
- `TaniumSmokeScript.Tests.ps1` runs the operator smoke test
  (`Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1`) end to end against a simulated Gateway and
  checks that it refuses an operation root inside `Documents\KNAT`.

- `FieldTestScript.Tests.ps1` runs the temporary NIPR field test
  (`Tests\Manual\Invoke-KNATFieldTest.ps1`) with every KNAT command it calls replaced by a
  stand-in: `-PlanOnly` does nothing, the output folder rules, every fix with `-WhatIf` and
  then for real, disruptive fixes without `-Force`, no restart without the typed confirmation,
  skips on a non-admin session, and a shareable report that names nobody. Since 0.23.1 also
  `-PickLogOffUser` and the Tanium token prompt (typed, pasted, or one token from the clipboard).
- `GuiEndpoint.Tests.ps1` validates the 0.23.0 endpoint-first window: the tab order with
  Active Directory's three sections and the collapsed Diagnostics tab; the command bar and its
  list; no status bar; the ten tiles (Quick fixes first since 0.23.1, Remote tools since 0.24.0) and their pages; gauges, grouped results and the
  Indigo Beacon tokens; one tone per status word in pills, group headers and gauges; no shared
  Alt key among visible controls. Behaviour checks take controller code out and run it with
  stand-ins: which column a result is grouped by, the gauge arc, the signed-in rule (nobody
  signed in starts the fix, somebody signed in or a failed check asks, a log off always asks,
  No starts nothing), admin-only controls, and `Start-KNATElevatedRelaunch` with `Start-Process`
  mocked. Nothing contacts or changes a computer.
- `StorageMap.Tests.ps1` validates the storage map: reading the scan text into folder and
  file records, `Get-KNATStorageMap` with the remote operation mocked (totals, summary, time
  limit, drive letter only, no names in the log), that the scan operation only lists folders,
  one real two-second scan of this computer's system drive (read-only), the block layout
  (areas match sizes, no overlap), the blocks of a made-up drive, the colours (text contrast
  on every fill), and the map window built without being shown.
- `GuiTanium.Tests.ps1` validates the 0.22.0 Tanium tab: it ships parked, disabled and third
  with the pause icon; the API token is taken in a PasswordBox (styled like the text fields)
  and read only as SecureString copies, never as plain text; no token or session travels as a
  string parameter; Ask, Save and Forget run not cancellable while the reads and the answer
  wait stay cancellable; every work body disposes its token copy; Enter and the Ctrl+K palette
  never reach the question, save or forget buttons; the question and forget prompts default to
  No; sensors come only from the allow-list; Ctrl+9; and the gates open only for the Boolean
  true (taken out of the controller and evaluated under strict mode, including a missing
  `Tanium.api` section). Behaviour checks run the real `$completeAction` (a queued follow-up
  starts after the busy state is left), the token-rejected handling and the token check with
  real, never shown PasswordBoxes, and cover `ConvertFrom-KNATGuiTaniumInput` and
  `Get-KNATGuiTaniumQuestionConfirmationText`. Nothing contacts a Tanium Server.


Version 0.16.0 adds local diagnostic/support-bundle coverage and verifies that DRA is parked
in shipped configuration without startup provider discovery or installer prompting.

- `EndpointIdentity.Tests.ps1`, `EndpointOverview.Tests.ps1`, and `EndpointAction.Tests.ps1`
  (0.23.0) cover the administrative-account suffixes and gate, the signed-in report and
  endpoint overview, and every endpoint action. Every state change runs against a mock of
  `Invoke-KNATEndpointCimMethod` (the console window against a mock of
  `Start-KNATConsoleProcess`, the 0.23.1 ConfigMgr remoting against a mock of
  `Invoke-KNATEndpointRemoteCommand`), with tripwire mocks on `Invoke-CimMethod`, `New-CimSession`,
  `Invoke-Command`, and `Start-Process`. No test restarts, shuts down, or signs out anything, stops a process or a
  service, or opens a window. See `Documentation\ENDPOINT-ACTIONS.md`.

0.24.0 adds Describe blocks for the AD search additions (`Directory.Tests.ps1`), the Remote
tools, GPResult and recovery keys, and the uninstall, update, catalog, script, and file-copy
commands (`EndpointAction.Tests.ps1`, with `Invoke-KNATRemoteSessionOperation`,
`Invoke-KNATUpdateCatalogRequest`, `Save-KNATDownload`, and `Invoke-KNATLocalScript` mocked),
and the user profile inventory (`Inventory.Tests.ps1`). No test contacts a computer or the
catalog.
