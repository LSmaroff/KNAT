# KNAT UI/UX plan (0.20.0)

Prepared 2026-12-08 by the UI/UX development agent, from `UIUX-HANDOFF.md`, `RELEASE-0.19.0.md`, `HANDOFF.md` (sections 7, 16, 17 item 7, 18, 21) and an evaluation of the 0.19.0 window.

Target release: `KNAT-Source-0.20.0-GuiResponsiveWorkspace`, copied from `KNAT-Source-0.19.0-GuiOperationHistory`. The 0.18.0 and 0.19.0 trees and ZIPs are not touched.

## 1. Who uses this and what matters

KNAT is a Windows administrator's triage tool: enter one target or one directory query, run a bounded read-only action, read the rows, maybe export them, then run the next action. The work is repetitive and keyboard-heavy, the results are tabular, and some actions are slow (remote CIM/WSMan, directory queries, large local history). What matters most, in order:

1. The window never stops responding, and the operator can always tell what is running and stop a read-only action.
2. Results get enough room to read, at the screen sizes admins actually use.
3. One predictable place for feedback, and errors that point at the field to fix.
4. Readable tables (no type names, no raw nested objects).
5. Fast keyboard operation and accessible names.

## 2. Evaluation of 0.19.0

### Method

- Read the controller (`Show-KNATMainWindowCore.ps1`, 1,288 lines), the XAML (764 lines, 117 named controls) and every GUI test.
- Measured all 8 workspace tabs with `dev-tools\measure-operations-layout.ps1 -Tab <name>` at 1240x860 (default) and 960x700 (minimum).
- Rendered the real XAML off-screen to PNG with a new script (hosting the detached root in an off-screen window, then `RenderTargetBitmap`). This works on this machine, unlike the earlier attempts, and gives screenshots of each tab at any size. Saved as `dev-tools\render-window.ps1`.
- Checked this machine's display: 1440x2900 pixels at 200% scaling, so a 720x1450 DIP work area. That is why a shown window is clamped to 720 DIP wide here.

### Measured layout (0.19.0)

| Tab | 1240x860: tab height / Table rows | 960x700: tab height / Table rows |
|---|---|---|
| Endpoint | 317 / 11 | 332 / 2 |
| Health, Directory Search, Tools, Reports | 300 / 12 | 300 / 3 |
| Diagnostics | 427 / 5 | 427 / 0 |
| Operations | 374 / 8 | 390 / 0 |
| DRA (Parked) | 965 / 0 | 981 / 0 |

A 1920x1080 screen at 150% scaling, a common admin laptop setup, gives about 1280x690 DIP of work area. The default 1240x860 window does not fit, and on the Operations tab at 1280x680 the shared Table shows **one** row.

### Problems, confirmed and new

The 8 handoff problems were all confirmed. The evaluation added these:

- **A. The window does not fit common screens.** The default 860 DIP height and 700 minimum height exceed the work area of 1080p at 150% and of 1366x768 at 100%. At narrow widths, fixed-width columns squeeze `*` columns to zero: at 720 DIP wide the Operations folder box disappears completely.
- **B. A typo wipes the results.** A validation failure replaces the current Table and JSON with a one-row error, so the operator loses the rows they were reading.
- **C. Inputs that do not apply stay enabled.** For example, Inactive days with an OU report, or Protocol with Installed software. Only the help text explains which fields apply. Invalid values in a field that does not apply still block the action (Endpoint "Days", Health "Hot fixes").
- **D. Visual weight is in the wrong place.** An 85 px header holds only the title, the Table has black row lines, and the most-used checkbox labels clip ("Include never logge…" on Directory Reports).
- **E. Operators cannot tell what the Table shows.** Nothing says which action produced the rows, how many there are, or when they were produced. That information is only in Session History.

## 3. Prioritized plan

Priorities: **P0** blocks basic usability, **P1** is high-value, low-risk, **P2** is worthwhile if time allows, **P3** needs an owner decision or is a larger restructure.

### P0-1. Run actions off the UI thread (handoff problem 1)

