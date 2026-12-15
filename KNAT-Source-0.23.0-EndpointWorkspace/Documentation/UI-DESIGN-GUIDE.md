# KNAT UI design guide (0.21.0 "Ember")

This guide is for anyone, person or AI session, who changes the KNAT WPF window. It records the look that was chosen, the rules behind it, every theme key, how each control behaves in each state, the controller hooks that drive the UI, and how to check a change. Read it before editing `Source\KNAT\UI\MainWindow.xaml` or the UI parts of `Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1`.

When this guide and the XAML disagree, the XAML is the source of truth: fix the guide in the same change.

## 1. Ground rules

- **UI only.** Change layout, styling, copy, interaction, accessibility, and visual feedback. Do not change admin logic, the AD, network, or PowerShell commands, their parameters, data handling, validation rules, confirmations, or DRA gating. If a UI change needs a hook in the controller, keep it minimal and say so in the change report.
- **Never run a real admin action while testing.** No AD, network device, GPO, user-account, or remote-host changes, and never enter credentials. Test read-only or offline states, or a temporary mock that is deleted before you finish. Ship no test code.
- **Back up before editing.** Copy the file to `<name>.original.<ext>` beside it, or outside the tree, and record its SHA-256 in the change report.
- **Keep every existing `x:Name`, tab header, and confirmation.** The controller looks names up at launch and stops with "The KNAT main-window control '...' was not found" when one is missing. New UI-only names go in `$uiControlNames`.
- **No Add-Type, P/Invoke, or compiled code in the module.** Temporary tools outside the package may use them.
- **Do not change system settings to test.** Never switch on a High Contrast theme or change animation or scaling settings on the machine; simulate them (section 15).
- **Keep everything local.** The tool carries USAF and Kirtland naming. Do not publish the window, screenshots, or mock-ups online.
- **File format.** `.ps1`, `.psd1`, `.xaml`, and `.md` files are ASCII with CRLF line endings and no BOM (`foundation-file-inventory.json` is LF). Write other characters as `[char]0x00B7` in PowerShell and `&#x00B7;` in XAML.
- **Both hosts.** The module runs under Windows PowerShell 5.1 and PowerShell 7 with `Set-StrictMode -Version Latest`. Do not use `?:`, `??`, `?.`, `&&`, or `||`.

## 2. The chosen look

The user picked the look in an elimination test on 2026-12-08 (32 picks). The result as pasted, with the middle dots and arrows written in ASCII and the two long lines wrapped:

```text
Date: 2026-12-08 | 32 picks
Starting look: Ember (beat Glacier, beat Lagoon, beat Aurora)
Background: Deep near-black | Neutral grey tint
Accent: Amber (amber to orange to rose) | Gradient accent | Vivid colours
Layout: No panels, content on the background | Tabs: Tab bar across the top | Corners: Soft rounded | Spacing: Roomy
Font: Segoe UI Variable | Status: Tinted status pills | Softly lit background
No real difference: none
Neither appealed: none
Tokens: canvas #0E0C0B | base #141211 | raised #1B1918 | overlay #232120 | line #696765 | text #F3EDEA
        muted #B6A7A0 | faint #978982 | accent #F9BF60 #FE843D #F36164 | on-accent #21120A
        ok #78DCA9 | warn #EFCE6F | error #FA6863
Config: {"dark":"deep","tint":"neutral","tintStrength":"normal","accent":"amber","accentMode":"gradient","vivid":true,
         "layout":"open","nav":"top","radius":"soft","density":"roomy","font":"segoe","status":"pill","glow":true}
```

Earlier rounds were rejected as "boxy and sharp", "put together like a college paper or news website", and generic. The user wants a darker palette whose colours flow. The rules that follow from that:

- **Content sits on the background.** Fields, chips, and labels are not boxed in panels. Only the results sheet, the status bar, menus, tooltips, the command list, the shortcut sheet, and the toast are raised surfaces.
- **One primary action per row.** The amber-to-rose gradient (`PrimaryButton`) marks the main action of a row of fields; every other button is the plain Overlay button.
- **Colour means something.** The accent marks the primary action, focus, the selected tab, the selected row's edge, and checked chips. Green, amber, and red appear only for status. Everything else is warm neutral.
- **Soft, roomy, and lit.** Corners are rounded (8 to 22), controls are 30 to 42 high with 12 px gaps, and two soft glows light the background: amber at the top left, rose at the bottom right.

