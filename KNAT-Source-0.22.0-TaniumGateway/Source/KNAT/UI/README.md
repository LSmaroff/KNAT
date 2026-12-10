# KNAT WPF Interface

This folder holds the WPF window, `MainWindow.xaml`. Its controller is
`Private\UI\Show-KNATMainWindowCore.ps1`. `Documentation\UI-DESIGN-GUIDE.md` explains the
look, the theme resources, and the rules for extending the window.

The window runs in a dedicated single-threaded apartment (STA) runspace, and each action runs
in a background worker so the window stays responsive. All module implementation helpers stay
private. The window has nine workspace tabs: Endpoint, Health, Directory Search, Directory
Tools, Directory Reports, Diagnostics, Operations, DRA (Parked), and Tanium (Parked). Results
appear in the shared Table, JSON, and Session History views.

Collection, directory, operation-history, and diagnostic-snapshot actions are read-only.
Directory result limits are bounded to 500 records. Management-server names stay excluded
unless the operator selects the matching health-assessment option.

These GUI actions write data or submit changes, and each needs an explicit operator action:

- Export Results writes the shown results to a local JSON or CSV file. The path goes through
  `Resolve-KNATLocalGuiExportPath`, which rejects UNC (`\\` and `//`), URI,
  provider-qualified, drive-relative, wildcard, and mapped-network paths. A PowerShell drive
  is resolved to its real folder first, and drives that cannot be identified as local are
  rejected. JSON exports are always an array and write dates as ISO 8601 text.
- Write Health Report (Health tab) writes a local CSV or JSON report under the
  `Export-KNATHealthReport` path rules.
- Create Support Bundle (Diagnostics tab) writes a local ZIP under the
  `Resolve-KNATLocalSupportBundlePath` rules.
- Create DRA Handoff Artifact, Preview DRA Group Moves (-WhatIf), and Execute DRA Group Moves
  are on the DRA tab, which stays disabled while `DRA.enabled` is false (the shipped value).
  Group moves also need `DRA.allowGroupMove`, a validated plan, a change ticket and a reason,
  and the typed confirmation phrase. A batch stops submitting after the first
  `SubmissionFailedOrUnknown` row and records the remaining rows as `NotSubmitted`. Each DRA
  gate opens only for the Boolean value `true`; text such as `"false"` keeps it closed. Once a
  batch is submitted, Execute stays off and the phrase is cleared for that plan, whatever the
  outcome; import and validate the plan again before another execution.
- Remember on this PC, Forget Saved Token, and Ask Live Question are on the Tanium tab, which
  stays disabled while `Tanium.api.enabled` is false (the shipped value). Remember saves the
  typed token (DPAPI, current Windows account) only after a successful Test Connection and
  only while `Tanium.api.allowTokenPersistence` is true; Forget deletes the saved token after
  a Yes/No prompt. A live question needs `Tanium.api.allowLiveQuestions`, a sensor from the
  allow-list, and a Yes/No warning prompt; endpoints run the sensor, and the question cannot
  be cancelled once issued.

The background write and submit actions cannot be cancelled midway, and the window cannot be
closed until they finish. CSV exports and CSV health reports put an apostrophe in front of
text that starts with `=`, `+`, `-`, `@`, a tab, or a line break, so spreadsheet programs
show it as text instead of evaluating it.

Validate WPF availability without opening the window:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
```

Open the workspace:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui
```


Version 0.12.0 adds Directory Reports and DRA Handoff tabs. Reports call only existing
bounded read-only directory commands. DRA Handoff creates a confirmed local JSON artifact
with `SubmissionState = NotSubmitted`; it does not connect to DRA or modify the directory.


The DRA tab reports optional vendor PowerShell Extension status, supports read-only object
queries, and preserves local handoff creation. When extensions are missing and policy allows,
the interactive window asks whether the user wants to select and launch authorized local
installation media. KNAT does not bundle, download, or silently install DRA.


## Version 0.16.0 diagnostics workspace

The Diagnostics tab runs local-only diagnostic snapshots and writes local support ZIP files.
Configuration and bounded local logs are opt-in. The DRA tab is parked and disabled in the
shipped configuration; no DRA discovery or installer prompt runs at GUI startup.


## Ember look (0.21.0)

The window uses the "Ember" look: a warm near-black background, an amber-to-rose accent for the one primary action in a row, Segoe UI Variable text, Consolas for names and IDs, and tinted status pills. KNAT draws its own title bar (drag to move, double-click to maximize, Alt+Space for the window menu).