**Problem.** `$runAction` runs every action on the window's STA thread. A slow remote inventory, directory query or long history read freezes the window. Only the cursor changes, nothing repaints, and there is no way to stop.

**Design.**

- **One background worker runspace,** created on first use. It is STA with `ReuseThread`, so the COM apartment is the same as today's for Windows Update and other COM-based providers. It imports the same `KNAT.psd1` the window loaded, about 0.7 s, once. Window creation still starts no query or import: the first action pays the import cost, and the status bar says so.
- **Three phases per action:**
  1. **Prepare** (UI thread). Read the controls and validate into a plain request object, exactly as the current `$get*` blocks do. A validation error never reaches the worker (see P1-4).
  2. **Work** (worker). The action body runs in the KNAT module scope of the worker, so private helpers resolve as they do today. It sees only the variables the handler passes explicitly (`$request`, `$Configuration`, and so on), never `$controls` or `$state`. Scriptblocks are passed as text and re-created in the worker, which avoids PowerShell's runspace affinity for scriptblocks. Normalization (`ConvertTo-KNATGuiResultCollection`), notices, the display limit, Table display rows and the JSON text are produced in the worker too, so large results do not stall the UI thread.
  3. **Complete** (UI thread). A `DispatcherTimer` (150 ms) polls the `IAsyncResult`, so no PowerShell callback ever runs on a thread-pool thread. It binds the prepared rows and JSON, writes history and status, then runs the handler's `OnComplete` block for state updates. These updates moved out of the action bodies: `LastHealthResults`, the DRA plan, Operations rows, and the operation ID.
- **One action at a time,** as today. While it runs, every action button, Export and Clear are disabled. Inputs stay editable, because the request was already captured.
- **Visible progress.** An indeterminate progress bar and elapsed seconds in the status bar ("Directory Search is running (12 s). Press Esc or Cancel to stop.").
- **Cancel for read-only actions.** A `Cancel` button in the status bar (and Esc) calls `BeginStop()` on the worker pipeline. If the pipeline has not stopped within 5 s (for example, a blocked native CIM call), the worker is abandoned and closed asynchronously, and a new worker serves the next action. A cancelled action keeps the previous results and records `Cancelled` in Session History.
- **No cancel for actions that change something.** Cancel is off for actions that write or submit: Write Health Report, Create Support Bundle, Create DRA Handoff, Execute DRA Group Moves and Preview `-WhatIf`. Stopping these midway could leave partial files or an unknown submission state. While a non-cancellable action runs, closing the window is refused with a status message. Closing during a cancellable action stops it first.
- **DRA safety under async.** Group-move readiness used `DRAGroupMoveInputsDirty`, which validation cleared when it finished. With async validation, an operator could edit ticket, reason or path while online validation is still running, and the old "clear dirty on completion" would then mark the plan ready with stale inputs. A generation counter, incremented on every invalidation, is captured at start. Completion clears the dirty flag only if the counter has not changed. DRA provider checks and queries now run in the worker, so the imported vendor module lives in the same runspace as the queries that need it. The install prompt still opens on the UI thread, after the check completes.

**Files.** New private helpers in `Private\UI`, each unit-testable without a window:

- `New-KNATGuiActionWorker`
- `Start-KNATGuiAction`
- `Receive-KNATGuiAction`
- `Stop-KNATGuiAction`
- `Close-KNATGuiActionWorker`
- `Invoke-KNATGuiActionWork`, which runs inside the worker and builds the outcome envelope

`Show-KNATMainWindowCore.ps1`: `$runAction` and every handler. `MainWindow.xaml`: status bar.

**Risk.** This is the highest-risk change: every handler is rewritten.

- The source-text tests (`Gui.Tests.ps1`, `GuiDRAGroupMove.Tests.ps1`, `GuiOperationHistory.Tests.ps1`) grep for command names and literal fragments such as `MaxEvents = $request.ResultLimit`, `-DisplayLimit $operationListRequest.Tail` and `InputObject=@($request.Target); MaximumTargets=1`. The work blocks keep these variable names, so those fragments stay true.
- The selection handler test forbids `$runAction` in the selection/TextChanged path. That is unchanged.
- The boundaries are unchanged: same public commands, same bounds, same confirmation and final warning.
- `dev-tools\gui-harness.ps1` assumes synchronous clicks. It gets a `wait for idle` step.