The approved board is `final-look.html` in `KNAT\UI-DESIGN\`, the folder beside the source trees. It is not part of the package. It is a browser mock-up of KNAT's real states with the tokens, drawn at 1240x860. Open it locally; never publish it.

## 3. Where things are

`MainWindow.xaml`, top to bottom:

1. Theme tokens: surfaces, lines, text, accent, status, selection, focus, light, fonts (section 4).
2. Icons: `Geometry` resources on a 24-unit grid, drawn at 16 px by the `Icon` style (stroke) or `IconFilled`.
3. Focus and text styles: `FocusRing`, `FocusRingPill`, `FocusRingTab`, `FocusRingWorkspaceTab`, `FocusRingCell`, `FieldLabel`, `HintText`, `PageHeading`, `PageSubtitle`, `BodyMuted`, `Keycap`, `SectionRule`, `Notice`, `RisePanel`.
4. Controls: buttons, text fields, password fields, drop-down lists, chips (check boxes).
5. Tabs, result views, scroll bars, tables, cell text, status pills, the field error line, the Commands button, the activity bar, menus, tooltips, command-list rows, shortcut rows, empty-state tips.
6. The window: frame, background glow, title bar, workspace tabs with the Commands button, the grip, the results sheet with its empty state, the status bar, the toast, the command list overlay, and the shortcut sheet overlay.

`Show-KNATMainWindowCore.ps1`: `$uiControlNames` (names added in 0.21.0), the work-area clamp, the High Contrast block, the `$animate` flag, then the UI helpers listed in section 13. Action handlers, validation, and the background worker are described in `Documentation\DEVELOPMENT.md`.

## 4. Theme tokens

Every colour is a resource. Controls read brushes and thicknesses with `{DynamicResource ...}` so the High Contrast block can replace them at launch. Use `{StaticResource ...}` only for styles, templates, fonts, and icons. Never write a colour value directly on a control (`Transparent` is fine). The one exception today is the selected segment's 1 px black drop shadow in `SegmentTab`; it stays in High Contrast, where it is harmless, but move it to a resource if you change that style.

### Surfaces, lines, and text

| Key | Value | Use |
|---|---|---|
| `CanvasBrush` | `#0E0C0B` | Window background, under the glows |
| `BaseBrush` | `#141211` | Field fills, tab track, segment track, table body |
| `RaisedBrush` | `#1B1918` | Results sheet and status bar |
| `OverlayBrush` | `#232120` | Buttons, menus, tooltips, command list, shortcut sheet, toast, table header strip, keycaps, tips |
| `HoverBrush` | `#2C2928` | Hovered buttons and items |
| `PressedBrush` | `#333130` | Pressed buttons |
| `StrokeBrush` | `#3E3B3A` | Decorative lines: section rules, scroll thumbs, disabled field edges |
| `LineBrush` | `#696765` | Edges of fields, drop-down lists, and chips (3:1 on Base and Raised; never as an edge on Overlay) |
| `PanelEdgeBrush` | `#18FFFFFF` | Edge of menus, tooltips, the command list, the shortcut sheet |
| `ButtonEdgeBrush`, `ButtonHoverEdgeBrush` | `#14FFFFFF` | Button edges |
| `GhostEdgeBrush` | Transparent | Ghost buttons (an edge only in High Contrast) |
| `HairlineBrush` | `#12FFFFFF` | Dividers inside overlays |
| `TrackEdgeBrush` | `#0DFFFFFF` | Tab track and status bar edge |
| `TableEdgeBrush` | `#0AFFFFFF` | Table outline |
| `RowLineBrush` | `#08FFFFFF` | Lines between table rows and shortcut rows |
| `AltRowBrush` | `#04FFFFFF` | Alternate table rows |
| `KeycapEdgeBrush` | `#60000000` | Keycap bottom edge |
| `WindowEdgeBrush`, `WindowEdgeThickness` | Transparent, `0` | Window and sheet outline, shown only in High Contrast |
| `TextBrush` | `#F3EDEA` | Body text and values |
| `MutedBrush` | `#B6A7A0` | Labels, hints, subtitles, column headers, secondary text |
| `FaintBrush` | `#978982` | Placeholders and disabled text only; never on Hover or ChipOn |
| `CaretBrush` | `#FE843D` | Text caret |

### Accent, status, and selection

