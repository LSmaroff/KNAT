# KNAT 0.19.0 release record: GUI Operation History

Prepared 2026-12-08. This record covers `KNAT-Source-0.19.0-GuiOperationHistory.zip`, built from `KNAT-Source-0.18.0-GuiDRAGroupMove` according to `HANDOFF.md` sections 16 and 18.

## Package

| Item | Value |
|---|---|
| ZIP | `KNAT-Source-0.19.0-GuiOperationHistory.zip` |
| ZIP SHA-256 | `bd2582a515dc8ca75ecd9d1b2f9f5017ab199bccd5aa8b32a836695fc5bdec07` |
| ZIP size | 407,967 bytes |
| Top-level folder | `KNAT-Source-0.19.0-GuiOperationHistory` (only one) |
| ZIP members | 279 files, no directory entries; expanded content 1,204,124 bytes |
| Read-back check | every member read back without error and is byte-identical to the source tree; paths are relative, forward-slash, unique, with no `..`, drive letters or leading slashes |
| `foundation-file-inventory.json` | 278 records (every file except itself); all paths, SHA-256 values and sizes match the ZIP members |
| Manifest | `ModuleVersion` 0.19.0, GUID `b8bc43cb-8baa-4612-9c5c-8d854403f33d`; `Test-ModuleManifest` passes |
| `FileList` | 243 entries, identical to the module files on disk (ordinal order) |
| Public commands | 60 files, 60 exported functions (unchanged from 0.18.0) |
| Private implementation files | 175 (0.18.0: 166; 9 new GUI helpers) |
| Unit test files / static `It` count | 20 / 156 (0.18.0: 19 / 134) |
| Named XAML controls | 117 (0.18.0: 104) |
| Line endings | CRLF without a byte-order mark on every file except `foundation-file-inventory.json` (LF), checked file by file |
| Shipped DRA defaults | `DRA.enabled`, `allowInstallPrompt`, `allowGroupMove` all `false`; `Config\default.settings.json` is byte-identical to 0.18.0 |

The ZIP was built and verified with `dev-tools\package-release.ps1`. Two builds from the same tree produced the same SHA-256.

## What changed

Blocks 93 through 96: a read-only **Operations** tab in the WPF GUI over local operation history. See the 0.19.0 entries in the package `README.md`, `CHANGELOG.md`, `Documentation\DEVELOPMENT.md` and `Source\KNAT\UI\README.md`.

- List Operations: bounded (row limit 1 through 1000, default 100), optional exact function and status filters, optional existing local folder. UNC, `//`, URI, provider-qualified, wildcard, relative, drive-relative, missing and mapped-network folders are rejected.
- Selecting a row fills in the operation ID and reads nothing. Show Detail, Current Progress, Progress History and Target Results read through the existing public `Get-KNATOperation`, `Get-KNATOperationProgress` and `Get-KNATOperationResult`.
- Damaged records show as `Unreadable` rows while readable history stays visible. Truncation and missing-file notices use the shared notice path. Results use the shared Table, JSON, Session History and Export Results behavior.
- Detail lists the latest 10 failed or timed-out targets from at most the latest 1000 unsuccessful results. Cancelled, skipped, declined and similar rows without an error do not count as failures. A flat `FailedTargetSummary` makes the sample readable in the Table view.
- No public command, configuration key or schema changed. Nothing in the tab can delete, purge, stop or cancel an operation, or contact an endpoint, directory or DRA service.

Also fixed: GUI DRA parameter JSON validation. Windows PowerShell 5.1 accepted a top-level array, and both hosts accepted scalars (`"text"`, `5`, `true`). This was a real 0.18.0 defect, found because the 0.18.0 Pester suite failed one test under 5.1. Both hosts now accept only one top-level JSON object.

## Review

Two rounds of independent adversarial review ran against the change, with each finding reproduced or refuted separately.