**Verify.**

- New Pester tests drive the worker helpers without a window: rows; failure envelope; private helper access; variable injection; display limit; JSON produced in the worker; cancel of a `Start-Sleep` within 5 s; a worker that can run again after cancel.
- The real-window harness waits for idle and also checks that the window stays responsive. A dispatcher tick counter must advance while a slow synthetic action runs.
- Both hosts.

### P0-2. Stable, screen-fitting layout (handoff problem 2, finding A)

**Change.**

- The workspace and result areas become `*` rows with a `GridSplitter` between them (`ResultSplitter`), so the result area no longer jumps between tabs and the operator can trade space.
- Each workspace tab's content is wrapped in a `ScrollViewer` (horizontal Auto, vertical Auto). Tall tabs (Diagnostics, DRA) scroll instead of pushing the Table off-screen.
- The Operations list fills its tab's remaining height instead of `MaxHeight="132"`.
- The header becomes one compact line, with the title and session text side by side.
- Export and Clear move into the result header strip, freeing a row.
- On load, the window fits itself to the monitor's work area: default 1240x860, reduced to the work area if smaller. `MinWidth`/`MinHeight` go from 960x700 to 800x560 (or the work area, if smaller).
- `*` columns get a `MinWidth`, so narrow windows scroll horizontally instead of hiding fields.

**Files.** `MainWindow.xaml` (root grid and every tab root); `Show-KNATMainWindowCore.ps1` (`SourceInitialized` sizing).

**Risk.** No `x:Name` is removed. New names: `ResultSplitter`, `ResultSummaryText`, `ActionProgressBar`, `CancelActionButton`. These are added to `$requiredControls` and to the tests. The 0.19.0 note "operation list capped at about five rows" changes and is documented.

**Verify.** `measure-operations-layout.ps1` for all 8 tabs at 1240x860, 1280x680, 960x700 and 800x560. Targets: the Table shows at least 8 rows at 1240x860 on every tab, and at least 4 rows at 800x560. Rendered PNGs of every tab at 1240x860 and 800x560 are reviewed.

### P1-3. One feedback pattern (handoff problem 3, finding E)

**Rule.**

- **Status bar:** the lifecycle of the current or last action (running with elapsed time, completed with row count and notices, failed, cancelled, input rejected).
- **Workspace context lines** (`OperationsStatusText`, `DiagnosticStatusText`, the DRA lines): only what the workspace holds and what to do next. They never echo the status bar.
- **New `ResultSummaryText`** in the result header: what the Table shows ("Directory Search · 25 rows · 14:02:11", "limit reached").

`$showOperationsStatus`, which copied the status bar into the Operations line, is removed. After listing, the Operations line reports the count and folder. After selecting a row, it reports the selection, as today.

**Verify.** Harness snapshots of `StatusText`, `OperationsStatusText` and `ResultSummaryText` at each step.

### P1-4. Inline validation that keeps results (handoff problem 7, finding B)

**Change.** When Prepare rejects input:

- the offending field gets a red border, a tooltip and `AutomationProperties.HelpText` with the message, and receives focus;
- the status bar shows "Input needed: …";
- Session History records `Rejected`;
- **the current Table and JSON stay as they were.**

The mark clears when the field changes. Helper messages from `ConvertFrom-KNATGuiOperationRequest` map to their field by pattern (row limit, function, status, ID, folder).

**Risk.** This changes what a validation failure shows. No test depends on the old error row. The 0.19.0 harness step "invalid tail" expected a failed result row and is updated.

**Verify.** Harness: an invalid tail, a UNC folder and an empty directory query each leave the previous rows in place, mark the right field, and add a `Rejected` history row.

### P1-5. Readable tables (handoff problem 4)

**Change.**