Ctrl+K lists the current tab's read-only actions, the tabs, and this session's recent computers; F1 lists the shortcuts for the current tab; Ctrl+1 through Ctrl+9 switch tabs. The Endpoint target has a Recent button, and Alt+Down opens the same list in the Endpoint and Health targets. Right-click a result cell to copy a value or row. Rejected input shows its reason under the field.

High Contrast themes use system colors only, and the Windows animation setting is respected. Design rules, tokens, and verification steps for UI changes are in `Documentation\UI-DESIGN-GUIDE.md`.

## Responsive workspace (0.20.0)

Actions run in a background runspace, so the window stays responsive while a query runs. The status bar shows a progress bar, the elapsed time, and **Cancel** (Esc also cancels); a cancelled action keeps the previous results. Actions that write files or submit work cannot be cancelled midway, and the window does not close until they finish.

The workspace tabs and the result area are separated by a draggable splitter. Each tab scrolls when the window is small, and the window fits the screen's work area when it opens. A summary line above the results shows the action, row count, time, and duration. The Table view shows arrays and nested objects as short text; JSON view and export keep the original objects.

Invalid input marks the field with a red border, a tooltip, and focus, keeps the current results, and is recorded as `Rejected` in Session History. Inputs that do not apply to the selected view are disabled. Enter in a query field runs that tab's read-only action.

## Operations workspace

Version 0.19.0 adds a read-only Operations tab for operation records stored on this computer. **List Operations** reads bounded history (row limit 1 through 1000, default 100) from the default KNAT Operations folder or from an existing local folder the operator enters, with optional exact function and status filters. Selecting a row fills in the operation ID without reading anything; **Show Detail**, **Current Progress**, **Progress History**, and **Target Results** read that operation through the public operation commands and display it in the shared Table and JSON views, where **Export Results** can save it locally. Show Detail lists the latest 10 failed or timed-out targets from at most the latest 1000 unsuccessful results, flattened into `FailedTargetSummary` with `FailedTargetTotal` and `FailedTargetSampleCount`. The operation list grows with the window. The tab cannot delete, purge, or stop operations and contacts no endpoint, directory, or DRA service.

## DRA group-move GUI

The DRA tab is disabled while `DRA.enabled` is false. When an authorized override enables DRA, operators may import and inspect a local CSV plan and run offline validation. Online validation uses read-only DRA lookups. `Preview -WhatIf` and `Execute Moves` additionally require `DRA.allowGroupMove`, a current online-ready plan, and the command-line safeguards from `Invoke-KNATDRAGroupMove`.

Actual execution requires the exact plan-specific confirmation phrase and a final warning prompt. Results use the shared table, JSON, history, and local export controls. A submitted operation identifier can be refreshed from local operation records. The GUI does not retry or roll back moves.

## Tanium Gateway workspace (0.22.0)

The Tanium tab is the ninth tab. It ships as "Tanium (Parked)", disabled, with the pause icon. When `Tanium.enabled` and `Tanium.api.enabled` are both the Boolean value `true` (read once at startup, as for DRA), it is named "Tanium" and offers:

- **Connection**: the configured server (read-only), the API token in a password box, **Test Connection**, and, in `SmartCard` mode without a pinned thumbprint, a client-certificate picker with **Find Certificates**. With `Tanium.api.allowTokenPersistence`, **Remember on this PC** and **Forget Saved Token** appear; an empty token box then uses the saved token.
- **Endpoints (cached Tanium data)**: **Look Up Endpoints** for up to `Tanium.api.maximumLookupNames` names (commas, spaces, or new lines), with the primary and last logged-in user only when that option is checked, and **Installed Applications** for one computer with an optional name filter.
- **Computer groups**: **List Groups** (optional name, Exact or Contains) and **Groups for Computer** (one computer, from the Endpoints names).
- **Live question**: computers (at most 25) and a sensor from `Tanium.api.liveQuestion.sensorAllowList`. Disabled unless `Tanium.api.allowLiveQuestions` is true.

The token leaves the password box only as a SecureString copy for one background action, which disposes it. It is never logged, shown, put in Session History, recent targets, the palette, or the configuration, and a token that Tanium rejects is cleared from the box. Reads and the answer wait can be cancelled; Ask Live Question, saving, and forgetting the token cannot. Cancelling the wait stops KNAT from reading answers; the question continues on the Tanium Server until it expires. Enter runs Look Up Endpoints, Installed Applications, or List Groups from their fields; Ctrl+K lists the read actions only. `Documentation\TANIUM-GATEWAY.md` is the design of record and the operator guide.