| Key | Value | Use |
|---|---|---|
| `AccentLightBrush` | `#F9BF60` | Amber: selected-tab icon, the "new" tag |
| `AccentBrush` | `#FE843D` | Orange: selected row edge, command-list item edge, text selection (at 0.35 opacity) |
| `AccentRoseBrush` | `#F36164` | Rose end of the gradient |
| `AccentGradientBrush` | `#F9BF60` 0, `#FE843D` 0.55, `#F36164` 1; StartPoint 0,0.4, EndPoint 1,0.6 (the board's 120-degree CSS gradient, flattened for wide shapes) | Primary buttons, activity bar |
| `LogoBrush`, `ChipBoxOnBrush` | Same stops; StartPoint 0,0.21, EndPoint 1,0.79 | Title bar mark, checked chip box (square shapes) |
| `OnAccentBrush` | `#21120A` | Text on the gradient |
| `PrimaryGlowBrush` | `#A0FE843D` | Soft glow under a primary button |
| `PrimaryHoverSheenBrush`, `PrimaryPressedSheenBrush` | `#1AFFFFFF`, `#1F000000` | Primary button hover and press |
| `OkBrush` / `OkBackBrush` | `#78DCA9` / `#243229` | Success text, dot, and pill |
| `WarnBrush` / `WarnBackBrush` | `#EFCE6F` / `#373020` | Warning text, dot, and pill |
| `BadBrush` / `BadBackBrush` | `#FA6863` / `#39201E` | Error text, dot, pill, invalid field edge |
| `BadHaloBrush` | `#30FA6863` | Halo around an invalid field |
| `PillLineBrush`, `NoticeLineBrush` | Transparent | Pill and notice edges, shown only in High Contrast |
| `SelectionBrush` / `SelectionTextBrush` | `#302016` / `#F3EDEA` | Selected table row |
| `ItemHoverBrush`, `ItemHoverTextBrush`, `ItemHoverMutedBrush` | `#2C2928`, `#F3EDEA`, `#B6A7A0` | Hovered or selected menu and command-list items |
| `ChipOnBrush` / `ChipLineBrush` | `#3E2719` / `#B0FE843D` | Checked chip fill and edge |
| `TabOnBrush` | `#38F9BF60` to `#14F36164`; StartPoint 0,0.44, EndPoint 1,0.56 (the board's 110 degrees) | Selected workspace tab |
| `TabOnEdgeBrush`, `TabOnTextBrush`, `TabOnIconBrush` | `#50FE843D`, `#F3EDEA`, `#F9BF60` | Selected tab edge, text, icon |
| `TabBusyBrush`, `TabBusyOnBrush`, `TabBusyHaloBrush` | `#FE843D`, `#FE843D`, `#33FE843D` | Busy dot on a tab and its halo |
| `SegmentOnBrush`, `SegmentOnTextBrush`, `SegmentOnEdgeBrush` | `#232120`, `#F3EDEA`, `#12FFFFFF` | Selected Table, JSON, or Session History segment |

### Focus, overlays, light, and type

| Key | Value | Use |
|---|---|---|
| `FocusBrush` | `#FE843D` | Focus ring |
| `FocusHaloBrush` | `#3AFE843D` | 4 px halo outside the focus ring |
| `FocusRingThickness` | `1.5` (2 in High Contrast) | Focus ring width |
| `ScrimBrush` | `#8C000000` | Dims the window under the command list and shortcut sheet |
| `SheetShadowBrush` | `#FF000000` | Blurred shadow above the results sheet |
| `CaptionCloseHoverBrush`, `CaptionCloseHoverTextBrush` | `#C42B1C`, `#FFFFFF` | Close button hover (the Windows colour) |
| `GlowWarmBrush`, `GlowRoseBrush` | `#24F9BF60`, `#16F36164`, fading to transparent at offsets 0.62 and 0.6 | Background light, top left and bottom right |
| `PanelShadowEffect` | blur 40, depth 12, direction 270 (straight down), opacity 0.6 | Menus, lists, overlays (`$null` in High Contrast) |
| `DisplayFont` | Segoe UI Variable Display, Segoe UI | Page headings and overlay titles |
| `MonoFont` | Consolas | Computer, account, and object names, IDs, paths |
| `IconFont` | Segoe Fluent Icons, Segoe MDL2 Assets | Caption button glyphs |

The window's own font is `Segoe UI Variable Text, Segoe UI`. Icons (`IconMonitor`, `IconHeart`, `IconSearch`, `IconTools`, `IconReport`, `IconPulse`, `IconHistory`, `IconPause`, `IconPlay`, `IconExport`, `IconClear`, `IconChevron`, `IconClock`, `IconAlert`, `IconCheck`, `IconCopy`, `IconCommand`, `IconLock`, `IconNodes`) are line drawings on a 24-unit grid. A tab's icon is the `Geometry` in its `Tag`.

### Measured contrast

| Pair | Ratio | Requirement |
|---|---|---|
| Text on Canvas / Base / Raised / Overlay / Hover | 16.8 / 16.1 / 15.1 / 13.8 / 12.4 | 4.5 |
| Text on Selection / ChipOn | 13.5 / 12.0 | 4.5 |
| Muted on Canvas / Base / Raised / Overlay / Hover | 8.4 / 8.0 / 7.5 / 6.9 / 6.2 | 4.5 |
| Muted on Selection / ChipOn | 6.7 / 6.0 | 4.5 |
| Faint on Canvas / Base / Raised / Overlay / Selection | 5.8 / 5.5 / 5.2 / 4.7 / 4.6 | 4.5 |
| Faint on Hover / ChipOn | 4.3 / 4.1 | Below 4.5: never put Faint on Hover or ChipOn (a disabled chip's fill is transparent) |
| Line on Canvas / Base / Raised / Overlay | 3.47 / 3.32 / 3.11 / 2.85 | 3 for control edges: never use Line as an edge on Overlay |
| Focus on Canvas / Base / Raised / Overlay / Hover | 8.0 / 7.6 / 7.2 / 6.6 / 5.9 | 3 |
| OnAccent on `#F9BF60` / `#FE843D` / `#F36164` | 10.9 / 7.4 / 5.8 | 4.5 |
| Ok / Warn / Bad on their pill | 8.1 / 8.5 / 5.2 | 4.5 |
| Ok / Warn / Bad on Canvas | 11.7 / 12.8 / 6.7 | 4.5 |
| Ok / Warn / Bad on Raised (the status dot) | 10.5 / 11.5 / 6.0 | 3 |
| AccentLight on Overlay (the "new" tag) | 9.7 | 4.5 |
| Text on the selected tab, amber end / rose end (over the Base track) | 9.8 / 14.8 | 4.5 |
| Icon on the selected tab, amber end / rose end | 6.8 / 10.3 | 3 |
| Chip edge (checked) on Canvas / Base / its own fill | 4.3 / 4.2 / 3.05 | 3 |

Check every new colour pair the same way (WCAG 2 relative luminance, with translucent colours blended over their real background) and add it here.

## 5. Type, size, and shape

| Text | Size | Where it is set |
|---|---|---|
| Page heading | 22 SemiBold, `DisplayFont` | `PageHeading` |
| Shortcut sheet title | 18 SemiBold, `DisplayFont` | `ShortcutSheetTitleText` |
| Command-list search; empty-state title | 16 (the title SemiBold, `DisplayFont`) | `PaletteSearchBox`; `ResultEmptyTitleText` |
| Endpoint target field | 15, Consolas | `TargetTextBox` |
| Text fields, drop-down lists, anything without its own size | 14 | the `Window` |
| Buttons, command-list rows, empty-state text | 13.5 | implicit `Button` style, `PaletteItem`, `ResultEmptyState` |
| Tabs, segments, table cells, menus, list items, chips, subtitles, status bar, field errors | 13 | each control's style, `PageSubtitle`, `BodyMuted` |
| Labels, hints, section rules, column headers, tooltips | 12.5 | `FieldLabel`, `HintText`, `SectionRule`, the header and tooltip styles |
| Status pills, command-list footer, the Recent button | 12 | `StatusCell`, `FieldInlineButton` |
| Keycaps, the "new" tag | 11.5 | `Keycap`, `ShortcutRowTemplate` |

| Part | Height | Radius |
|---|---|---|
| Title bar | 38 (caption buttons 46 wide) | - |
| Buttons, text fields, drop-down lists | 38 (42 on the Endpoint target row) | 10 |
| Chips, empty-state tips | 32 | 16 (half the height) |
| Workspace tabs | 32, in a track with 3 px padding | 8, track 12 |
| Result view segments | 30, in a track with 3 px padding | 8, track 11 |
| Commands button | 34 | 10 |
| Table header / rows | 34 / 38 | table 12 |
| Status pills | 22 | 11 |
| Menu items | 34 | 8, menu 12 |
| Right-click and Recent menus | 238 to 420 wide | 12 |
| Command-list search / rows | 54 / 40 | 10, panel 16 |
| Shortcut sheet | up to 900 wide | 18 |
| Toast, drop-down list panel | - | 12 |
| Notice | - | 10 |
| Tooltips | - | 8 |
| Keycaps | text plus padding 6,4,6,3 and a 1 px bottom edge | 6 |
| Status bar | 44 | - |
| Results sheet | fills the lower part | 22 at the top |
| Activity bar | 6 high, 90 wide | 3 |

Spacing: 16 px window margin, 12 px between fields and buttons in a row, 8 px between chips, 18 px above and 10 px below a section rule.

**Pills must use exactly half their height as the corner radius.** WPF scales an oversized radius on each side separately, so `CornerRadius="999"` draws an ellipse rather than a pill. Give pill shapes a fixed `MinHeight` and half of it as the radius; focus rings and halos follow the same rule (`FocusRingPill` uses 16 for the ring and 20 for the halo 4 px outside it).

## 6. Components and states

Every control below covers default, hover, pressed, keyboard focus, and disabled. Fields also cover invalid and placeholder states.

- **Buttons** (implicit `Button` style): Overlay fill, a faint edge (`ButtonEdgeBrush`), radius 10, at least 38 high, 15 px side padding and a 12 px gap after, icon before the label. Hover: Hover fill; pressed: Pressed fill; disabled: 0.42 opacity. The `FocusRing` style draws a 1.5 px orange ring with a 4 px halo.
- **`PrimaryButton`**: the accent gradient with a soft glow below it, `OnAccentBrush` SemiBold text. Use one per row of fields, for that row's main read-only action. Disabled, it drops the gradient and glow: Overlay fill with Faint text. In High Contrast it is replaced by the plain button style.
- **`GhostButton`**: no fill or edge until hovered. Used for Export Results, Clear Results, Close in the status bar, and the shortcut sheet's Close.
- **`FieldInlineButton`**: a small muted button inside the right end of a field (the Endpoint target's Recent button). The field keeps 108 px of right padding for it.
- **`CaptionButton`, `CaptionCloseButton`**: minimize, maximize or restore, and close in the title bar. They are not tab stops; Alt+Space opens the same commands. Close turns Windows red on hover.
- **`CommandsButton`**: the outlined Commands button with its Ctrl+K keycap at the right of the tab row. It is the workspace `TabControl`'s `Tag`.
- **Text fields** (implicit `TextBox` style): Base fill, Line edge, radius 10, 14 px text. Focus: orange ring and halo. Invalid (`Validation.HasError`): 2 px red ring and red halo. Disabled: transparent fill, Stroke edge, Faint text. `Tag`, when set, is a placeholder in Faint shown while the field is empty. The template must not bind the `PART_ContentHost` margin to `Padding`: WPF already applies `Padding` inside the content host, and binding it again doubles it (typed text would start to the right of the placeholder).
- **Password fields** (implicit `PasswordBox` style, 0.22.0): the text-field look, focus ring, invalid ring, and disabled state, with no placeholder (a `PasswordBox` has no text to test). Used only for the Tanium API token. The controller reads `SecurePassword`, which returns a new copy on every read; dispose each copy, and never read `Password`.
- **`PaletteSearchBox`**: the command-list search field, with no box of its own and 16 px text.
- **Drop-down lists** (implicit `ComboBox` style): look like text fields with a muted chevron; the list opens on Overlay with 34 px items.
- **Chips** (implicit `CheckBox` style): a 32 px pill with a Line edge and a 14 px box, 8 px apart. Hover: Hover fill. Checked: `ChipOnBrush` fill, `ChipLineBrush` edge, and the gradient in the box; checked and hovered, the edge turns solid orange. Disabled: transparent fill, Stroke edge and box, Faint text (a disabled checked box is filled with Stroke).
- **Workspace tabs** (`WorkspaceTabs`, implicit `TabItem` style): icon and label in a pill track. Selected: `TabOnBrush` with an orange edge, amber icon. The tab whose action is running shows a breathing orange dot. The controller marks that tab with `AutomationProperties.ItemStatus` "Running", which also tells screen readers. The parked DRA and Tanium tabs are dimmed while disabled.
- **Result views** (`ResultTabs`, `SegmentTab`): Table, JSON, and Session History as a segmented control, then the summary line and the result commands (the `TabControl`'s `Tag`).
- **Tables** (implicit `DataGrid` styles): Base body, radius 12, an Overlay header strip 34 high, 38 px rows, faint row lines and alternate rows. The selected row gets `SelectionBrush` and a 3 px orange left edge; a focused cell gets a thin ring (`FocusRingCell`). Long text is trimmed with an ellipsis and the full value in a tooltip (`TrimmedCellText`); names and IDs use `MonoCellText`; status words use `StatusCell` (section 7).
- **Field error line** (`FieldError`): an alert icon and the reason in red, under the row that holds the rejected field. The field's label turns red too. All of it clears as soon as the field is edited. Field rows are `Grid`s with labels in row 0, fields in row 1, and one error line in row 2: a `ContentControl` with `Style="{StaticResource FieldError}"` and `Tag="FieldError"`. The message spans from the field's column to the end of the row, starting further left when that space is under 280 px.
- **`Notice`**: a tinted note with an amber alert icon, used for standing cautions on some tabs.
- **`Keycap`**: a key name on Overlay with a dark bottom edge.
- **`SectionRule`**: a muted heading followed by a Stroke line.
- **`ActivityBar`**: a 90x6 track with a 36 px gradient sweep while an action runs; it stands still in the middle when Windows animations are off.
- **Menus and tooltips**: Overlay panels with `PanelEdgeBrush`, radius 12 (menus) or 8 (tooltips), and `PanelShadowEffect`. Menu items are 34 high with an icon and an optional keycap. Context menus are at least 238 and at most 420 px wide. A recent computer name longer than that ends in an ellipsis, and its menu item shows the full name in a tooltip.
- **Command list** (Ctrl+K): a `RisePanel` up to 620 wide over the scrim. Search at the top, grouped rows (`PaletteItem`, `PaletteItemTemplate`, `PaletteGroupHeaderTemplate`), and a footer with the keys. The selected row gets Hover fill and a 2 px orange left edge. Rows are not focusable: keyboard focus stays in the search field, and Up and Down move the selection. A hovered row uses `ItemHoverTextBrush` and `ItemHoverMutedBrush`, like the selected row, so its text keeps its contrast in High Contrast themes. While nothing matches, `CommandPaletteEmptyText` explains what the list holds.
- **Shortcut sheet** (F1): a `RisePanel` up to 900 wide with three columns: Everywhere, This tab, and Results. Rows (`ShortcutRowTemplate`) wrap long labels onto a second line, and new shortcuts carry an amber "new".
- **Empty state**: under the table header, "Run an action to see results here" with three `EmptyTip` pills. KNAT swaps the text when a run returns no rows (`$resetEmptyState`).
- **Toast**: a short Overlay panel above the right end of the status bar, such as "Copied" with the copied value in Consolas. It stays 2 seconds, does not take focus, and is read by screen readers.
- **Status bar**: Raised, 44 high. A dot coloured by the last outcome, the message with the action name in bold, then Cancel (with its Esc keycap) while a cancellable action runs, and Close.
- **Title bar**: drawn by KNAT through `WindowChrome` (caption 38 high). Drag to move, double-click to maximize, Alt+Space for the window menu. Interactive parts set `WindowChrome.IsHitTestVisibleInChrome`.
- **Grip** (`ResultSplitter`): an 18 px strip over the top of the results sheet with a 44x4 handle. Drag it, or focus it and use the arrow keys (20 px a step).

## 7. Status tones, pills, and names

`$writeStatus <text> -Tone <Ok|Warn|Bad> -Lead <action name>` sets the status text, makes the lead bold, and stores the tone in `StatusText.Tag`, which colours the dot:

| Tone | Used for |
|---|---|
| `Ok` | An action completed; an export was written |
| `Warn` | Input rejected; an action cancelled; a DRA confirmation phrase mismatch; the clipboard could not be opened |
| `Bad` | An action failed; a result could not be applied; an export failed; the DRA installer launch failed |
| none | Ready, running, and other plain messages (grey dot) |

Status pills (`StatusCell`) colour a cell's text by its exact value:

- Green (`Ok`): Running, Completed, OK, Available, Healthy, Succeeded, Success, Passed.
- Amber (`Warn`): StopPending, StartPending, ContinuePending, PausePending, Pending, Warning, AttentionRequired, Rejected, Incomplete, CompletedWithErrors, Interrupted, CancellationRequested, Cancelling.
- Red (`Bad`): Failed, Critical, Error.
- Neutral (Overlay with Muted text): every other value.

A column gets pills when its header is Status, State, or Severity, or ends in "State". These columns use Consolas: Name, ComputerName, SamAccountName, DistinguishedName, DNSHostName, UserPrincipalName, OperationId, ObjectGUID, ObjectSid, and SID. Both lists are applied when the Table view generates its columns; add new values to the `StatusCell` triggers in the XAML and new column names to the controller's column handler.

## 8. Keyboard

| Where | Keys | Does |
|---|---|---|
| Everywhere | Ctrl+K | Command list (press again to close) |
| | F1 | Shortcut sheet for the current tab (press again to close) |
| | Ctrl+1 to Ctrl+9 (number pad too) | Go to that tab. Disabled tabs are skipped, so with DRA and Tanium parked the sheet shows Ctrl+1 to Ctrl+7 |
| | Esc | Close the open overlay; otherwise the focused control uses it (an open drop-down or menu closes); otherwise stop a cancellable read-only run |
| | Tab, Shift+Tab | Next or previous control, in reading order |
| | Arrow keys on the grip | Resize the workspace and the results |
| A tab | Alt + underlined letter | Press that button |
| | Enter in a query field | Run that field's read-only action, never a write or submit action |
| | Alt+Down in the Endpoint or Health target field | Recent targets |
| Results | Alt+E, Alt+L | Export Results, Clear Results |
| | Ctrl+C | Copy the selected rows |
| | Right-click or the Menu key on a cell | Copy value, Copy row, Copy selected rows, Export Results |
| | Ctrl+Tab | Next result view |

Rules:

- **Access keys** come from an underscore in a button's content (`_Run Inventory`). `$describeButton` reads the label, the key, and the icon, so the command list and the shortcut sheet stay in step with the buttons.
- **The command list** shows recent targets ("Recent targets" group; choosing one fills the Endpoint target), the current tab's enabled actions ("This tab"), and every enabled tab ("Go to", Ctrl+number). Actions come only from the read-only allow-list `$paletteActions`; write and submit actions are never listed. Choosing an action raises that button's Click event only when the button is enabled, so the same handler, validation, and confirmation run. Every word typed must appear in an item's title or detail.
- **The shortcut sheet** lists Everywhere and Results from fixed rows and builds This tab from the tab's buttons, its Enter-to-run fields ("Run Inventory from Optional filter or Days"), and the recent-targets key. Mark shortcuts added in a release with "new" (`$newShortcut`) and remove the mark in the next release.
- **Recent targets** hold at most 8 computers, newest first, without duplicates (case is ignored). The local alias `.` is not recorded. A target is recorded when an action that uses it runs. The list lives only as long as the window.
- **Overlays** remember the focused control, move focus into the overlay, keep Tab inside it, stop Alt access keys from pressing buttons behind them (Alt+F4 and Alt+Space still work), close on Esc or a click on the scrim, and give focus back on close.
- **Esc order.** The window's `PreviewKeyDown` (tunneling) handler closes an open overlay first. Otherwise the focused control gets the key, so an open drop-down closes. Only then does the window's bubbling `KeyDown` handler cancel the run, and only when the running action can be cancelled; during a run that cannot be cancelled, Esc is left to the controls.

## 9. Accessibility

- Every input and button has an accessible name (`AutomationProperties.Name`); keep it in step with the visible label. WPF exposes a button's access key from its label; the Commands button also sets `AutomationProperties.AcceleratorKey` for Ctrl+K.
- `StatusText`, `ToastText`, and `CommandPaletteEmptyText` are live regions (`AutomationProperties.LiveSetting`). WPF does not announce a change by itself: after changing their text, call `& $announce <element>` (`$writeStatus` does this when it is given a tone). `StatusText` has no fixed `AutomationProperties.Name` (its `HelpText` is "Status"), so screen readers announce the status text itself; do not give a live region a fixed name, or that name is read instead of the text. This works under PowerShell 7. Under Windows PowerShell 5.1, WPF runs in legacy accessibility mode and still does not raise `LiveRegionChanged`, so the status change is not announced there. The field error line also sets `LiveSetting`, but a rejection is announced through the status text, and the rejected field takes focus with the reason as its help text.
- Focus is always visible: a 1.5 px ring with a 4 px halo (2 px ring, no halo, in High Contrast). Do not set `FocusVisualStyle` to `{x:Null}` on anything focusable unless its template draws its own ring.
- Never rely on colour alone. Status has words and a dot; rejected input has a text reason; the selected row has an edge as well as a fill.
- Controls are 30 to 42 px high and keep their hit areas when trimmed.
- High Contrast, reduced motion, and display scaling are covered in sections 10 to 12.

## 10. High Contrast

KNAT reads `SystemParameters.HighContrast` once at launch; turning a contrast theme on or off needs a restart. In a contrast theme the controller's High Contrast block:

1. Replaces `PrimaryButton` with the plain button style.
2. Sets each theme brush to a system brush:

| System brush | Theme keys (each followed by `Brush`) |
|---|---|
| `WindowBrush` | Canvas, Base, Raised, Overlay, Hover, Pressed, OkBack, WarnBack, BadBack, ChipOn |
| `WindowTextBrush` | Text, Muted, Ok, Warn, Bad, Stroke, Line, PanelEdge, ButtonEdge, GhostEdge, Hairline, TrackEdge, TableEdge, PillLine, NoticeLine, ChipLine, WindowEdge, ChipBoxOn, Logo, Caret, TabBusy |
| `GrayTextBrush` | Faint |
| `HighlightBrush` | Accent, AccentLight, AccentRose, AccentGradient, Selection, ItemHover, TabOn, SegmentOn, CaptionCloseHover |
| `HighlightTextBrush` | OnAccent, SelectionText, ItemHoverText, ItemHoverMuted, TabOnText, TabOnIcon, SegmentOnText, TabBusyOn, CaptionCloseHoverText |
| `HotTrackBrush` | Focus, ButtonHoverEdge |

3. Makes these transparent: FocusHalo, BadHalo, Scrim, GlowWarm, GlowRose, TabOnEdge, SegmentOnEdge, RowLine, AltRow, KeycapEdge, TabBusyHalo, PrimaryGlow, PrimaryHoverSheen, PrimaryPressedSheen, SheetShadow.
4. Sets `FocusRingThickness` to 2, `WindowEdgeThickness` to 1, and `PanelShadowEffect` to `$null`.

The XAML adds what the map cannot: a pill in a selected row is drawn as an outline in the row's highlight colours (a `MultiDataTrigger` on `SystemParameters.HighContrast` in `StatusCell`), and the sheet, status bar, and tab track get WindowText edges through `WindowEdgeBrush` and `TrackEdgeBrush`.

Rules:

- **Every new brush key goes into the map or the transparent list.** A key that is missing keeps its dark colour in a contrast theme.
- **Store plain values.** Create anything you put in `$window.Resources` with `[Type]::new(...)` or take it from a static property. `New-Object` output and pipeline output reach the dictionary wrapped in a PSObject, and every `DynamicResource` that reads them fails ("'1,1,1,1' is not a valid value for property 'BorderThickness'").
- **Check light and dark contrast themes.** Contrast themes can be light (white window) or dark (black window); both must work.

## 11. Motion

| What | Motion | Duration |
|---|---|---|
| Command list, shortcut sheet (`RisePanel`) | Fade in and rise 6 px | 140 ms |
| Overlays and toast closing (`$hideLayer`) | Fade out | 100 ms |
| Toast | Stays, then hides | 2 s |
| Busy dot on a tab | Breathes (scale 1.31, opacity 0.31), back and forth | 0.7 s each way, while running |
| Activity bar | Sweeps left to right | 1.2 s, repeating while running |

- Motion runs only while Windows animation effects are on: XAML triggers check `SystemParameters.ClientAreaAnimation`, and the controller reads it once into `$animate`. With effects off, overlays appear and disappear at once, the dot is still, and the activity bar rests in the middle.
- Motion is short and interruptible. Reopening an overlay while it fades out brings it back at full opacity and hit-testing.
- Only "busy" repeats. Nothing else loops, bounces, or moves to attract attention.
- **A storyboard cannot animate a transform written inside a `ControlTemplate`**: WPF freezes and shares it, and the action fails with "Cannot animate '(0).(1)' on an immutable object instance". Give the animated element its transform through a `Setter` in its own `Style` (see the busy dot and the activity bar).

## 12. Layout and scaling

- **Window size.** On launch the window fits the screen's work area: minimum 800x560 (or the work area if smaller), default 1240x860, and at most the work area less 24 px. Window size and the grip position are not saved.
- **Maximized**, Windows pushes the frame 8 px past each screen edge, so the content steps in by 8 px and the draggable caption strip is 30 px high.
- **Tabs** scroll: each tab is a `ScrollViewer` whose first child is a grid at least 700 wide and as wide as the viewport. Keep that pattern for new tabs, so wide windows stretch and narrow ones scroll.
- **Workspace and results** split 11 to 9 (each at least 150 high), resizable with the grip.
- **Tab bar**: the 3 px gap between workspace tabs is a margin on the `Chip` border inside the `TabItem` template, and `FocusRingWorkspaceTab` leaves the same gap. Never set `Margin` on a `TabItem` or in a `TabItem` style: `TabPanel` takes it off the item's slot twice, which clipped the right edge of the selected chip before 0.21.1 (`Gui.Tests.ps1` checks this). Since 0.22.0 the nine tabs and the Commands button need a window about 1330 DIP wide with Tanium parked ("Tanium (Parked)" is 139 DIP) and about 1280 with it open ("Tanium" is 89 DIP); the eight tabs of 0.21 fit in about 1100. Narrower windows, including the 1240 default, wrap the tabs onto two rows, and WPF's `TabPanel` moves the row with the selected tab next to the content (as in 0.20.0). Measured tab widths (100 percent): Endpoint 100, Health 86, Directory Search 142, Directory Tools 133, Directory Reports 148, Diagnostics 114, Operations 111, DRA (Parked) 124, Tanium (Parked) 139; Commands 162.
- **Checked sizes** (0.21.0): 1240x860 at 100 percent; 1240x792 at 125 percent and 1240x648 at 150 percent (the launch sizes on a 1920x1080 screen); 720x860 at 200 percent (a narrow screen below the 800 minimum, where tabs wrap and the workspace scrolls sideways); maximized at 200 percent.
- The window sets `UseLayoutRounding`, and borders and edges set `SnapsToDevicePixels`, so lines stay sharp at 125 and 150 percent. Keep both.

## 13. Controller hooks

UI helpers added in 0.21.0, all inside `Show-KNATMainWindowCore`. They only read and change WPF state; none starts an action except `$runPaletteItem`, which raises an enabled button's Click event.

| Helper | Purpose |
|---|---|
| `$setLeadText` | Writes a TextBlock's text with a bold lead (the action name) |
| `$announce` | Asks screen readers to read a live region again |
| `$resetEmptyState` | Restores the empty-state text (first launch or no rows) |
| `$getFieldParts` | Finds a field's label, row, and error line for inline errors |
| `$rememberTarget` | Adds a computer to the session's recent targets |
| `$focusLater` | Focuses an element after the window settles |
| `$showLayer`, `$hideLayer` | Show or hide an overlay or the toast, fading only when `$animate` is true |
| `$showToast` | Shows the toast for 2 seconds and announces it |
| `$copyToClipboard` | Puts text on the clipboard, shows the toast, reports failure in the status bar |
| `$findCell`, `$getCellText` | Find the table cell under the pointer or focus and read its shown text |
| `$useRecentTarget`, `$fillRecentMenu` | Build the Recent menu and fill the target field from it |
| `$openOverlay`, `$closeOverlay` | Open or close the command list or shortcut sheet, keeping focus |
| `$describeButton`, `$getOwningTab` | Read a button's label, access key, and icon; find an element's tab |
| `$buildPaletteItems`, `$refreshPalette`, `$runPaletteItem`, `$openPalette` | The command list |
| `$newShortcut`, `$openShortcutSheet` | The shortcut sheet |

Original helpers changed only in UI ways: `$writeStatus` takes `-Tone` and `-Lead`; `$setResults` takes `-Lead`; `$markInvalid` and `$clearInvalid` also fill and clear the error line and the label colour; the busy state also sets the running tab's `ItemStatus` and the activity bar; status calls pass a tone. `$uiControlNames` lists the elements added in 0.21.0, and the High Contrast block and `$animate` sit after the work-area clamp.

0.22.0 adds the Tanium helpers (`$getTaniumToken`, `$checkTaniumToken`, `$getTaniumCertificate`, `$newTaniumVariables`, `$getTaniumPayload`, `$applyTaniumOutcome`, `$refreshTaniumTokenState`, `$showTaniumSetupStatus`, `$refreshTaniumControls`, `$fillTaniumCertificates`, `$startTaniumTokenSave`, `$startTaniumQuestionWait`) and one hook in `$completeAction`: an `OnComplete` callback may put a script block in `$state.ChainedAction`, which runs once after the busy state is left. Test Connection uses it to save a remembered token, and Ask Live Question uses it to start the cancellable answer wait.

Rules for new hooks: keep them in the controller next to related helpers; never call an action command from a UI helper; respect `$animate` for anything that moves; add new element names to `$uiControlNames`; and say in the change report that a hook was needed.

## 14. WPF and PowerShell pitfalls

- A storyboard cannot animate a transform declared inside a template; use a Style setter (section 11).
- Values stored in a resource dictionary from PowerShell must be plain: use `[Type]::new()` (section 10).
- `CornerRadius` larger than half the height draws an ellipse; use half the height (section 5).
- A `TextBox` template must not bind the `PART_ContentHost` margin to `Padding` (section 6).
- In a `DataTemplate`, a named `Run` can be the target of a trigger `Setter`; use that to add optional inline text such as "new".
- WPF shows keyboard focus visuals only after real keyboard input; a script that calls `Focus()` will not show the `FocusVisualStyle` ring.
- `DataGrid` creates rows only when they are in view. Call `ScrollIntoView`, let the dispatcher run, then read the row container.
- PowerShell 5.1: no `?:`, `??`, `?.`, `&&`, or `||`; `[Type]::new()` is fine. Under `Set-StrictMode -Version Latest`, reading a property that does not exist throws, so test with `$object.PSObject.Properties['Name']` first.
- `pwsh -File script.ps1 -List a,b` passes `a,b` as one string; split it inside the script. A value that starts with a dash can be read as a parameter name (`-max` matched `-Maximize`).
- Line-ending checks: Git Bash `grep` and `awk` hide carriage returns; count `\r\n` with Python or PowerShell instead.
- Under strict mode, dot access to a missing key of an ordered dictionary (the effective configuration) throws, for example `$c.Tanium.api.enabled` when `api` is absent. Read optional settings through a helper that uses the indexer (`Get-KNATTaniumApiSettings`).
- `PasswordBox.SecurePassword` hands out a new `SecureString` each time; dispose every copy, and clear the box when the window closes.

## 15. Verifying a UI change

Run these before reporting a change, in both Windows PowerShell 5.1 and PowerShell 7 where a host is named:

1. **Files**: ASCII, CRLF, no BOM, no stray LF. For example, in Python: `b = open(p, 'rb').read(); b.count(b'\r\n'), b.count(b'\n') - b.count(b'\r\n'), any(c > 127 for c in b), b[:3] == b'\xef\xbb\xbf'`.
2. **Parse**: `[System.Management.Automation.Language.Parser]::ParseFile(<path>, [ref]$null, [ref]$errors)` reports no errors in both hosts.
3. **Load**: `.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru` returns a session whose `ModeState` is `Ready`, in both hosts (the same check as `Start-KNAT -Mode Gui -NoGuiShow`).
4. **Tests**: `Tests\Invoke-KNATAllSelfTests.ps1` (170 PASS messages: 158 foundation and 12 runtime) and `Invoke-Pester -Path '.\Tests\Unit'` with Pester 3.4.0 (468 tests in 0.21.1; the GUI subset is `Tests\Unit\Gui*.Tests.ps1`). Both run live read-only inventory queries of the local computer. On the 0.21.0 build machine, where BitLocker is turned off, the live BitLocker status query failed for 0.20.0 and 0.21.0: the foundation self-test stopped at that check, and one Pester test, "collects BitLocker status without recovery information", failed. Since 0.21.1 the query completes on that machine. If a live query fails, compare with the previous release on the same machine, and report such failures as environmental.
5. **Harness**: `..\dev-tools\gui-harness.ps1 -PackageRoot <tree> -OutputPath <json>`, run with `-STA` in both hosts. `dev-tools` sits beside the source trees and is not part of the package. The harness drives the real window with synthetic local operation records; its only live query is Computer Summary of the local computer (`.`). Its three Summary steps run that query for real (read-only), and each run leaves two completed operation records in `Documents\KNAT\Operations`. Skip or change those steps when your rules allow only offline tests.
6. **Look at the window.** Judge the window only from PrintWindow or `RenderTargetBitmap` captures of KNAT's own window, never from a mock-up. Capture at least: first launch, after a run, running, failed, rejected input, copy menu and toast, recent menu, command list (with results and with no match), shortcut sheet, maximized, a narrow window, and a light and a dark contrast simulation. Do this at 100, 125, and 150 percent, and look at every image.

How the 0.21.0 captures were made, with a temporary scratch script that is not part of the package:

- Import the module, hook the window's `ContentRendered` from inside the module scope (`& (Get-Module KNAT) { ... }`) so the script sees the controller's variables, and start `Show-KNATMainWindowCore` as usual.
- Block real input while the script drives the window: `[System.Windows.Input.InputManager]::Current.add_PreProcessInput(...)` and cancel key, text, mouse button, and wheel events. Remove the handler at the end.
- Stage states with the controller's own helpers and synthetic rows (for example `& $setResults ...`, `& $writeStatus ... -Tone Warn`), never by running a real action against another computer.
- Capture with `RenderTargetBitmap` at `96 * scale` DPI and save as PNG. Menus and tooltips are separate popups: render each popup's child and draw it at its screen offset.
- A screen smaller than the window caps the window size. In the scratch script only, add an `HwndSource` hook for `WM_GETMINMAXINFO` (0x0024) that raises the maximum track size (`Marshal.WriteInt32` at offsets 32 and 36), then set `Width` and `Height`.
- Simulate High Contrast without changing a system setting: take the text of the controller's High Contrast block, replace `[Windows.SystemColors]::$systemBrushName` with a lookup in a test palette (or keep the system colours for a light theme), and dot-source it against the loaded window. Build the palette brushes with `[System.Windows.Media.SolidColorBrush]::new(...)`.
- The Windows session must be connected. In a disconnected remote session, `RenderTargetBitmap` draws nothing, even for a plain `DrawingVisual`. Check with `qwinsta` (the session shows `Active`, not `Disc`).

Some things cannot be scripted and need a person at the machine: keyboard focus rings on chips and buttons after pressing Tab, snap layouts, and a real High Contrast theme.

## 16. Where the build differs from the board

- In High Contrast the primary button uses the plain button style (kept from 0.20.0) instead of a highlighted gradient.
- The board fades long cell text at the right edge; the window trims with an ellipsis and shows the full value in a tooltip.
- There is no Windows 11 snap-layout flyout on the maximize button, because KNAT draws its own caption buttons.
- The tab row wraps onto two rows below about 1330 DIP (1280 with Tanium open), which includes the 1240 default window; the board shows one row.
- Maximized, the draggable caption strip is 30 px instead of 38.
- Pills use half their height as the radius (WPF cannot reproduce CSS `border-radius: 999px`).

## 17. Recipes

**Add a colour.** Add a `SolidColorBrush` key in the right group at the top of `MainWindow.xaml` with a comment on its use. Read it with `{DynamicResource ...}`. Add it to the High Contrast map or the transparent list. Measure its contrast against every surface it sits on and add the pair to section 4.

**Add a button.** Use the implicit style, or `PrimaryButton` only if it is the row's main read-only action. Put an icon `Path` before the label, an underscore before the access key, and set `AutomationProperties.Name`. For a read-only action that belongs in the command list, add its name to `$paletteActions`; never add a write or submit action. The shortcut sheet picks up its access key from the tab.

**Add a field.** Put it in a field-row `Grid`: its `FieldLabel` text in row 0 and the control in row 1 of the same column, with the row's one `FieldError` line in row 2. `$getFieldParts` finds the label and the error line from there (it climbs at most three parents). Set `AutomationProperties.Name`, `Tag` for a placeholder, and `MonoFont` for names, IDs, and paths. Reject input only through the existing path: `& $failInput <control> <message>` in the input helper the action's prepare step runs (such as `$getTarget`); `$rejectInput` then shows the error line, the red label, and the Warn status.

**Add a tab.** Give the `TabItem` a `Header` and an icon `Geometry` in `Tag`, and use the `ScrollViewer` plus 700-minimum grid pattern. Ctrl+number and the command list follow the tab order, and Ctrl+number stops at 9. A gated tab ships disabled with "(Parked)" in its header and `IconPause` (DRA, Tanium); the controller renames it and swaps the icon only when its gate is the Boolean `true`. Measure the tab row again (section 12): each tab adds 90 to 150 DIP.

**Add a status word.** Add a `DataTrigger` to `StatusCell` in the right colour group and list the word in section 7.

**Add an overlay.** Use a `RisePanel` over a scrim, open and close it with `$openOverlay` and `$closeOverlay`, name its parts in `$uiControlNames`, make sure Esc closes it and focus returns, and capture it in every scale and contrast check.

## 18. History

- 0.21.0: guide created with the Ember build, after the elimination test.
- 0.21.1: Esc order (overlay, then the focused control, then cancel of a cancellable run), `StatusText` announced by its text, context-menu widths (238 to 420) with trimmed recent names, and command-list rows that do not take focus and use the hover text colors.
- 0.22.0: Tanium tab (parked by default), implicit `PasswordBox` style, `IconNodes`, Ctrl+9, `$state.ChainedAction`, and the nine-tab row that wraps at the 1240 default.
