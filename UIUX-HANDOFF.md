# KNAT UI/UX handoff (after 0.19.0)

Prepared 2026-12-08 for the UI/UX development agent. Read this file first, then `HANDOFF.md` (the full project handoff for 0.18.0) for the project's rules.

> **Update for 0.21.0 (UI):** the current tree is `KNAT-Source-0.21.0-GuiEmberTheme\` (0.20.0 stays untouched). Before any UI work, read `Documentation\UI-DESIGN-GUIDE.md` in that tree: the chosen "Ember" look, every theme key, component states, the High Contrast and motion rules, the controller hooks, and how to verify a change. The approved board is `UI-DESIGN\final-look.html` (local only). RenderTargetBitmap captures of the window work while the Windows session is connected; in a disconnected remote session they come out blank.

## Where things are

| Path | What it is |
|---|---|
| `KNAT-Source-0.19.0-GuiOperationHistory\` | **Current source tree.** Work here, or copy it to a new versioned folder for the next release. |
| `KNAT-Source-0.18.0-GuiDRAGroupMove\` | Untouched 0.18.0 baseline, kept for regression comparison. Do not edit. |
| `KNAT-Source-0.18.0-GuiDRAGroupMove.zip`, `HANDOFF.md` | What the GitHub repo (LSmaroff/KNAT) contained. |
| `KNAT-Source-0.19.0-GuiOperationHistory.zip` | Packaged 0.19.0 release (see `RELEASE-0.19.0.md` for hashes and test results). |
| `dev-tools\` | Development scripts, not part of the package (see below). |

The GUI lives in three places inside the source tree:

- `Source\KNAT\UI\MainWindow.xaml`: the whole window (WPF, one file, no resource dictionaries). There are now 117 named controls.
- `Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1`: the controller. It loads the XAML, looks up every named control (`$requiredControls`), wires the event handlers, and runs `ShowDialog()`.
- `Source\KNAT\Private\UI\*.ps1`: small private helpers the handlers call. They are unit-tested without opening a window.

## How the GUI works

- PowerShell + WPF only, no compiled code. The window runs in a dedicated STA runspace (`Show-KNATMainWindow`).
- Handlers are PowerShell script blocks. They see the controller's variables (`$controls`, `$state`, `$runAction`, and others) through PowerShell dynamic scoping. Keep that pattern, and don't reuse a name that `$runAction` uses locally (`$results`, `$rawResults`, `$notice`, `$message`) for a variable a handler expects to read.
- `$runAction` is the single path for actions. It disables the action buttons, runs the action **synchronously on the UI thread**, normalizes rows through `ConvertTo-KNATGuiResultCollection` (which expands `Items`, `Data`, `Members` and similar), adds notices through `Get-KNATGuiResultNotice` (`Truncated`, `Warnings`, `IsComplete`), fills the shared **Table / JSON / Session History** views, and writes the status bar.
- Layout: a header band, a workspace `TabControl` (Endpoint, Health, Directory Search, Directory Tools, Directory Reports, Diagnostics, **Operations**, DRA (Parked)), then the shared result `TabControl` (Table, JSON, Session History), then the Export, Clear and Close buttons, then the status bar.

## Running and checking the GUI

```powershell
cd <your KNAT folder>\KNAT-Source-0.19.0-GuiOperationHistory
.\Launcher\KNAT.ps1 -Mode Gui                    # open the window
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru   # validate without showing it
```

Tests (run both after every change):

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'      # expect 170 [PASS], exit 0
pwsh.exe -NoProfile -File ..\dev-tools\run-pester.ps1 (Get-Location) x # expect 156 passed
powershell.exe -NoProfile -ExecutionPolicy Bypass -File '.\Tests\Invoke-KNATAllSelfTests.ps1'   # Windows PowerShell 5.1
```

This machine only has the built-in Pester 3.4.0. The full suite took about 3.5 minutes under Windows PowerShell 5.1 and about 35 seconds under PowerShell 7 when the machine was otherwise idle; under heavy load the 5.1 run took over 20 minutes. Run the 5.1 suite in the background.

`dev-tools\gui-harness.ps1` opens the real window, drives the Operations tab by raising button clicks and changing selections, and writes what every control showed at each step to JSON. Use it as a template for automated smoke tests of your changes:

```powershell
pwsh.exe -NoProfile -STA -File ..\dev-tools\gui-harness.ps1 -PackageRoot (Get-Location) -OutputPath $env:TEMP\harness.json
```

