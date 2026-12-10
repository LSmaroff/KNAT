# KNAT 0.21.0 release record: GUI Ember Theme

Prepared 2026-12-09. This record covers `KNAT-Source-0.21.0-GuiEmberTheme.zip`, which was built from a copy of `KNAT-Source-0.20.0-GuiResponsiveWorkspace`. It follows `UIUX-HANDOFF.md` and the "Ember" direction the owner picked in an elimination comparison; the approved board is `UI-DESIGN\final-look.html`, which is not part of the ZIP. The KNAT application log shows two GUI sessions of this build at 00:42 MST on 2026-12-09 (Windows PowerShell 5.1, open about one and two minutes, no actions run) before the owner approved the package.

## Package

| Item | Value |
|---|---|
| ZIP | `KNAT-Source-0.21.0-GuiEmberTheme.zip` |
| ZIP SHA-256 | `aa066837e52fa4e0fa8b59aedbb973cb82eb29fee19d2342afd83dda2bbe2b1a` |
| ZIP size | 476,272 bytes |
| Top-level folder | `KNAT-Source-0.21.0-GuiEmberTheme` (only one) |
| ZIP members | 288 files, no directory entries; expanded content 1,523,534 bytes |
| Read-back check | Every member read back without error and is byte-identical to the source tree. Paths are relative, use forward slashes, are unique, and contain no `..`, drive letters or leading slashes. `package-release.ps1` checked this, and a separate reader confirmed it. |
| `foundation-file-inventory.json` | 287 records (every file except itself). All paths, SHA-256 values and sizes match the ZIP members. |
| Manifest | `ModuleVersion` 0.21.0, GUID `b8bc43cb-8baa-4612-9c5c-8d854403f33d`. `Test-ModuleManifest` passes in Windows PowerShell 5.1 and PowerShell 7.7. |
| `FileList` | 250 entries, identical to the module files on disk (ordinal order). Unchanged from 0.20.0. |
| Public commands | 60 files, 60 exported functions (unchanged) |
| Private implementation files | 182 (unchanged). The new UI helpers are script blocks inside `Show-KNATMainWindowCore.ps1`. |
| Unit test files / static `It` count | 21 / 177 (unchanged) |
| Named XAML controls | 161 window controls plus 41 template part names (0.20.0: 123 plus 1). All 123 window names and the `Chrome` template part from 0.20.0 are kept. |
| Line endings | CRLF without a byte-order mark on every file except `foundation-file-inventory.json` (LF), checked file by file. Every file is plain ASCII. |
| Shipped DRA defaults | `Source\KNAT\Config\default.settings.json` is byte-identical to 0.20.0. `DRA.enabled`, `allowInstallPrompt` and `allowGroupMove` are all `false`. |

The ZIP was built and verified with `dev-tools\package-release.ps1`. Two builds from the same tree produced the same SHA-256. The tree differs from 0.20.0 by 1 added file (`Documentation\UI-DESIGN-GUIDE.md`) and edits to 9 existing files: `Source\KNAT\UI\MainWindow.xaml`, `Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1`, `Source\KNAT\KNAT.psd1`, `README.md`, `CHANGELOG.md`, `Build\README.md`, `Documentation\DEVELOPMENT.md`, `Source\KNAT\UI\README.md` and `foundation-file-inventory.json`. No file was removed.

## What changed

The release changes how the WPF window looks and adds keyboard and feedback features. It does not change what the tool is allowed to do. Details are in the 0.21.0 sections of the package `README.md`, `CHANGELOG.md`, `Documentation\DEVELOPMENT.md` and `Source\KNAT\UI\README.md`. `Documentation\UI-DESIGN-GUIDE.md` records the chosen design, its tokens and the rules for extending it.

### Look

- Warm near-black surfaces with two soft glows, tinted status pills, and one amber-to-rose gradient button for each row's main read-only action. Every color is a named theme resource at the top of `MainWindow.xaml`.
- KNAT draws its own dark title bar through `WindowChrome`. Dragging, double-click and Alt+Space work, and Close turns red on hover.
- Icon tabs sit in a rounded track. The tab whose action is running shows a pulsing dot, and the parked DRA tab is dimmed.
- Results sit on a raised sheet with a grip (drag it or use the arrow keys) and a Table, JSON and Session History switch. Names and IDs use Consolas. Long cells end in an ellipsis and show the full text in a tooltip. Before the first run, the sheet shows three tips.

### Keyboard and feedback

- Ctrl+K opens a command list: this session's recent targets, the current tab's read-only actions and the other tabs, filtered as you type. Choosing an action raises the existing button's Click event, so the same validation and confirmations run. Write and submit actions are never listed.
- F1 shows the shortcuts for the current tab. Ctrl+1 to Ctrl+8 select a tab; disabled tabs are skipped, so with DRA parked the sheet lists Ctrl+1 to Ctrl+7.
- Recent targets (up to 8, this session only): the Recent button in the Endpoint target, and Alt+Down in the Endpoint and Health targets.
- Right-click or the Menu key on a result cell offers Copy value, Copy row, Copy selected rows and Export. A toast confirms the copy.
- Rejected input gets a red ring and label, the reason appears under the row, focus moves to the field, and the mark clears on the next edit.
- The status bar shows an outcome dot and the action name in bold. While a read-only action runs, it adds Cancel (Esc) and an activity bar.
- Toasts last 2 seconds, never take focus, and are announced to screen readers.

### Accessibility and motion