- Round 1: 11 findings confirmed and fixed, 2 refuted.
  - Fixed: a failed-target sample that cancelled rows could fill, a truncation notice that ignored timed-out targets, a strict-mode failure on partial stored errors, nested data unreadable in the Table view, misaligned filter labels, a list that squeezed the shared Table, and five tests that passed even when the code they checked was removed.
  - Refuted: a local symlink pointing at a share (outside the spec's rejection list; the operator can already pass any path to the public command) and a hard-coded `C:` drive in a test.
- Round 2: every round-1 fix was mutation-tested on copies, and each mutation broke at least one test. 10 more items were confirmed and fixed:
  - DRA `Declined` rows counted as failures
  - two inaccuracies in the scan notice
  - an untested `Skipped*` filter
  - action buttons wrapping at the 960-pixel minimum width
  - layout numbers that had been measured on a clamped window
  - LF line endings in the regenerated `FileList`
  - a misleading message for JSON comments
  - the stale inventory, regenerated at packaging
  - stale documentation

## Tests actually run

Host: Windows 11 Pro 10.0.26100. Windows PowerShell 5.1.26100.4652 and PowerShell 7.7.0. Pester 3.4.0 (the version built into Windows). WPF available. DRA PowerShell Extensions **not** installed, and no Active Directory, endpoint or DRA service was contacted.

| Check | Windows PowerShell 5.1 | PowerShell 7.7 |
|---|---|---|
| 0.18.0 baseline foundation + runtime self-tests | 169 PASS | 169 PASS |
| 0.18.0 baseline Pester | 133 passed, **1 failed** (the DRA JSON defect above) | 134 passed |
| 0.19.0 foundation self-test | 158 PASS, exit 0 | 158 PASS, exit 0 |
| 0.19.0 execution-runtime self-test | 12 PASS, exit 0 | 12 PASS, exit 0 |
| 0.19.0 Pester, full suite | 156 passed, 0 failed, 0 skipped | 156 passed, 0 failed, 0 skipped |
| `Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru` | `ModeState` Ready, 0.19.0 | `ModeState` Ready, 0.19.0 |
| Real-window Operations walkthrough (`dev-tools\gui-harness.ps1`) | all steps as expected | all steps as expected |
| From the extracted ZIP: all self-tests | 170 PASS, exit 0 | 170 PASS, exit 0 |
| From the extracted ZIP: Pester | not repeated | 156 passed |
| From the extracted ZIP: `-NoGuiShow` | Ready, 0.19.0 | not repeated |

The 5.1 Pester suite took 3 min 21 s on an otherwise idle machine and 27 min 53 s while other test runs shared the machine. PowerShell 7 takes about 25 to 35 seconds.

The real-window walkthrough opens the actual `MainWindow` and drives the Operations tab in code, using synthetic local operation records:
- list with row limit 2 (truncated) and 100 (3 rows), and a Failed status filter
- a row selection, confirmed to read nothing
- Show Detail, Current Progress, Progress History with tail 3 (truncated), Target Results
- an invalid row limit, a UNC folder, an invalid typed ID (actions disabled) and an unknown ID, each failing cleanly

No person has yet clicked through the window on a desktop. Screenshots could not be captured from this environment.

Layout was measured with `dev-tools\measure-operations-layout.ps1`, detached from any window.

| Window size | Operations tab height | Shared Table height | Table rows visible |
|---|---|---|---|
| 1240x860 | 374 px | 184 px | about 8 |
| 960x860 | 390 px | 169 px | about 7 |
| 960x700 (minimum) | 390 px | 9 px | 0 |

Filter labels are aligned with their inputs at every size measured. For comparison at 1240x860, the Diagnostics tab is 427 px tall and leaves 5 Table rows. Making the result area usable at the minimum window size is item 2 in `UIUX-HANDOFF.md`.

## Acceptance criteria (HANDOFF.md section 16)

1. **Existing self-tests and the 134 Pester tests remain green.** Met in both hosts. The one 0.18.0 test that failed under 5.1 exposed a real defect, which is now fixed, and that test is stricter.
2. **New tests cover the required areas.** Met. `GuiOperationHistory.Tests.ps1` has 22 tests covering:
   - controls and event wiring
   - input bounds
   - local-path restrictions, including a mocked mapped-network drive
   - zero, one and many rows, and malformed or missing files
   - current progress, history tailing and results tailing
   - failed-target sampling
   
   The foundation self-test also gained an Operations check.
3. **`-NoGuiShow -PassThru` succeeds in 5.1 and 7.** Met.
4. **The interactive GUI lists and inspects synthetic records without AD, endpoint or DRA activity.** Met by driving the real window in code in both hosts. A manual desktop click-through is still recommended.
5. **Versions, exports, FileList, docs, test expectations, package root name and inventory are synchronized.** Met.
6. **The final ZIP passes safe-path, uniqueness, CRC, exact-inventory and source-count checks.** Met.

## Not done

- No manual, on-screen click-through of the GUI.
- No DRA, Active Directory or remote-endpoint testing. Not required for this read-only release, and DRA stays parked.
- No code signing. Per `HANDOFF.md` section 17 this still needs a decision.
- Nothing was committed or pushed to the GitHub repository.