- **Shared Table:** binds to display rows built in the worker by a new pure helper, `ConvertTo-KNATGuiDisplayRow`. Scalars, dates and GUIDs pass through. Arrays become `a; b; c` (first 20, then `(+N more)`). Nested objects become compact JSON, cut at 300 characters. Byte arrays become `byte[n]`. Export and JSON still use the original objects. Column headers keep the property names, so they match the JSON and the CSV/JSON export field names.
- **Cells:** trimmed at 480 px, with the full text in a tooltip.
- **Gridlines:** light, with alternating row shading and row/column virtualization.
- **Operations grid:** explicit columns (Started, Function, Status, Targets, Succeeded, Failed, Duration, Operator, Operation ID, Read error).
- **Session History:** explicit columns (Time, Action, Status, Rows, Duration, Message). History entries gain `Duration`. They are in memory only, with no schema.

**Verify.** Pester for `ConvertTo-KNATGuiDisplayRow` (zero, one or many rows; arrays; nested; null; long text; strict mode). A render of a nested result.

### P1-6. Keyboard and accessibility (handoff problem 6; HANDOFF 17.7)

**Enter.** Enter in a single-line field runs that field's **read-only** action. Each field is mapped explicitly, for example Target to Computer Summary, Directory query to Search, and the Operations filters to List Operations. Enter never runs an action that writes or submits (health report, support bundle, DRA handoff, group move).

**Esc.** Esc cancels a cancellable running action.

**Access keys** go on read-only action buttons and on Export/Clear, for example `List _Operations` and `_Search`. Tab headers keep their exact text, because tests pin them.

**`AutomationProperties.Name`** is added to every input whose label is a neighboring TextBlock. `CancelActionButton` and the progress bar get automation names too.

**Verify.** A static Pester test that every TextBox, ComboBox and PasswordBox has an `AutomationProperties.Name` or its own label. A harness check that Enter in `DirectoryQueryTextBox` raises Search, and that Enter in `HealthReportPathTextBox` does nothing. A high-DPI check through the existing 200% display: the rendered window at 720 DIP.

### P2-7. Show only the inputs that apply (finding C)

**Change.** Fields enable or disable according to the selected inventory view, assessment and report kind:

- **Endpoint:** filter, protocol, days, owner and similar options.
- **Health:** disk thresholds, hot fixes, server-name options.
- **Directory Reports:** object type, query, match mode, inactive days and the two stale options.

Validation then checks only the fields that apply. Values in disabled fields are kept, and the work blocks already ignore them. The command line and the bounds are unchanged.

**Verify.** Harness: switching kinds toggles `IsEnabled` as designed. An invalid "Days" value no longer blocks a Processes view.

### P2-8. Visual hierarchy (finding D)

**Change.**

- A compact header.
- An accent style for each tab's primary read-only button.
- Light gridlines.
- Wider checkbox columns where labels clip.
- A consistent 8/12/14 spacing rhythm.

There is no new theme and no new dependency. WPF system colors stay usable in high contrast, because the accent style falls back to system brushes when `SystemParameters.HighContrast` is set.

**Verify.** Rendered PNGs before and after.

### P3-9. Clear Results and the Operations list (handoff problem 8): recommend no change

Clear Results clears the shared result views, the health-report source and a loaded DRA plan. It keeps Session History and the Operations list, which are workspace input rather than result. The recommendation is to keep this behavior and state it in the Clear button's tooltip. **Owner to confirm.**

### P3-10. Fewer top-level tabs (handoff problem 5): proposal only

A proposed grouping into four workspaces:

- **Endpoint & Health**
- **Directory** (Search, Tools and Reports as sections or sub-tabs)
- **Operations & Diagnostics**
- **DRA (Parked)**

Also removing the duplicated Health Assessment button from the Endpoint tab.

This is not implemented in 0.20.0. It restructures tab headers that tests and documentation pin ("Header=…"). It changes operators' learned navigation. And it is better judged after P0 to P2 are in use. **Owner decision.**

## 4. Boundaries kept (not UI decisions)