- High Contrast themes replace every theme brush with a system color. Glows are removed, edges are drawn and the focus ring is thicker.
- Overlays rise in 140 ms and fade out in 100 ms, can be reopened mid-fade, and do not animate when Windows animation effects are off.
- Computed from the theme colors: every text pair is at least 4.5:1, and control edges and the focus ring are at least 3:1.

### Unchanged

- Public commands, parameters, configuration keys, schemas, data handling, validation rules and messages, and DRA defaults.
- Confirmations: the system Yes/No dialogs and the DRA typed phrase.
- Every 0.20.0 control name and tab header. Window size and the results grip position are still not saved.
- The `KNAT.GuiSessionResult` schema stays at `1.7`.

## Tests actually run

Host: Windows 11 Pro 10.0.26100, with Windows PowerShell 5.1.26100.4652, PowerShell 7.7.0 and Pester 3.4.0. DRA PowerShell Extensions are **not** installed. No Active Directory, remote endpoint or DRA service was contacted.

| Check | Windows PowerShell 5.1 | PowerShell 7.7 |
|---|---|---|
| Source tree: live BitLocker status query (foundation self-test line 766 and one Pester test) | Timed out after 180 s | Timed out after 180 s |
| Source tree: foundation self-tests, with only that check skipped in a scratch copy (deleted) | 158 PASS | 158 PASS |
| Source tree: execution-runtime self-tests | 12 PASS | 12 PASS |
| Source tree: Pester, full suite | 176 passed, 1 failed (BitLocker) | 176 passed, 1 failed (BitLocker) |
| Source tree: `Test-ModuleManifest` | Passes | Passes |
| Real-window harness (`dev-tools\gui-harness.ps1`, 22 steps) | 22 steps, window not busy after any step | 22 steps, window not busy after any step |
| From the extracted ZIP: `-Mode Gui -NoGuiShow -PassThru` | Ready, 0.21.0 | Ready, 0.21.0 |
| From the extracted ZIP: execution-runtime self-tests | 12 PASS | 12 PASS |
| From the extracted ZIP: Pester | not repeated | 176 passed, 1 failed (BitLocker) |

Every failure comes from the live local BitLocker status query, which timed out after 180 seconds on this machine. `Invoke-KNATAllSelfTests.ps1` stops at that check, so the foundation self-tests were also run from a scratch copy that skipped only it. The query fails the same way for the untouched 0.20.0 tree here in both hosts, so 0.20.0's self-tests stop at the same line. On a machine where that query succeeds, the README's expectation stands: 170 PASS messages and 177 Pester tests.

The real-window harness opens the actual `MainWindow` and drives it in code. It uses synthetic local operation records and read-only Computer Summaries of this machine. It covers cancelling and completing an action, the Operations list, detail, progress and target results, rejected inputs (row limit, UNC folder, invalid and unknown IDs), Enter-to-run, contextual inputs and Clear. The runs in the table were made at 22:26 MST on 2026-12-08 on the final window code; the manifest version was raised afterwards. The harness runs that evening left 6 operation folders and 12 lines in `history.jsonl` under `Documents\KNAT\Operations` (22:07 to 22:26 MST). They are still there.

KNAT's own window was captured with `RenderTargetBitmap` from a temporary scratch script, which is not part of the package and was deleted after packaging. The script staged each state with synthetic rows through the window's own helpers and never started an action. These captures are of the final window code:
- 100% (1240x860): first launch, a completed run, the command list open and filtered, the shortcut sheet, and a chip focus ring.
- 125% and 150%: the same states (without the focus ring), rejected input, and a simulated dark High Contrast theme with its command list.
- 200% at the real launch size on this remote display (720x860 DIP): the 125% set plus the recent-targets menu.
- Maximized: a completed run and the command list.

Five states were captured only just before the final fix pass, which changed focus-ring and chip corners, text-box padding, the shortcut-sheet rows and a screen-reader announcement for the command list's empty text: the copy menu and toast, running, failed, a simulated light High Contrast theme using this machine's system colors, and rejected input under the dark simulation. Re-captures on the final build at 22:54 MST on 2026-12-08 and 00:47 MST on 2026-12-09 came out blank because the Windows session was disconnected or locked. Their logs show the expected status text, tone, focus and toast text. No capture was made at a narrow window width.

## Known issues

- Below about 1080 DIP of window width, the tab row wraps onto two lines.
- In a 1240x648 DIP window at 150% scaling, the lowest workspace rows sit under the results sheet until you scroll or drag the grip.
- Windows 11 snap layouts do not appear on the maximize button, because KNAT draws its own caption buttons.
- Confirmation dialogs keep the standard light Windows style.
- Present since 0.20.0, not fixed here: when an outcome has no `Results` property, as on the worker-start failure path, `Show-KNATMainWindowCore.ps1` line 1029 throws under strict mode before the window leaves its busy state. The one-line fix is `Where-Object { $null -ne $_ -and $null -ne $_.Value }`; it is recorded as a follow-up.

## Open owner decisions

- The open decisions in the 0.20.0 record and `UIUX-PLAN.md` section 6 are unchanged.
- Code signing: per `HANDOFF.md` section 17, this still needs a decision.
- Themed confirmation dialogs and a tab row that fits narrow windows would each need their own change.

## Not done

- No DRA, Active Directory, remote-endpoint, ConfigMgr or Tanium testing.
- No screen-reader testing. Announcements were checked only through automation properties in code.
- No real High Contrast theme and no real 125% or 150% monitor. High Contrast was simulated by running the window's own High Contrast code with substitute colors, and scaling by rendering at those factors.
- Focus rings after real Tab key presses were not checked; the captures set focus in code.
- No code signing.
- Nothing was committed or pushed to the GitHub repository.
