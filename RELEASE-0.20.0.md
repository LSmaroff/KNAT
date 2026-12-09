# KNAT 0.20.0 release record: GUI Responsive Workspace

Prepared 2026-12-08. This record covers `KNAT-Source-0.20.0-GuiResponsiveWorkspace.zip`, which was built from a copy of `KNAT-Source-0.19.0-GuiOperationHistory` following `UIUX-HANDOFF.md` and `UIUX-PLAN.md`. The owner looked at the running window before asking for the build.

## Package

| Item | Value |
|---|---|
| ZIP | `KNAT-Source-0.20.0-GuiResponsiveWorkspace.zip` |
| ZIP SHA-256 | `e441645785e6cde538e632ec5bc20f58ede610975ace21cc5548645e14717b00` |
| ZIP size | 435,434 bytes |
| Top-level folder | `KNAT-Source-0.20.0-GuiResponsiveWorkspace` (only one) |
| ZIP members | 287 files, no directory entries; expanded content 1,295,916 bytes |
| Read-back check | Every member read back without error and is byte-identical to the source tree. Paths are relative, use forward slashes, are unique, and contain no `..`, drive letters or leading slashes. |
| `foundation-file-inventory.json` | 286 records (every file except itself). All paths, SHA-256 values and sizes match the ZIP members. |
| Manifest | `ModuleVersion` 0.20.0, GUID `b8bc43cb-8baa-4612-9c5c-8d854403f33d`. `Test-ModuleManifest` passes. |
| `FileList` | 250 entries, identical to the module files on disk (ordinal order). |
| Public commands | 60 files, 60 exported functions (unchanged) |
| Private implementation files | 182 (0.19.0: 175; 7 new GUI helpers) |
| Unit test files / static `It` count | 21 / 177 (0.19.0: 20 / 156) |
| Named XAML controls | 123 window controls plus 1 template part (0.19.0: 117). All 117 original names are kept. |
| Line endings | CRLF without a byte-order mark on every file except `foundation-file-inventory.json` (LF), checked file by file |
| Shipped DRA defaults | `Config\default.settings.json` is byte-identical to 0.19.0. `DRA.enabled`, `allowInstallPrompt` and `allowGroupMove` are all `false`. |

The ZIP was built and verified with `dev-tools\package-release.ps1`. Two builds from the same tree produced the same SHA-256. The tree differs from 0.19.0 by 8 added files (7 private helpers and 1 test file) and edits to existing files. No file was removed.

## What changed

The release changes how the WPF window behaves, not what it is allowed to do. Details are in the 0.20.0 sections of the package `README.md`, `CHANGELOG.md`, `Documentation\DEVELOPMENT.md` and `Source\KNAT\UI\README.md`.

### Background actions

Actions run in one long-lived STA worker runspace.
- The status bar shows progress, elapsed time and Cancel; Esc also cancels.
- A cancelled action keeps the previous results.
- Write and submit actions cannot be cancelled, and the window will not close while one runs: health report, support bundle, DRA handoff, DRA `-WhatIf` and DRA execution.

### Layout

- A draggable splitter separates the workspace from the results.
- Every tab scrolls instead of clipping.
- The window fits the screen's work area when it opens.

### Validation and inputs

- Invalid input marks the field with a red border, a tooltip and focus, and keeps the current results.
- Session History records the attempt as `Rejected`.
- Inputs that do not apply to the selected view are disabled.

### Table view

- The Table flattens arrays, nested objects and byte arrays and uses the same columns for every row.
- The JSON view and Export still use the original objects.
- The Operations and Session History grids have explicit columns.

### Keyboard and accessibility

- Enter runs read-only actions only.
- Access keys were added.
- Every input has an accessible name.
- High-contrast themes get a fallback button style.

### Unchanged

- Public commands, configuration keys, schemas and DRA defaults.
- The `KNAT.GuiSessionResult` schema stays at `1.7`.

## Tests actually run

Host: Windows 11 Pro 10.0.26100, with Windows PowerShell 5.1.26100.4652, PowerShell 7.7.0 and Pester 3.4.0. DRA PowerShell Extensions are **not** installed. No Active Directory, remote endpoint or DRA service was contacted.

| Check | Windows PowerShell 5.1 | PowerShell 7.7 |
|---|---|---|
| Source tree: foundation + runtime self-tests | 170 PASS | 170 PASS |
| Source tree: Pester, full suite | 177 passed, 0 failed | 177 passed, 0 failed |
| Source tree: `-Mode Gui -NoGuiShow -PassThru` | Ready | Ready |
| Real-window harness (`dev-tools\gui-harness.ps1`, 22 steps) | 0 errors | 0 errors |
| From the extracted ZIP: all self-tests | 170 PASS | 170 PASS |
| From the extracted ZIP: Pester | not repeated | 177 passed |
| From the extracted ZIP: `-NoGuiShow` | Ready | Ready |

One PowerShell 7 self-test run from the extracted ZIP stopped at the live check "Local service inventory did not return the Windows Management Instrumentation service." It was running at the same time as the 5.1 suite, which makes the same CIM queries. When rerun alone, it passed with 170 PASS.

The real-window harness opens the actual `MainWindow` and drives it in code. It uses synthetic local operation records and one read-only local Computer Summary, and covers:
- cancelling and completing an action;
- list, select, detail, progress, progress history, target results and the status filter;
- an invalid row limit, a UNC folder, an invalid ID and an unknown ID, each rejected with the field marked and the results kept;
- Enter on an operation ID and on an empty directory query, and Enter in the health-report path (which does nothing);
- inputs that switch on and off with the selected view;
- Clear.

During a Computer Summary, a 25 ms dispatcher timer kept firing, with a longest gap of 79 to 124 ms. One 5.1 run under parallel test load showed a single 1.26 s gap, which did not reproduce. Re-binding the Table takes about 14 ms.

Layout was measured with `dev-tools\measure-operations-layout.ps1`. The table below gives the Table rows visible on every tab (0.19.0 values in brackets):

| Window size | Table rows visible |
|---|---|
| 1240x860 | 16 (0 to 12) |
| 1280x680 | 10 (Operations tab: 1) |
| 960x700 | 11 (0 to 3) |
| 800x560 | 7 (below the 0.19.0 minimum size) |

The owner viewed the live window on the desktop before approving this build.

## Open owner decisions

See `UIUX-PLAN.md` section 6 and the hand-over note.
- Clear Results keeps Session History and the Operations list.
- Proposed tab grouping (8 to 4), not implemented.
- Block numbering for 0.20.0.
- DRA Execute leaves the plan re-runnable after a failure (existing semantics).
- Cancel stops PowerShell pipelines only. A blocked remote call may finish in the background after the 5 s give-up, and its result is discarded.

## Not done

- No DRA, Active Directory, remote-endpoint, ConfigMgr or Tanium testing.
- No screen-reader testing.
- No code signing. Per `HANDOFF.md` section 17, this still needs a decision.
- Nothing was committed or pushed to the GitHub repository.