`dev-tools\measure-operations-layout.ps1` loads `MainWindow.xaml` without showing a window, lays it out at the requested size (this machine's screen is narrower than the window's 960-pixel minimum width, so a shown window is clamped and cannot be measured at 1240), opens a tab (`-Tab`, default Operations), fills the lists with fake rows, and reports label/input alignment, the workspace tab height, and how many result rows fit. Use it, or a copy for other tabs, to check layout changes with numbers:

```powershell
powershell.exe -NoProfile -STA -File ..\dev-tools\measure-operations-layout.ps1 -XamlPath .\Source\KNAT\UI\MainWindow.xaml -Height 860 -Rows 7
```

Rendering the window to a PNG off-screen (RenderTargetBitmap or VisualBrush) produced blank images here. Screen capture from tool-run processes failed with "The handle is invalid". To see the window, open it normally on the desktop or use computer-use screenshots.

## Rules you must keep

- **Windows PowerShell 5.1 compatible syntax.** No ternary, `??`, `?.`, or `&&` in module code. `Set-StrictMode -Version Latest` applies inside the module.
- **Keep every existing `x:Name`.** Tests in `Tests\Unit\Gui.Tests.ps1`, `GuiDRAGroupMove.Tests.ps1`, `GuiOperationHistory.Tests.ps1`, and `Tests\Invoke-KNATFoundationSelfTest.ps1` look controls up by name and grep the controller for wiring strings (for example `OperationsDataGrid.Add_SelectionChanged`). If you rename or restructure, update those tests in the same change.
- **Behavior boundaries are not UI decisions.** The DRA tab stays disabled and labeled `DRA (Parked)` while `DRA.enabled` is false. The group-move typed confirmation phrase and final warning stay. The Operations tab stays read-only, with no delete, purge, or stop. Exports stay local-only. Sensitive fields (process owner and command line, management server names) stay opt-in. Result limits stay bounded.
- **No new public commands.** The module exports exactly 60.
- **Packaging** (see `Build\README.md`): bump `ModuleVersion`, regenerate the manifest `FileList` (`dev-tools\build-tools.ps1 -Action WriteFileList`), keep CRLF line endings with no byte-order mark on every package file except `foundation-file-inventory.json` (LF), regenerate the inventory last (`-Action WriteInventory`, then `-Action CheckInventory`), and update `README.md`, `CHANGELOG.md`, `Documentation\DEVELOPMENT.md`, and `Source\KNAT\UI\README.md`.

## UX problems already observed (start here)

These came from building and driving 0.19.0. None has been fixed.

1. **The window freezes during every action.** `$runAction` runs on the UI thread, so a slow remote inventory, directory query, or large operation history locks the window (only the cursor changes). This is the biggest usability problem. Fixing it means running actions in a background runspace and marshalling results back through the Dispatcher, and it affects every tab. Plan it carefully.
2. **The workspace area changes height between tabs.** The workspace `TabControl` sits in an `Auto` row, so tall tabs (Health, DRA) push the shared Table/JSON area down and short tabs give it more room. Measured with `dev-tools\measure-operations-layout.ps1` at 1240x860 with a full list, workspace tab heights are: Endpoint 317, Health 300, Operations 374 (list capped at `MaxHeight="132"`, about five rows), Diagnostics 427, DRA 965. The shared Table then shows about 11-12 rows on Endpoint and Health, 8 on Operations, 5 on Diagnostics, and none on DRA. At the 960x700 minimum window size the Table area on Operations is 9 pixels tall.
3. **Status appears in two places.** The Operations tab has its own status line and the window status bar also updates. Selecting a row updates only the tab's line. Decide on one consistent feedback pattern.
4. **Auto-generated DataGrid columns.** Every grid uses `AutoGenerateColumns="True"`, so column order and headers are raw property names (`SucceededCount`, `ResultData`), nested objects render as type names, and there is no column sizing or formatting. Operations and results would benefit from defined columns.
5. **Eight workspace tabs plus three result tabs** in one window. Consider grouping, such as Endpoint and Health, the three Directory tabs, and Diagnostics and Operations.
6. **Keyboard and accessibility** (handoff section 17, item 7): no default buttons, Enter does not run the current tab's action, no access keys, no `AutomationProperties.Name` on inputs that only have a neighboring TextBlock label, and high-DPI and long-row behavior are untested.
7. **Validation feedback appears only after an action runs.** It shows as a failed result row plus status text, never inline next to the field.
8. **Clear Results does not clear the Operations list** (by design so far; confirm whether that is the expected behavior).

## Open questions for the project owner (not UI decisions)

See `HANDOFF.md` section 21. In particular, whether 0.19.0 is accepted, and who approves any change to DRA, retention, or release behavior.