- DRA stays parked: the tab is disabled and labeled `DRA (Parked)`. No discovery runs at startup.
- The typed confirmation phrase and the final warning for group moves are unchanged. Group-move execution and `-WhatIf` cannot be cancelled midway.
- Operations stays read-only: no delete, purge, stop or cancel of operations. The new Cancel button stops only the GUI's own background read, and it sits outside the Operations tab.
- Exports stay local only. Sensitive fields stay opt-in. Every limit stays bounded, with the same values.
- The public interface is unchanged: exactly 60 exports, no new configuration keys, no schema change. `KNAT.GuiSessionResult` keeps its schema `1.7` fields.

## 5. Increments and checks

Each increment ends with:

- the self-tests (170 PASS, more as tests are added);
- Pester (156 plus new tests) in `pwsh`;
- the 5.1 suite in the background;
- `-NoGuiShow -PassThru` = Ready in both hosts.

| Step | Content |
|---|---|
| 1 | Copy the tree, bump the version to 0.20.0, check that the baseline is green |
| 2 | Worker helpers, display-row helper, Pester tests |
| 3 | Controller rewrite to Prepare/Work/Complete, status bar, cancel, close guard (P0-1, P1-3, P1-4) |
| 4 | XAML layout (P0-2), grids (P1-5), keyboard and automation (P1-6), contextual inputs (P2-7), styling (P2-8) |
| 5 | Async harness run in both hosts, renders and measurements, docs, `FileList`, inventory, ZIP |

## 6. Implementation status (end of this session)

Implemented in `KNAT-Source-0.20.0-GuiResponsiveWorkspace` (nothing committed, no ZIP built):

| Item | Status |
|---|---|
| P0-1 background actions, Cancel/Esc, close guard | Done. One STA worker runspace; write/submit actions are not cancellable. |
| P0-2 splitter layout, scrolling tabs, work-area fit | Done. Table rows: 16 at 1240x860 on every tab, 7 at 800x560. |
| P1-3 one feedback pattern | Done. Status bar progress + elapsed time, results summary line, history Duration. |
| P1-4 inline validation keeping results | Done. Red border, tooltip, focus; history `Rejected`. |
| P1-5 readable tables | Done. `ConvertTo-KNATGuiDisplayRow`; explicit Operations/History columns; trimmed cells with tooltips. |
| P1-6 keyboard and accessibility | Done. Enter runs read-only actions only; access keys; accessible names on every input; high-contrast fallback. |
| P2-7 contextual inputs | Done for endpoint inventory, directory reports, health assessment. |
| P2-8 visual hierarchy | Done (styles, primary button, cards). |
| P3-9 Clear Results | Unchanged behavior, tooltip states it. Owner to confirm. |
| P3-10 fewer tabs | Not done. Owner decision. |

Verification (both Windows PowerShell 5.1.26100 and PowerShell 7.7.0, Pester 3.4.0):

- self-tests 170 PASS; Pester 177/177 (156 existing + 21 in `GuiResponsiveWorkspace.Tests.ps1`); `-Mode Gui -NoGuiShow -PassThru` = Ready; 60 exports; FileList 250 identical; inventory 286 records, 0 problems; all package files CRLF without BOM, inventory LF.
- `dev-tools\gui-harness.ps1` (rewritten for async; the 0.19.0 version is kept as `gui-harness-0.19.0.ps1`) opens the real window and drives 22 steps with synthetic local operation records and one local Computer Summary: cancel, completion, list/select/detail/progress/history/results, status filter, invalid tail, UNC root, invalid and unknown IDs, Enter keys, contextual inputs, Clear. 0 errors in both hosts.
- UI-thread responsiveness during a 0.5 to 1.1 s Computer Summary: a 25 ms dispatcher timer kept ticking; largest gap 79 to 124 ms (one 5.1 run under parallel test load showed 1.26 s once and did not reproduce). Re-binding the Table takes about 14 ms.

Not verified: Active Directory, remote endpoint, ConfigMgr/Tanium, and DRA paths (no domain or vendor modules here); a manual click-through on a real screen; screen readers.
