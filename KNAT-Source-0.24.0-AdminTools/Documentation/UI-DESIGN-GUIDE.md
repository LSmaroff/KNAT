# KNAT UI design guide (0.23.0 "Indigo Beacon")

This guide is for anyone, person or AI session, who changes the KNAT WPF window. It records the look that was chosen, the rules behind it, every theme key, how each control behaves in each state, the controller hooks that drive the UI, and how to check a change. Read it before editing `Source\KNAT\UI\MainWindow.xaml` or the UI parts of `Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1`.

When this guide and the XAML disagree, the XAML is the source of truth: fix the guide in the same change.

## 1. Ground rules

- **UI only.** Change layout, styling, copy, interaction, accessibility, and visual feedback. Do not change admin logic, the AD, network, or PowerShell commands, their parameters, data handling, validation rules, confirmations, the admin-account rule, or the DRA and Tanium gating. If a UI change needs a hook in the controller, keep it minimal and say so in the change report.
- **Never run a real admin action while testing.** No AD, network device, GPO, user-account, or remote-host changes, and never enter credentials. Since 0.23.0 the Endpoint page has fix buttons that change a computer (section 6): never press one against a real endpoint while testing, and never run a restart, shut down, or log off for real. Test read-only or offline states, or a temporary mock that is deleted before you finish. Ship no test code.
- **Back up before editing.** Copy the file to `<name>.original.<ext>` beside it, or outside the tree, and record its SHA-256 in the change report.
- **Keep every existing `x:Name`, tab header, and confirmation.** The controller looks names up at launch and stops with "The KNAT main-window control '...' was not found" when one is missing. A new control that an action reads or presses goes in `$requiredControls`; a new UI-only element goes in `$uiControlNames`.
- **No compiled code or P/Invoke for the UI.** The UI files load the WPF assemblies with `Add-Type -AssemblyName` and nothing else. (The module's one P/Invoke definition, `Private\Inventory\Initialize-KNATWtsApi.ps1`, is not UI code.) Temporary tools outside the package may use them.
- **Do not change system settings to test.** Never switch on a High Contrast theme or change animation or scaling settings on the machine; simulate them (section 15).
- **Keep everything local.** The tool carries USAF and Kirtland naming. Do not publish the window, screenshots, or mock-ups online.
- **File format.** `.ps1`, `.psd1`, `.xaml`, and `.md` files are ASCII with CRLF line endings and no BOM (`foundation-file-inventory.json` is LF). Write other characters as `[char]0x00B7` in PowerShell and `&#x00B7;` in XAML.
- **Both hosts.** The module runs under Windows PowerShell 5.1 and PowerShell 7 with `Set-StrictMode -Version Latest`. Do not use `?:`, `??`, `?.`, `&&`, or `||`.

## 2. The chosen look

The user picked the look in the Design Arena on 2026-12-14, after 90 picks over five rounds and a setting-by-setting fine-tune. It replaced the 0.21.0 "Ember" look. The record of that choice is the handoff folder `UI UX Dev\design-arena\sessions\knat-demo\handoff\` in the Documents folder of the build machine. It is not part of the package and must stay local:

| File | What it is |
|---|---|
| `KNAT-UI-SPEC.md` | The spec: tokens, measured contrast, type, sizes, layout, and the rules that still apply |
| `reference.png`, `reference@2x.png` | The chosen design at 1200x760. The arena drew the Endpoint tab as it was then (a Services inventory) with demo values |
| `reference.html`, `measurements.json`, `tokens.json` | The same render as a page, the position and style of every element, and the arena's tokens |
| `contour.svg`, `icons.svg` | The six contour paths and the arena's icon set |

What the user asked for, from the spec:

- Compact and dense: the data is the main focus and takes most of the window.
- No status bar.
- A central search and command bar at the top.
- Slightly rounded corners: round was too soft, square too sharp.
- A graphic background: a colour mesh and contour lines.
- Results grouped by status as a tree, and ring gauges for the key numbers.
- Vivid colour: a magenta-to-violet-to-indigo gradient on near-black with an indigo tint, used boldly.
- Corbel text, a heavy display face, duotone icons, a gradient primary button, a plain title bar.

The layout is not the arena's. The user decided for 0.23.0: the window is endpoint-first (type or pick a computer, connect, and work on that computer's page), the Endpoint page is a set of action tiles, Health is a tile, the three directory tabs became one Active Directory tab, Diagnostics left the tab row, and the status messages moved to the line above the results. Section 16 lists where the build differs from the reference picture.

The rules that follow from the choice:

- **Data first.** Controls are 28 high with 8 px gaps. The gauge row takes no space when it has nothing to show.
- **Raised panels on a lit background.** The gauges, the workspace, and the results are `Panel`s (Raised fill, radius 6, a 1 px top highlight, one deep shadow). The command bar is a Raised surface of its own (radius 8); the tab row sits on the background itself.
- **One primary action per row.** The gradient (`PrimaryButton`) marks the main read-only action of a row of fields; every other button is the plain Overlay button. A fix button is never a primary button.
- **Colour means something.** The accent marks the primary action, focus, the selected tab's marker, the active segment, the page heading, a checked switch, and icons. The four series colours appear only on gauge rings. Green, amber, and red appear only for status. Everything else is indigo-tinted neutral.
- **Slightly rounded.** Controls 4, panels 6, the command bar 8.

## 3. Where things are

`MainWindow.xaml`, top to bottom:

1. Theme tokens: surfaces, lines, text, accent, status, selection, focus, the two top glows, the popup shadow, fonts (section 4).
2. Icons: `Geometry` resources on a 24-unit grid, drawn at 16 px by the `Icon` style (stroke), `IconDuo` (stroke over a soft accent fill), or `IconFilled`.
3. Focus and text styles: `FocusRing`, `FocusRingPill`, `FocusRingTab`, `FocusRingWorkspaceTab`, `FocusRingCell`, `FieldLabel`, `HintText`, `PageHeading`, `PageSubtitle`, `BodyMuted`, `Keycap`, `SectionRule`, `Notice`, `RisePanel`.
4. Controls: buttons, text fields, password fields, the command bar's text box, drop-down lists.
5. The "Indigo Beacon additions (0.23.0)" block: the new brushes (`IconFillBrush` to `GlowVioletBrush`), the new icons, `DeepShadowEffect`, `PanelShadow`, `Panel`, `Tile`, `TileSmall`, `ToneText`, `GaugeTemplate`, `FactText`, `ResultGroupToggle`, `ResultGroupItem`, and the switch (the implicit `CheckBox` style).
6. Tabs (`WorkspaceTabs`, the implicit `TabItem` style), segmented views (`ResultTabs`, `SegmentTab`), scroll bars, tables, cell text, status pills, the field error line, the activity bar, menus, tooltips, command-list rows, shortcut rows, empty-state tips.
7. The window: frame, background (three glows and `ContourLayer`), title bar, `CommandBar`, the workspace `TabControl` with the gauge row in its `Tag` and the six tabs, the grip, the results panel, the toast, the command list overlay, and the shortcut sheet overlay.

`Show-KNATMainWindowCore.ps1`: `$requiredControls` and `$uiControlNames`, the work-area clamp, the High Contrast block, the `$animate` flag, the DRA and Tanium gates, the status and result helpers (`$writeStatus`, `$setResults`), the "Endpoint page (0.23.0)" block, the action handlers, and then the UI helpers listed in section 13. Action handlers, validation, and the background worker are described in `Documentation\DEVELOPMENT.md`. The commands behind the fix buttons are described in `Documentation\ENDPOINT-ACTIONS.md`.

## 4. Theme tokens

Every colour is a resource. Controls read brushes, thicknesses, and the two shadow effects with `{DynamicResource ...}` so the High Contrast block can replace them at launch. Use `{StaticResource ...}` only for styles, templates, fonts, and icons. Never write a colour value directly on a control (`Transparent` is fine); `GuiEndpoint.Tests.ps1` fails when the window body holds a literal colour.

Eight keys are kept from Ember but no control reads them in 0.23.0: `TrackEdgeBrush`, `AltRowBrush`, `AccentRoseBrush`, `ChipOnBrush`, `TabOnBrush`, `TabOnEdgeBrush`, `SegmentOnEdgeBrush`, and `SheetShadowBrush`. They are still in the High Contrast block.

### Surfaces, lines, and text

| Key | Value | Use |
|---|---|---|
| `CanvasBrush` | `#0B0A19` | Window background, under the glows and the contour lines |
| `BaseBrush` | `#111120` | Field fills, the segmented-control track, the JSON view |
| `RaisedBrush` | `#181728` | Panels (gauges, workspace, results) and the command bar |
| `OverlayBrush` | `#202031` | Buttons, result group headers, the table header strip, menus, tooltips, the command list, the shortcut sheet, the toast, keycaps, tips, the off switch, the neutral pill, the activity bar track |
| `HoverBrush` | `#29283A` | Hovered buttons, tiles, tabs, table rows, group headers |
| `PressedBrush` | `#302F41` | Pressed buttons and tiles |
| `StrokeBrush` | `#393A4C` | Decorative lines: tab separators, tree connectors, section rules, scroll thumbs, the grip, disabled field and switch edges |
| `LineBrush` | `#65657A` | Edges of fields, drop-down lists, the command bar, and the off switch (3:1 on Canvas, Base, and Raised; not on Overlay) |
| `PanelEdgeBrush` | `#12FFFFFF` | Edge of menus, tooltips, drop-down panels, the command list, the shortcut sheet, the toast |
| `ButtonEdgeBrush` | `#12FFFFFF` | Button and tile edges |
| `ButtonHoverEdgeBrush` | `#1CFFFFFF` | Hovered button edge |
| `GhostEdgeBrush` | Transparent | Ghost and inline buttons (an edge only in High Contrast) |
| `HairlineBrush` | `#12FFFFFF` | The 1 px top highlight of a `Panel`; dividers inside overlays and menus |
| `RowLineBrush` | `#B3393A4C` (`StrokeBrush` at 70 percent) | The line above each flat table row; lines between shortcut rows |
| `TableEdgeBrush` | `#0AFFFFFF` | The table's `BorderBrush`; the border is 0 wide, so it is not drawn |
| `KeycapEdgeBrush` | `#60000000` | Keycap bottom edge |
| `WindowEdgeBrush`, `WindowEdgeThickness` | Transparent, `0` | Outline of the window frame and of the results panel, shown only in High Contrast |
| `TrackEdgeBrush`, `AltRowBrush` | `#0DFFFFFF`, `#00FFFFFF` | Not read (there is no tab track and no zebra striping) |
| `TextBrush` | `#EEEEF4` | Body text and values |
| `MutedBrush` | `#A9A9B7` | Labels, hints, subtitles, column headers, unselected tabs, secondary text |
| `FaintBrush` | `#8A8B98` | Placeholders, disabled text, and the neutral status dots; never on Hover |
| `CaretBrush` | `#AB69FD` | Text caret |

### Accent, status, and selection

| Key | Value | Use |
|---|---|---|
| `AccentLightBrush` | `#DC61DE` | Magenta: the command bar's search glyph, tile icons, the "new" tag, the Relaunch as administrator link |
| `AccentBrush` | `#AB69FD` | Violet: text selection (at 0.35 opacity), the command-list item edge, a hovered switch's edge, the grip while focused or dragged, gauge values with the `Accent` tone |
| `AccentRoseBrush` | `#7180FE` | Indigo, the third gradient stop. Not read; the name is left from Ember |
| `AccentGradientBrush` | `#DC61DE` 0, `#AB69FD` 0.55, `#7180FE` 1; StartPoint 0,0.4, EndPoint 1,0.6 (the spec's 120-degree gradient, flattened for wide shapes) | Primary buttons, the page heading text, the selected tab's marker, the activity bar |
| `LogoBrush`, `ChipBoxOnBrush` | Same stops; StartPoint 0,0.21, EndPoint 1,0.79 | The title bar's logo tile; the track of a checked switch |
| `OnAccentBrush` | `#140E1D` | Text on the gradient and on the active segment; the knob of a checked switch |
| `PrimaryGlowBrush` | `#80AB69FD` | Soft glow under a primary button |
| `PrimaryHoverSheenBrush`, `PrimaryPressedSheenBrush` | `#1AFFFFFF`, `#1F000000` | Primary button hover and press |
| `OkBrush` / `OkBackBrush` | `#77DD9E` / `#213234` | Success text, dot, and pill |
| `WarnBrush` / `WarnBackBrush` | `#F9CA62` / `#362F2B` | Warning text, dot, and pill; the `Notice` fill; the admin notice line |
| `BadBrush` / `BadBackBrush` | `#FF645F` / `#371E2A` | Error text, dot, pill, invalid field edge |
| `BadHaloBrush` | `#30FF645F` | Halo around an invalid field |
| `PillLineBrush`, `NoticeLineBrush` | Transparent | Pill and notice edges, shown only in High Contrast |
| `SelectionBrush` / `SelectionTextBrush` | `#251C3D` / `#EEEEF4` | Selected table row; selected drop-down item |
| `ItemHoverBrush`, `ItemHoverTextBrush`, `ItemHoverMutedBrush` | `#29283A`, `#EEEEF4`, `#A9A9B7` | Hovered menu and drop-down items; hovered or selected command-list items |
| `ChipLineBrush` | `#B0AB69FD` | Edge of a hovered tile |
| `ChipOnBrush` | `#2D2148` | Not read (`TileIconBackBrush` has the same value) |
| `TabOnTextBrush`, `TabOnIconBrush` | `#EEEEF4`, `#DC61DE` | Selected tab text and icon |
| `TabOnBrush`, `TabOnEdgeBrush` | `#38DC61DE` to `#147180FE` (StartPoint 0,0.44, EndPoint 1,0.56); `#50AB69FD` | Not read: the selected tab has no fill, only the marker |
| `TabBusyBrush`, `TabBusyOnBrush`, `TabBusyHaloBrush` | `#AB69FD`, `#AB69FD`, `#33AB69FD` | Busy dot on a tab and its halo |
| `SegmentOnBrush`, `SegmentOnTextBrush` | `#AB69FD`, `#140E1D` | The active segment (Table, JSON, Session History; Search AD, AD Tools, AD Reports) is filled |
| `SegmentOnEdgeBrush` | `#00FFFFFF` | Not read |

### Keys added in 0.23.0

| Key | Value | Use |
|---|---|---|
| `IconFillBrush` | `#4DAB69FD` (accent at 30 percent) | The fill under the line of an `IconDuo` icon |
| `ContourBrush` | `#4DAB69FD` | The six contour lines in `ContourLayer` |
| `Series1Brush` to `Series4Brush` | `#AA69FE`, `#E843D5`, `#6284FF`, `#FF3E82` | Gauge rings only (section 6) |
| `GaugeTrackBrush` | `#202031` | The full ring under a gauge's arc |
| `TileBrush` | `#202031` | Tile fill |
| `TileIconBackBrush` | `#2D2148` | The 30x30 square behind a tile's icon |
| `GlowVioletBrush` | `#42AB69FD` (26 percent) at the centre, transparent at offset 0.7 | Background light rising from the bottom |
| `DeepShadowEffect` | `DropShadowEffect`: blur 36, depth 18, direction 270 (straight down), opacity 0.55, black | The one shadow under each `Panel` and under the command bar (`$null` in High Contrast) |

### Focus, overlays, light, and type

| Key | Value | Use |
|---|---|---|
| `FocusBrush` | `#AB69FD` | Focus ring; the command bar's edge while it has focus |
| `FocusHaloBrush` | `#3AAB69FD` | 4 px halo outside the focus ring |
| `FocusRingThickness` | `1.5` (2 in High Contrast) | Focus ring width |
| `ScrimBrush` | `#8C000000` | Dims the window under the shortcut sheet (the command list's scrim is transparent) |
| `SheetShadowBrush` | `#FF000000` | Not read |
| `CaptionCloseHoverBrush`, `CaptionCloseHoverTextBrush` | `#C42B1C`, `#FFFFFF` | Close button hover (the Windows colour) |
| `GlowWarmBrush` | `#57DC61DE` (magenta at 34 percent) at the centre, transparent at offset 0.7 | Background light, top left. The key name is left from Ember |
| `GlowRoseBrush` | `#4D7180FE` (indigo at 30 percent) at the centre, transparent at offset 0.7 | Background light, top right. The key name is left from Ember |
| `PanelShadowEffect` | blur 40, depth 12, direction 270, opacity 0.6 | Menus, drop-down panels, tooltips, the command list, the shortcut sheet, the toast (`$null` in High Contrast) |
| `DisplayFont` | Segoe UI Black, Segoe UI | The page heading, gauge values, "KNAT" in the title bar, the shortcut sheet and empty-state titles |
| `MonoFont` | Cascadia Mono, Consolas | Computer, account, and object names, IDs, paths |
| `IconFont` | Segoe Fluent Icons, Segoe MDL2 Assets | Caption button glyphs |

The window's own font is `Corbel, Segoe UI` at 13.25 (Corbel runs small).

Icons are line drawings on a 24-unit grid; a tab's or a tile's icon is the `Geometry` in its `Tag`. From Ember: `IconMonitor`, `IconHeart`, `IconSearch`, `IconTools`, `IconReport`, `IconPulse`, `IconHistory`, `IconPause`, `IconPlay`, `IconExport`, `IconClear`, `IconChevron`, `IconClock`, `IconAlert`, `IconCheck`, `IconCopy`, `IconCommand`, `IconLock`, `IconNodes`. Added in 0.23.0: `IconTerminal`, `IconBolt`, `IconCube`, `IconList`, `IconUser`, `IconUsers`, `IconShield`, `IconFilter`, `IconPower`, `IconRefresh`, `IconBack`, `IconPrinter`, `IconCpu`, `IconGear`. Neither the XAML nor the controller reads `IconTools`, `IconReport`, `IconCommand`, `IconBolt`, `IconUser`, `IconShield`, `IconFilter`, or `IconPrinter` today.

### Measured contrast

WCAG 2 relative luminance, with translucent colours blended over their real background. The first rows repeat the spec's table; the rest were worked out the same way for the pairs the build adds.

| Pair | Ratio | Requirement |
|---|---|---|
| Text on Canvas / Base / Raised / Overlay / Hover | 16.96 / 16.15 / 15.24 / 13.85 / 12.46 | 4.5 |
| Text on Selection / TileIconBack | 13.85 / 12.77 | 4.5 |
| Muted on Canvas / Base / Raised / Overlay / Hover | 8.44 / 8.04 / 7.59 / 6.89 / 6.20 | 4.5 |
| Muted on Selection | 6.89 | 4.5 |
| Faint on Canvas / Base / Raised / Overlay / Selection | 5.81 / 5.54 / 5.22 / 4.74 / 4.75 | 4.5 |
| Faint on Hover | 4.27 | Below 4.5: never put Faint on Hover or anything lighter than Overlay |
| Line on Canvas / Base / Raised / Overlay | 3.45 / 3.29 / 3.10 / 2.82 | 3 for control edges: an edge in Line must have Canvas, Base, or Raised on one side |
| Focus and Accent on Canvas / Base / Raised / Overlay / Hover | 5.76 / 5.49 / 5.18 / 4.70 / 4.23 | 3 as a ring; 4.5 as text, so no accent text on Hover |
| AccentLight on Canvas / Raised / Overlay / TileIconBack | 6.35 / 5.71 / 5.19 / 4.79 | 4.5 as text ("new", Relaunch); 3 as an icon |
| OnAccent on `#DC61DE` / `#AB69FD` / `#7180FE` | 6.13 / 5.56 / 5.60 | 4.5 |
| Ok / Warn / Bad on their pill | 8.04 / 8.54 / 5.24 | 4.5 |
| Ok / Warn / Bad on Canvas | 11.78 / 12.74 / 6.76 | 4.5 |
| Ok / Warn / Bad on Raised (dots, gauge values, the admin notice) | 10.59 / 11.45 / 6.07 | 4.5 |
| Ok / Warn / Bad on Overlay (group headers) | 9.62 / 10.40 / 5.52 | 4.5 |
| Text on WarnBack (a `Notice`) | 11.37 | 4.5 |
| Series 1 / 2 / 3 / 4 on Raised (gauge rings) | 5.17 / 5.20 / 5.25 / 5.25 | 3 |
| Gradient stops on Raised (page heading, checked switch) | 5.71 / 5.18 / 5.22 | 3 |
| Gradient stops on Canvas (tab marker) | 6.35 / 5.76 / 5.80 | 3 |
| Text on Canvas at the centre of the magenta / indigo / violet glow | 10.01 / 11.05 / 12.02 | 4.5 |
| Muted on Canvas at the centre of the magenta / indigo / violet glow | 4.98 / 5.50 / 5.98 | 4.5 (the title bar text sits near the magenta centre) |
| Faint on Canvas at the centre of the magenta / indigo / violet glow | 3.43 / 3.79 / 4.12 | Below 4.5: no Faint text straight on the background |

Decorative parts have no requirement: the gauge track on Raised is 1.10, a tree connector (Stroke) on Raised 1.58, a row line on Raised 1.35. An off switch has the same fill as a button (Overlay, 1.10 on Raised); its `LineBrush` edge (3.10 against Raised) and its Muted knob (6.89 on the track) carry it.

Check every new colour pair the same way and add it here.

## 5. Type, size, and shape

| Text | Size | Where it is set |
|---|---|---|
| Page heading | 24.8 Black, `DisplayFont`, filled with the gradient | `PageHeading` |
| Gauge value | 21 Black, `DisplayFont`, in its tone colour | `GaugeTemplate` |
| Shortcut sheet title | 18 SemiBold, `DisplayFont` | `ShortcutSheetTitleText` |
| Command bar text; the view title in the Back row; the empty-state title | 14 (the two titles SemiBold; the empty-state title in `DisplayFont`) | `PaletteSearchBox`; `EndpointViewTitleText`; `ResultEmptyTitleText` |
| Empty-state text | 13.5 | `ResultEmptyState` |
| Text fields (the Target field too), the value shown in a drop-down list, tile titles, anything without its own size | 13.25 | the `Window`, `Tile` |
| Buttons, switches, table cells, menus, list items, command-list rows, shortcut rows, subtitles, notices, field errors, the toast, the JSON view | 13 | each control's style, `PageSubtitle`, `BodyMuted` |
| Column headers, hints, section rules, tooltips, segments, the status line, overview facts, the Cancel button | 12.5 | `HintText`, `SectionRule`, `SegmentTab`, `FactText`, the header and tooltip styles, `StatusText` |
| Tabs, field labels, the title bar's name and session text, tile descriptions, gauge labels, group names (SemiBold), status pills, command-list group names and footer, the Recent button | 12 | implicit `TabItem` style, `FieldLabel`, `Tile`, `GaugeTemplate`, `ResultGroupItem`, `StatusCell`, `FieldInlineButton` |
| "KNAT" in the title bar | 12.5 Black, `DisplayFont` | the title bar |
| Keycaps, group row counts, the "new" tag | 11.5 | `Keycap`, `ResultGroupItem`, `ShortcutRowTemplate` |
| Caption button glyphs | 10, `IconFont` | `CaptionButton` |

Body text is Regular. SemiBold marks the primary button, tile titles, group names, the lead of the status line, the view title, and shortcut-sheet column headings. Letter spacing is not set anywhere: a WPF `TextBlock` has none.

| Part | Height | Radius |
|---|---|---|
| Title bar | 36 (caption buttons 44 wide); logo tile 14x14 | logo 4 |
| Command bar | 46, at most 640 wide, centred | 8 |
| Workspace tabs | a 28 chip in a 38 row; marker 2.5 high; separator 1x18 | chip 5 (seen on hover), marker 1.25 |
| Gauge panel | 68; ring 48x48 with a 5 px stroke | 6 |
| Panels (workspace, results) | fill their row | 6 |
| Buttons, text fields, drop-down lists | 28 | 4 |
| Recent button inside the Target field | 22 | 4 |
| Tiles | 54 (`Tile`), 40 (`TileSmall`); icon square 30x30 | 6, icon square 6 |
| Switches | 26 row; track 30x17; knob 11 | track 8.5 (half its height) |
| Segments | 22, in a track with 3 px padding | 4, track 7 |
| Table header / rows | 26 / 22 | header strip 4, selected row 4, table 6 |
| Result group header | 28 | 4 |
| Status pills | 22 (18 in table cells) | 4 |
| Menu items; drop-down items | 34; 26 | 4; menu and drop-down panel 6 |
| Right-click and Recent menus | 238 to 420 wide | 6 |
| Command-list rows | 40; list up to 420 high, panel up to 640 wide | 4, panel 8 |
| Shortcut sheet | up to 900 wide | 8 |
| Toast | - | 6 |
| Notice | - | 4 |
| Tooltips | up to 440 wide | 4 |
| Keycaps | text plus padding 6,4,6,3 and a 1 px bottom edge | 6 |
| Empty-state tips | at least 26 | 8 |
| Activity bar | 6 high, 90 wide | 3 |
| Grip | an 8 px row with a 44x4 handle | 2 |
| Scroll bars | 12 wide | thumb 3 |

Spacing: 16 px window margin at the left, right, and bottom; 4 px between the title bar and the command bar and 10 px below it; 8 px between gauges, between tiles, between fields and buttons in a row, above the workspace panel, and between the workspace panel and the results panel (the grip's row). Panel padding is 12,10,12,0 (workspace), 14,12,14,10 (results), and 14 at the sides of a gauge. A section rule has 18 px above and 10 px below. The implicit `Button` style still carries a 12 px right margin from Ember; rows on the Endpoint page set `Margin="0,0,8,0"` (or `0,0,8,8` in a wrapping row) on each button, and some button rows on other tabs (AD Tools, Operations) still use 12.

**A fully rounded end needs exactly half the height as the corner radius.** WPF scales an oversized radius on each side separately, so `CornerRadius="999"` draws an ellipse rather than a pill. The switch track (17 high, radius 8.5) and the tab marker (2.5 high, radius 1.25) follow this rule; do the same for any new pill shape and its focus ring.

## 6. Components and states

Every control below covers default, hover, pressed, keyboard focus, and disabled. Fields also cover invalid and placeholder states.

### Window frame

- **Background.** `CanvasBrush`, then three radial glows (ellipses filled with `GlowWarmBrush`, `GlowRoseBrush`, and `GlowVioletBrush`, each fading to transparent at 0.7 of its radius), then `ContourLayer`. The magenta glow is 1040x800 with its centre 72 px from the left edge and 61 px from the top; the indigo glow is 1200x880 with its centre 72 px from the right edge and 106 px from the top; the violet glow is 1400x920, centred at 58 percent of the width and 91 px below the bottom edge. `ContourLayer` is a 560x230 `Canvas` pinned to the top right, 30 px from the top, holding the six paths of `contour.svg` with a 1.2 px `ContourBrush` stroke. None of it takes mouse input, and all of it is transparent in High Contrast.
- **Title bar**: drawn by KNAT through `WindowChrome` (caption 36 high), plain, with no band. The gradient logo tile, "KNAT" in Segoe UI Black, "Kirtland NIPR Admin Tool", and `SessionText` (the version and the identity), then the caption buttons. Drag to move, double-click to maximize, Alt+Space for the window menu. Interactive parts set `WindowChrome.IsHitTestVisibleInChrome`.
- **`CaptionButton`, `CaptionCloseButton`**: minimize, maximize or restore, and close. They are not tab stops; Alt+Space opens the same commands. Close turns Windows red on hover.
- **Command bar** (`CommandBar`): a real text box, `CommandPaletteTextBox` (style `PaletteSearchBox`), on a Raised surface with a `LineBrush` edge, the magenta search glyph, the placeholder "Type a computer name or a command...", and a "Ctrl K" keycap. A click anywhere on the bar, Tab, or Ctrl+K puts the cursor in it. While it has keyboard focus its 1 px edge takes `FocusBrush`, `CommandBarHalo` shows the 4 px halo around it (a `DataTrigger` on the bar's `IsKeyboardFocusWithin`), and the list of matches opens under it.
- **Command list** (`CommandPaletteOverlay`): a `RisePanel` up to 640 wide, 4 px under the command bar, over a transparent scrim that closes it on a click. It holds no text box of its own; the command bar is its filter. Grouped rows (`PaletteItem`, `PaletteItemTemplate`, `PaletteGroupHeaderTemplate`) and a footer with the keys and "Fixes stay on their pages". The selected row gets Hover fill and a 2 px accent left edge. Rows are not focusable: keyboard focus stays in the command bar, and Up and Down move the selection. A hovered row uses `ItemHoverTextBrush` and `ItemHoverMutedBrush`, like the selected row, so its text keeps its contrast in High Contrast themes. While nothing matches, `CommandPaletteEmptyText` explains what the list holds. Section 8 says what it lists.
- **Workspace tabs** (`WorkspaceTabs`, implicit `TabItem` style): the template draws three rows: the centred tab row, the gauge row (the `TabControl`'s `Tag`), and the workspace panel. A tab is a duotone icon (its `Tag`) and a 12 px label in Muted; hover gives the chip Hover fill and Text colour. The selected tab has Text colour, a magenta icon, and a 2.5 px gradient marker under it, inset 10 px at each side; it has no fill. A tab marked `AutomationProperties.ItemType="GroupStart"` draws a 1x18 separator before it (Active Directory and Tanium). The tab whose action is running shows a breathing accent dot: the controller sets `AutomationProperties.ItemStatus` to "Running", which also tells screen readers. A disabled (parked) tab is drawn at half opacity.
- **Workspace panel**: a `Panel` whose heading row is drawn by the `WorkspaceTabs` template: the selected tab's `Header` as the gradient page heading, its `AutomationProperties.HelpText` as the subtitle, and "Ctrl+K commands, F1 shortcuts" at the right (with a middle dot in the window). The tab's content follows.
- **Grip** (`ResultSplitter`): an 8 px row between the workspace panel and the results panel, with a 44x4 handle that is Stroke, Line on hover, and accent while focused or dragged. Drag it, or focus it and use the arrow keys (20 px a step). Since 0.24.0 a drag shows an accent preview line and the panels resize on release (`ShowsPreview`).
- **Results panel** (`ResultSheet`): a `Panel`. Its header row (style `ResultTabs`) holds the view switch, then the `TabControl`'s `Tag`: the status dot or the busy bar, `StatusText`, Cancel (with its Esc keycap, only while a cancellable action runs), Export Results, and Clear. There is no status bar and no Close button; the window closes from the title bar. `ResultSummaryText` is still filled (the empty-table text and screen readers use it) but is collapsed, because the status line says the same.
- **Toast**: a short Overlay panel at the bottom right, such as "Copied" with the copied value in `MonoFont`. It stays 2 seconds, does not take focus, and is read by screen readers.
- **Shortcut sheet** (F1): a `RisePanel` up to 900 wide over the scrim, with three columns: Everywhere, This tab, and Results. Rows (`ShortcutRowTemplate`) wrap long labels onto a second line, and new shortcuts carry a magenta "new".

### Surfaces

- **`Panel` and `PanelShadow`**: a panel is two `Border`s in the same grid cell. `PanelShadow` comes first: Raised fill, radius 6, `DeepShadowEffect`, no hit testing. `Panel` is drawn over it: Raised fill, radius 6, and a 1 px `HairlineBrush` line at the top only. The effect is on an element of its own, so it is never applied to the panel's content. Use one pair per panel, never one per row.
- **`Notice`**: a tinted note (WarnBack, radius 4) with an amber icon, used for standing cautions on some tabs.
- **`Keycap`**: a key name on Overlay with a dark bottom edge.
- **`SectionRule`**: a muted heading followed by a Stroke line.

### Controls

- **Buttons** (implicit `Button` style): Overlay fill, a faint edge (`ButtonEdgeBrush`), radius 4, at least 28 high, 15 px side padding, icon before the label. Hover: Hover fill and a stronger edge; pressed: Pressed fill; disabled: 0.42 opacity. The `FocusRing` style draws a 1.5 px accent ring with a 4 px halo.
- **`PrimaryButton`**: the accent gradient with a soft glow below it (a blurred `PrimaryGlowBrush` shape under the lower part of the button), `OnAccentBrush` SemiBold text. Use one per row of fields, for that row's main read-only action (Connect, Run Inventory, Run Assessment, Search, and so on). Disabled, it drops the gradient and glow: Overlay fill with Faint text. In High Contrast it is replaced by the plain button style.
- **`GhostButton`**: no fill or edge until hovered. Used for Export Results, Clear, the Back button, Relaunch as administrator, and the shortcut sheet's Close.
- **`FieldInlineButton`**: a small muted button inside the right end of a field (the Target field's Recent button). The Target field keeps 96 px of right padding for it and 30 px at the left for its icon.
- **Text fields** (implicit `TextBox` style): Base fill, Line edge, radius 4, 28 high. Focus: accent ring and halo. Invalid (`Validation.HasError`): 2 px red ring and red halo. Disabled: transparent fill, Stroke edge, Faint text. `Tag`, when set, is a placeholder in Faint shown while the field is empty. The template must not bind the `PART_ContentHost` margin to `Padding`: WPF already applies `Padding` inside the content host, and binding it again doubles it (typed text would start to the right of the placeholder).
- **Password fields** (implicit `PasswordBox` style, 0.22.0): the text-field look, focus ring, invalid ring, and disabled state, with no placeholder (a `PasswordBox` has no text to test). Used only for the Tanium API token. The controller reads `SecurePassword`, which returns a new copy on every read; dispose each copy, and never read `Password`.
- **`PaletteSearchBox`**: the command bar's text box, with no box of its own and 14 px text.
- **Drop-down lists** (implicit `ComboBox` style): look like text fields with a muted chevron; the list opens on Overlay (radius 6) with 26 px items.
- **Switches** (implicit `CheckBox` style): a 30x17 track with an 11 px knob, then the label. Off: Overlay track with a Line edge, Muted knob at the left. Hover: the edge turns accent. On: the track is filled with the gradient (`ChipBoxOnBrush`), has no edge, and the knob moves right in `OnAccentBrush`. Disabled: Stroke edge, the track at 0.55 opacity, Faint label. The control is still a `CheckBox`: Space toggles it, `IsChecked` reads it, and every `...CheckBox` name is unchanged.
- **Segmented views** (`ResultTabs`, `SegmentTab`): a Base track with the active segment filled in the accent, then whatever the `TabControl`'s `Tag` holds. Used for the result views (Table, JSON, Session History) and for `DirectoryViewTabControl` (Search AD, AD Tools, AD Reports), which has no `Tag` content.
- **Field error line** (`FieldError`): an alert icon and the reason in red, under the row that holds the rejected field. The field's label turns red too. All of it clears as soon as the field is edited. Field rows are `Grid`s with labels in row 0, fields in row 1, and one error line in row 2: a `ContentControl` with `Style="{StaticResource FieldError}"` and `Tag="FieldError"`. The message spans from the field's column to the end of the row, starting further left when that space is under 280 px.
- **`ActivityBar`**: a 90x6 track with a 36 px gradient sweep while an action runs; it stands still in the middle when Windows animations are off. It sits in the results header, in place of the status dot.
- **Menus and tooltips**: Overlay panels with `PanelEdgeBrush`, radius 6 (menus) or 4 (tooltips), and `PanelShadowEffect`. Menu items are 34 high with an icon and an optional keycap. Context menus are at least 238 and at most 420 px wide. A recent computer name longer than that ends in an ellipsis, and its menu item shows the full name in a tooltip.

### Endpoint page

The Endpoint tab works on one computer at a time. Top to bottom:

- **Target row**: the label "Target", `TargetTextBox` (`MonoFont`, a monitor icon at the left, the Recent button at the right), and **Connect** (`EndpointConnectButton`, the row's primary button). Enter in the field connects. Connect runs `Get-KNATEndpointOverview`, which is read-only. Every tile and view below acts on this target.
- **Overview line** (`EndpointOverviewPanel`): a state dot and text (`EndpointStateDot`, `EndpointStateText`: "Not connected", "Connecting to ...", "... is online" in green, or "... was not reached" in red), who is signed in (`EndpointUserText`: each user as `username (DisplayName, Title) - State`, where `$describeSession` adds the Active Directory title only when the display name does not already contain it; with several users, the first and a count, and all of them in the tooltip), and the system (`EndpointSystemText`: operating system, model, and "restart pending" when it is). Editing the target resets the line to "Not connected", empties the signed-in list, and removes the Uptime and Signed in gauges.
- **Admin notice** (`EndpointAdminNotice`): one amber line with a lock, shown only when the admin features are off, and beside it `EndpointElevateButton` ("Relaunch as administrator") on an admin account that is not elevated.
- **Tiles** (`EndpointHomeView`): a row of five `Tile`s and a row of five `TileSmall`s in `UniformGrid`s (0.23.1 added Quick fixes, 0.24.0 Remote tools; keep a top-row description under about 140 px at 12 px so it is not trimmed in the 1240 px window). A tile is a `Button` with `Style="{StaticResource Tile}"` (54 high) or `TileSmall` (40 high): `Tag` is the icon geometry, `Content` the title (an underscore marks its Alt key), and `AutomationProperties.HelpText` the one-line description the template shows under the title. Hover: Hover fill and an accent edge. A disabled tile is drawn at half opacity with a lock at its right, and still shows its tooltip (`ToolTipService.ShowOnDisabled`).

| Tile | Style | Opens | Admin only |
|---|---|---|---|
| Remote tools (`EndpointToolsTileButton`, 0.24.0) | `TileSmall` | `EndpointToolsView`: Remote Desktop, Computer Management, Event Viewer, Services console, Open C$ share, Group Policy report, BitLocker recovery key; Your scripts (folder, Browse, List scripts, script, run on the computer or this PC, Run script); copy a file to a folder on the computer; Storage map (drive letter, Scan drive, Show last map: the map opens in its own window, `StorageMapWindow.xaml`, whose block colours are data colours from `Get-KNATGuiStorageMapPalette`, not brush keys) | Yes |
| Quick fixes (`EndpointQuickFixTileButton`, 0.23.1) | `Tile` | `EndpointQuickFixView`: Flush DNS cache, Update Group Policy, Clear print queue, Restart print spooler, ConfigMgr machine policy, Restart Tanium client (the same actions as the buttons in their own views) | Yes |
| Remote PowerShell (`EndpointConsoleTileButton`) | `Tile` | A separate PowerShell window connected to the computer (`Start-KNATRemoteConsole`); no view | Yes |
| Restart / log off (`EndpointPowerTileButton`) | `Tile` | `EndpointPowerView`: Restart, Shut down, the signed-in user list, Refresh users, Log off user | Yes |
| Policy and client refresh (`EndpointPolicyTileButton`) | `Tile` | `EndpointPolicyView`: Update Group Policy, Restart Tanium client, six ConfigMgr client actions | Yes |
| Software and updates (`EndpointSoftwareTileButton`) | `Tile` | `EndpointSoftwareView`: Installed software, Windows Update status, Pending restart, Update events (all read-only) | No |
| Inventory (`EndpointInventoryTileButton`) | `TileSmall` | `EndpointInventoryView`: Computer Summary, and the inventory view, filter, protocol, limit, days, Run Inventory, and six option switches | No |
| Health checks (`EndpointHealthTileButton`) | `TileSmall` | `EndpointHealthView`: the assessment, its thresholds and options, Run Assessment, and the health report export | No |
| Processes and printing (`EndpointProcessTileButton`) | `TileSmall` | `EndpointProcessView`: List processes, End process, List print jobs, Clear print queue, Flush DNS cache | No |
| Services (`EndpointServiceTileButton`) | `TileSmall` | `EndpointServiceView`: the service name, List services, Start, Stop, Restart | No |

- **Views.** Nine tiles open a view: a `StackPanel` named `Endpoint<Name>View`, collapsed in the XAML. `$endpointViews` maps each view name (Home, QuickFix, Power, Policy, Software, Inventory, Health, Service, Process, Tools) to its element, its title, its tile, and the control that takes focus first. `$showEndpointView` shows one view and collapses the rest. Inside a view, the **Back row** (`EndpointViewHeader`) shows the "Actions" button (`EndpointBackButton`) and the view's title; Alt+Left does the same as the button. Going into a view focuses its first control; going back focuses the tile the view was opened from. The target row, the overview line, and the admin notice stay visible in every view.
- **Admin-only controls.** `$adminOnlyControls` lists the Quick fixes, Remote PowerShell, Restart / log off, and Policy and client refresh tiles and every fix button (the six Quick fixes buttons too): Restart, Shut down, Log off user, Update Group Policy, the six ConfigMgr actions, Restart Tanium client, service Start, Stop, and Restart, End process, Clear print queue, and Flush DNS cache; since 0.24.0 also the Remote tools tile and its buttons except Browse and List scripts, Uninstall, Install selected, and Install package file. They are enabled only in an admin session: the account name ends in one of `Identity.administrativeAccountSuffixes` (shipped as `.adw` and `.adf`) and KNAT runs elevated (`Get-KNATIdentityContext` reports `AdministrativeFeaturesAvailable`). The flags are read once at startup and count only when they are the Boolean `true`. Otherwise the controls are disabled with the reason as a tooltip, and the admin notice says the same. There is no credential prompt. The read-only buttons and tiles work on any account.
- **Admin account, not elevated** (`ElevationRecommended`): the notice shows the Relaunch as administrator button, and KNAT asks once, when the window is first shown, whether to relaunch elevated. Yes starts `Start-KNATElevatedRelaunch` and closes this window only if the new process started.
- **Fixes.** Every fix button calls `$runEndpointFix` with an action name from `Get-KNATEndpointActionDefinition`. The backend commands, their parameters, and what each one does to the computer are in `Documentation\ENDPOINT-ACTIONS.md`; the UI rules are:
  - A fix that is not disruptive (services, policy and client refreshes, the print queue, the DNS cache) starts at once.
  - A disruptive fix (the catalog marks restart, shut down, log off, and end process) first runs a read-only check of who is signed in (`Get-KNATSignedInUser`), which can be cancelled. With nobody signed in, the fix starts without a question. When somebody is signed in, when the check failed or the computer did not answer, and always for a log off, a Yes/No warning names the users (user name, Active Directory name, session state) and its default answer is No. A cancelled check starts nothing.
  - The fix itself runs `Invoke-KNATEndpointAction` in the background worker with `-NotCancellable`: Cancel and Esc are unavailable and the window cannot be closed until it finishes.
  - Every fix is recorded as an operation (List Operations on the Operations tab shows it) and as a row in Session History.
  - Log off user needs a user from the signed-in list. A session without an ID is refused like any other rejected input: the reason shows under the row (`$prepareInput` and `$failInput`) and nothing starts.
  - Fixes are never in the command list and never run from Enter in a field (section 8).

### Gauges

`GaugeItemsControl` (the workspace `TabControl`'s `Tag`) shows one `GaugeTemplate` per item in a one-row `UniformGrid`, so the gauges share the width equally. With no items the row is collapsed. It is not focusable.

- **The ring** is a 48 px `Ellipse` with a 5 px stroke in `GaugeTrackBrush`, and over it the same ellipse with `StrokeDashArray` bound to `Dash`, round dash caps, and a -90 degree rotation so the arc starts at 12 o'clock. A dash array counts in stroke widths, and the ring's centre line is 27.018 stroke widths around (pi x 43 / 5), so `$newGauge` writes `Dash` as "27.018 x fraction, then 100" in invariant number format. `HasArc` false hides the arc.
- **Colours.** The arc takes a chart series colour (`Series`, 1 to 4). The value takes a tone colour through `ToneText` (`Tone`: Ok, Warn, Bad, Accent, or empty for Muted). Ring colour identifies the gauge; value colour says whether the number is good or bad.
- **What they show** (`$updateGauges`, at most five):
  - On the Endpoint tab after a successful Connect: **Uptime** (series 1; the arc is full at 30 days; Accent, or Warn from 14 days) and **Signed in** (series 2; green and a full ring when anybody is signed in, no arc at zero).
  - On every tab, when the Table view has rows: **Rows** (series 1, Accent, full ring), then, when the result is grouped, the most common values of the grouping column, as many as fit in five gauges (series 2, 3, 4, then 2 again; the arc is that value's share of the rows; the value's tone comes from `$statusToneWords`).
- The row is rebuilt after every result, after Connect, when the target is edited, and when another workspace tab is selected.

### Results

- **Tables** (implicit `DataGrid` styles): no fill of their own (they sit on the results panel), an Overlay header strip 26 high with radius 4, 12.5 px cells with 14 px left padding. The selected row gets `SelectionBrush` with radius 4; a hovered row gets Hover; a focused cell gets a thin ring (`FocusRingCell`). Long text is trimmed with an ellipsis and the full value in a tooltip (`TrimmedCellText`); names and IDs use `MonoCellText`; status words use `StatusCell` (section 7). Since 0.24.0 the results table shows at most six key columns with word headers when there are several rows. The property sheet (`ResultDetailPanel`) shows every field of one row as cards: Base fill, Stroke edge, radius 6, an `AccentLightBrush` group title, a Muted label column as wide as the longest label (190 px at most) and wrapped, selectable values at 12.5 px. Cards are laid out in columns of about 300 px. One row shows only the cards at full height, under the row's name; several rows show the cards of the selected row under the table, at most 40% of the height. **Details** in the results header hides the cards and **All columns** shows every column.
- **Flat grid** (a result with no grouping column): 22 px rows with a 1 px `RowLineBrush` line above each row and no zebra striping.
- **Grouped tree.** `$setResults` asks `$getStatusColumn` for the column to group by: the first of Status, State, Severity, IsMember, and Result that the rows have with 2 to 8 different values. A column where every row has the same value is skipped, and a result with fewer than two rows is never grouped. KNAT then gives the table a `ListCollectionView` with one `PropertyGroupDescription`. The XAML does the rest:
  - `ResultGroupItem` (the `GroupStyle`'s `ContainerStyle`) draws each group as a header and its rows, 4 px apart from the next group. All groups start open.
  - The header is a `ToggleButton` (`ResultGroupToggle`): Overlay, 28 high, a chevron that points right when closed and down when open, the value in SemiBold in its tone colour, and the row count at the right. It is a tab stop with the group's value as its accessible name; Space or a click opens and closes the group.
  - Grouped rows are 22 high, have no line (a 1 px gap instead), and start with a 32 px cell holding an L-shaped `StrokeBrush` connector. The column headers are indented by the same 32 px.
  - The grouping column is still a column, so its words still show as pills in each row.
- **Empty state**: under the header strip, "Run an action to see results here" with three `EmptyTip` hints (type a computer name then Enter, Ctrl+K, F1). KNAT swaps the text when a run returns no rows (`$resetEmptyState` restores it).
- **JSON and Session History**: the JSON view is a read-only text box on Base in `MonoFont`; Session History is a fixed-column table whose Status column uses `StatusCell`.

## 7. Status tones, pills, and names

`$writeStatus <text> -Tone <Ok|Warn|Bad> -Lead <action name>` sets the status line in the results header, makes the lead bold, and stores the tone in `StatusText.Tag`, which colours the dot:

| Tone | Used for |
|---|---|
| `Ok` | An action completed; an export was written; Remote PowerShell opened its window |
| `Warn` | Input rejected; an action cancelled; an action completed with a notice; configuration warnings at startup; a DRA confirmation phrase mismatch; the clipboard could not be opened; KNAT could not relaunch elevated |
| `Bad` | An action failed; a result could not be shown or applied; an export failed; the DRA installer launch failed; Remote PowerShell could not start |
| none | Ready, running, cancelling, a fix the operator declined, and other plain messages (grey dot) |

After a run the status line reads "<action> completed with N result(s) in <duration>." with the action name in bold. That is the only summary line: `ResultSummaryText` holds the action, the row count, the time, and the duration, but is not drawn.

A status word has one tone, and the tone shows in three places that hold the same word list:

1. **Pills**: the `StatusCell` triggers in the XAML colour a cell's text and fill by its exact value.
2. **Group headers**: the `ResultGroupItem` triggers in the XAML colour the group's name.
3. **Gauge values**: `$statusToneWords` in the controller.

The words:

- Green (`Ok`): Running, Completed, OK, Available, Healthy, Succeeded, Success, Passed, Found, Online, Active, Responded, True.
- Amber (`Warn`): StopPending, StartPending, ContinuePending, PausePending, "Stop Pending", "Start Pending", Pending, Warning, AttentionRequired, Rejected, Incomplete, CompletedWithErrors, Interrupted, CancellationRequested, Cancelling, SucceededWithWarnings, Disconnected, Paused, NoResponse, Cancelled.
- Red (`Bad`): Failed, Critical, Error, Stopped, NotFound, AccessDenied, TimedOut, Offline, False.
- Neutral: every other value (a pill on Overlay with Muted text, a Muted group name, a Muted gauge value). An empty cell draws no pill.

The three lists are written out in each place, not shared. `GuiEndpoint.Tests.ps1` ("gives a status word the same tone in a pill, a group header and a gauge") fails when a word of `$statusToneWords` is missing from the pills or the group headers, or has another tone there.

A column gets pills when its header is Status or Severity, or ends in "State". These columns use `MonoFont`: Name, ComputerName, SamAccountName, DistinguishedName, DNSHostName, UserPrincipalName, OperationId, ObjectGUID, ObjectSid, and SID. Both rules are applied when the Table view generates its columns (the `AutoGeneratingColumn` handler in the controller).

## 8. Keyboard

| Where | Keys | Does |
|---|---|---|
| Everywhere | Ctrl+K | Puts the cursor in the command bar and opens its list (press again to close) |
| | F1 | Shortcut sheet for the current tab (press again to close) |
| | Ctrl+1 to Ctrl+9 (number pad too) | Go to that tab, counting only the tabs that are shown: Endpoint 1, Active Directory 2, Tanium 3, Operations 4, DRA 5. A parked tab keeps its number but is not selected. Diagnostics has no number |
| | Esc | Close the open overlay; otherwise the focused control uses it (an open drop-down or menu closes); otherwise stop a cancellable read-only run |
| | Tab, Shift+Tab | Next or previous control, in reading order |
| | Arrow keys on the grip | Resize the workspace and the results |
| Command bar | Up, Down | Move the selection in the list |
| | Enter | Run the selected row |
| | Tab | Close the list and give focus back to where it was |
| A tab | Alt + underlined letter | Press that button or tile |
| | Enter in a query field | Run that field's read-only action, never a fix, a write, or a submit action |
| Endpoint tab | Enter in the Target field | Connect |
| | Alt+Left | Back from a tile's view to the tiles |
| | Alt+Down in the Target field | Recent computers |
| Results | Alt+E, Alt+L | Export Results, Clear |
| | Ctrl+C | Copy the selected rows |
| | Right-click or the Menu key on a cell | Copy value, Copy row, Copy selected rows, Export Results |
| | Ctrl+Tab | Next result view |
| | Tab to a group header, then Space | Open or close that group |

Rules:

- **Access keys** come from an underscore in a button's content (`_Run Inventory`, or `Content="Ser_vices"` on a tile). `$describeButton` reads the label, the key, and the icon, so the command list and the shortcut sheet stay in step with the buttons. Give a new button a letter that no other control on screen at the same time uses. On the Endpoint tab that means the tiles or the open view, plus the three that are always there: Connect (C), Export Results (E), and Clear (L). No two of them share a letter today (for example "Restart / l_og off" is O, "List _services" S, "List _processes" P, and "E_nd process" N), and `GuiEndpoint.Tests.ps1` checks this for the tiles and for each view.
- **The command list** (`$buildPaletteItems`, `$refreshPalette`) shows four groups:
  - "Recent targets": this session's recent computers.
  - "This tab": the current tab's enabled read-only actions (for Active Directory, those of all three sections).
  - "Go to": every enabled tab, with its Ctrl+number when it has one. Diagnostics is listed here and nowhere else.
  - "Computer": one row, "Connect to <name>", offered whenever the typed text is one computer name (it starts with a letter or digit and holds only letters, digits, dots, hyphens, and underscores) or a single period. It comes first when the text has a digit, a hyphen, or a dot, or when nothing else matches; otherwise it comes after the matching rows.
  - Every word typed must appear in a row's title or detail. With nothing typed, every row is listed.
- **Running a row** (`$runPaletteItem`). Connect and a recent computer select the Endpoint tab, write the name into the Target field, show the tiles, and press Connect. An action raises that button's Click event, and only when the button is enabled, so the same handler, validation, and confirmation run. A tab row selects the tab. The command bar is emptied when its list closes.
- **Read-only allow-list.** Actions come only from `$paletteActions`. Fixes, Remote PowerShell, and every write or submit action are never listed, and `GuiEndpoint.Tests.ps1` fails when an admin-only control is on the list. The same holds for `$enterActions`, the map from a field to the button Enter presses: it names read-only buttons only (Target to Connect, the service name to List services, the process box to List processes, and so on).
- **The shortcut sheet** lists Everywhere and Results from fixed rows and builds This tab from every button in the selected tab that has an Alt key (the buttons of views and sections that are not on show too), its Enter-to-run fields ("Run Inventory from Optional filter or Days"), and the recent-computers key. Mark shortcuts added in a release with "new" (`$newShortcut`) and remove the mark in the next release.
- **Recent targets** hold at most 8 computers, newest first, without duplicates (case is ignored). The local alias `.` is not recorded. A target is recorded when an action that uses it starts. The list lives only as long as the window.
- **Overlays** remember the focused control, keep Tab inside the shortcut sheet, stop Alt access keys from pressing buttons behind them (Alt+F4 and Alt+Space still work), close on Esc or a click outside, and give focus back on close. While an overlay is open, Ctrl+number and Alt+Left do nothing.
- **Esc order.** The window's `PreviewKeyDown` (tunneling) handler closes an open overlay first. Otherwise the focused control gets the key, so an open drop-down closes. Only then does the window's bubbling `KeyDown` handler cancel the run, and only when the running action can be cancelled; during a run that cannot be cancelled (every fix), Esc is left to the controls.

## 9. Accessibility

- Every input and button has an accessible name (`AutomationProperties.Name`, or its content); keep it in step with the visible label. WPF exposes a button's access key from its label; the command bar's text box also sets `AutomationProperties.AcceleratorKey` for Ctrl+K. A tile's description is its `AutomationProperties.HelpText`, so screen readers get it too. A group header's name is the group's value.
- `StatusText`, `EndpointStateText`, `ToastText`, and `CommandPaletteEmptyText` are live regions (`AutomationProperties.LiveSetting`). WPF does not announce a change by itself: after changing their text, call `& $announce <element>` (`$writeStatus` does this when it is given a tone; nothing announces `EndpointStateText` today, and the status line announces that Connect finished). `StatusText` has no fixed `AutomationProperties.Name` (its `HelpText` is "Status"), so screen readers announce the status text itself; do not give a live region a fixed name, or that name is read instead of the text. This works under PowerShell 7. Under Windows PowerShell 5.1, WPF runs in legacy accessibility mode and still does not raise `LiveRegionChanged`, so the status change is not announced there. The field error line also sets `LiveSetting`, but a rejection is announced through the status text, and the rejected field takes focus with the reason as its help text.
- Focus is always visible: a 1.5 px ring with a 4 px halo (2 px ring, no halo, in High Contrast). Do not set `FocusVisualStyle` to `{x:Null}` on anything focusable unless its template draws its own ring. The command bar draws its own: its 1 px edge takes `FocusBrush` and `CommandBarHalo` shows the halo.
- Never rely on colour alone. Status has words and a dot; rejected input has a text reason; the selected tab has a marker; a disabled admin tile has a lock and a tooltip with the reason; a switch moves its knob.
- A control that is off for a reason says why: the admin-only controls set `ToolTipService.ShowOnDisabled`, and the admin notice repeats the reason as text.
- Controls are 28 high (tiles 40 or 54, switches 26, segments and the Recent button 22) and keep their hit areas when trimmed.
- High Contrast, reduced motion, and display scaling are covered in sections 10 to 12.

## 10. High Contrast

KNAT reads `SystemParameters.HighContrast` once at launch; turning a contrast theme on or off needs a restart. In a contrast theme the controller's High Contrast block:

1. Replaces `PrimaryButton` with the plain button style.
2. Sets each theme brush to a system brush:

| System brush | Theme keys (each followed by `Brush`) |
|---|---|
| `WindowBrush` | Canvas, Base, Raised, Overlay, Hover, Pressed, OkBack, WarnBack, BadBack, ChipOn, Tile, TileIconBack |
| `WindowTextBrush` | Text, Muted, Ok, Warn, Bad, Stroke, Line, PanelEdge, ButtonEdge, GhostEdge, Hairline, TrackEdge, TableEdge, PillLine, NoticeLine, ChipLine, WindowEdge, ChipBoxOn, Logo, Caret, TabBusy, TabBusyOn, TabOnText, TabOnIcon, Series1, Series2, Series3, Series4 |
| `GrayTextBrush` | Faint, GaugeTrack |
| `HighlightBrush` | Accent, AccentLight, AccentRose, AccentGradient, Selection, ItemHover, TabOn, SegmentOn, CaptionCloseHover |
| `HighlightTextBrush` | OnAccent, SelectionText, ItemHoverText, ItemHoverMuted, SegmentOnText, CaptionCloseHoverText |
| `HotTrackBrush` | Focus, ButtonHoverEdge |

3. Makes these transparent: FocusHalo, BadHalo, Scrim, GlowWarm, GlowRose, GlowViolet, Contour, IconFill, TabOnEdge, SegmentOnEdge, RowLine, AltRow, KeycapEdge, TabBusyHalo, PrimaryGlow, PrimaryHoverSheen, PrimaryPressedSheen, SheetShadow.
4. Sets `FocusRingThickness` to 2, `WindowEdgeThickness` to 1, and `PanelShadowEffect` and `DeepShadowEffect` to `$null`.

All 77 brush keys in the XAML are in the map or the transparent list. What follows from it:

- **Panels.** A `Panel` has the window's colour, so nothing would set it apart: a `DataTrigger` on `SystemParameters.HighContrast` in the `Panel` style gives it a full 1 px outline (its `HairlineBrush` is WindowText). The results panel also has the `WindowEdgeBrush` outline, and the window frame gets its 1 px edge.
- **Tabs.** The selected tab keeps the WindowText colour for its text and icon, like the other tabs; the marker bar (Highlight) is what marks it. The busy dot is WindowText.
- **Gauges.** The track is GrayText, every arc is WindowText, and a value is WindowText (Highlight for the `Accent` tone).
- **Background.** The three glows, the contour lines, and the duotone icon fills are transparent, so icons are plain line icons.
- **Gradients.** Everything filled with `AccentGradientBrush` (the page heading, the tab marker, the activity bar) takes the Highlight colour. A checked switch has a WindowText track with a HighlightText knob; look at it in a light and a dark theme when you change either key.
- **Tables.** Rows have no lines (`RowLineBrush` is transparent); group headers have no fill, only their text and chevron; the tree connector is WindowText. A pill in a selected row is drawn as an outline in the row's highlight colours (a `MultiDataTrigger` on `SystemParameters.HighContrast` in `StatusCell`).

Rules:

- **Every new brush key goes into the map or the transparent list.** A key that is missing keeps its dark colour in a contrast theme.
- **Every new effect key is set to `$null`** beside `PanelShadowEffect` and `DeepShadowEffect`.
- **Store plain values.** Create anything you put in `$window.Resources` with `[Type]::new(...)` or take it from a static property. `New-Object` output and pipeline output reach the dictionary wrapped in a PSObject, and every `DynamicResource` that reads them fails ("'1,1,1,1' is not a valid value for property 'BorderThickness'").
- **Check light and dark contrast themes.** Contrast themes can be light (white window) or dark (black window); both must work.

## 11. Motion

| What | Motion | Duration |
|---|---|---|
| Command list, shortcut sheet, toast (`RisePanel`) | Fade in and rise 6 px | 140 ms |
| Overlays and toast closing (`$hideLayer`) | Fade out | 100 ms |
| Toast | Stays, then hides | 2 s |
| Busy dot on a tab | Breathes (scale 1.31, opacity 0.31), back and forth | 0.7 s each way, while running |
| Activity bar | Sweeps left to right | 1.2 s, repeating while running |

- Motion runs only while Windows animation effects are on: XAML triggers check `SystemParameters.ClientAreaAnimation`, and the controller reads it once into `$animate`. With effects off, overlays appear and disappear at once, the dot is still, and the activity bar rests in the middle.
- Nothing else moves. Switching between the tiles and a view, opening and closing a result group, a switch's knob, and the gauge arcs all change at once.
- Motion is short and interruptible. Reopening an overlay while it fades out brings it back at full opacity and hit-testing.
- Only "busy" repeats. Nothing else loops, bounces, or moves to attract attention.
- **A storyboard cannot animate a transform written inside a `ControlTemplate`**: WPF freezes and shares it, and the action fails with "Cannot animate '(0).(1)' on an immutable object instance". Give the animated element its transform through a `Setter` in its own `Style` (see the busy dot and the activity bar).

## 12. Layout and scaling

Top to bottom, the window is:

| Region | Height | Notes |
|---|---|---|
| Title bar | 36 | Row 0 of `RootGrid` |
| Command bar | 46, with 4 px above and 10 px below | Row 1; at most 640 wide, centred, 16 px from the sides in a narrow window |
| Tab row | 38 (a 28 chip, then the marker) | Row 0 of the `WorkspaceTabs` template, centred |
| Gauge row | 68, with 4 px above; 0 when empty | The `TabControl`'s `Tag` |
| Workspace panel | the rest of the workspace row, 8 px below the gauges | Heading row, then the selected tab's content |
| Grip | 8 | Row 1 of the workspace grid, between the two panels |
| Results panel | the results row | |

- **Window size.** On launch the window fits the screen's work area: minimum 800x560 (or the work area if smaller), default 1240x860, and at most the work area less 24 px. Window size and the grip position are not saved.
- **Maximized**, Windows pushes the frame 8 px past each screen edge, so the content steps in by 8 px and 28 px of the 36 px caption strip stay on screen.
- **Workspace and results** split 13 to 12 (each at least 150 high), resizable with the grip. The workspace row holds the tab row, the gauges, and the workspace panel, so the panel gets less room when gauges are shown.
- **Tabs** scroll: each tab (and each section of the Active Directory tab) is a `ScrollViewer` with `Style="{StaticResource WorkspaceScroll}"` whose first child is a grid at least 700 wide and as wide as the viewport, and inside it the content with a 6 px side margin so focus halos are not clipped. Keep that pattern for new tabs, so wide windows stretch and narrow ones scroll.
- **Tab row**: the gap between tabs is the chip's 11 px side padding inside the `TabItem` template, and the separator is a column of the same template. Never set `Margin` on a `TabItem` or in a `TabItem` style: `TabPanel` takes it off the item's slot twice, which clipped the selected tab before 0.21.1 (`Gui.Tests.ps1` checks this). The row holds five tabs in 0.23.0. It is still a `TabPanel`, so it wraps onto a second row when the window is narrower than the tabs need; the tab widths were not measured again for 0.23.0.
- **Tiles** are in `UniformGrid`s with four columns, so they shrink with the window; a description that does not fit ends in an ellipsis.
- **Gauges** share the row equally (a `UniformGrid` with one row).
- **Sizes to check**: 1240x860 at 100 percent; 1240x792 at 125 percent and 1240x648 at 150 percent (the launch sizes on a 1920x1080 screen); a narrow window at the 800 minimum; maximized. No 0.23.0 record of these checks is kept in this guide; make the captures of section 15 before a release.
- The window sets `UseLayoutRounding`, and borders and edges set `SnapsToDevicePixels`, so lines stay sharp at 125 and 150 percent. Keep both.

## 13. Controller hooks

All of these are inside `Show-KNATMainWindowCore`. The UI helpers only read and change WPF state; none starts an action except `$runPaletteItem`, `$invokeEnterAction`, `$pressButton`, and `$runInventoryKind`, which raise an enabled button's Click event.

UI helpers from 0.21.0, still in use:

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
| `$copyToClipboard` | Puts text on the clipboard, shows the toast, reports failure in the status line |
| `$findCell`, `$getCellText` | Find the table cell under the pointer or focus and read its shown text |
| `$useRecentTarget`, `$fillRecentMenu` | Build the Recent menu and fill the target field from it |
| `$openOverlay`, `$closeOverlay` | Open or close the command list or shortcut sheet, keeping focus; closing the command list empties the command bar |
| `$describeButton`, `$getOwningTab` | Read a button's label, access key, and icon; find the workspace tab an element is in |
| `$buildPaletteItems`, `$refreshPalette`, `$runPaletteItem`, `$openPalette` | The command list. `$openPalette` runs when the command bar gets keyboard focus; `$refreshPalette` adds the "Connect to <name>" row |
| `$newShortcut`, `$openShortcutSheet` | The shortcut sheet |

Added in 0.23.0, in the "Endpoint page (0.23.0)" block unless noted:

| Helper | Purpose |
|---|---|
| `$readIdentityFlag` | Reads an identity flag as true only when it is the Boolean `true`; fills `$state.AdminAvailable` and `$state.ElevationRecommended` once at startup |
| `$adminOnlyControls` | The tiles and buttons that need an admin session (section 6) |
| `$refreshEndpointControls` | Runs at startup and after every action (from `$setBusy`): keeps the admin-only controls off without an admin session, and Log off user off without a listed user |
| `$endpointViews`, `$showEndpointView` | The views of the Endpoint page and the switch between them, with focus |
| `$statusToneWords`, `$getStatusTone` | The tone of a status word, for gauge values |
| `$newGauge`, `$updateGauges` | One gauge item (label, value, tone, series, dash, arc); the whole gauge row |
| `$getStatusColumn` | The column a result is grouped and counted by, or none |
| `$describeSession`, `$applySessions` | The text for one signed-in user; fill the signed-in user list |
| `$setEndpointState`, `$applyEndpointOverview` | The overview line's state dot and text; everything Connect found |
| `$selectComboTag`, `$pressButton`, `$runInventoryKind` | The read-only shortcut buttons on the tile views: pick an inventory view or assessment and press its Run button |
| `$endpointActionCatalog` | `Get-KNATEndpointActionDefinition`, keyed by action name |
| `$runEndpointFix` | Starts a fix: at once, or after the signed-in check when the catalog marks it disruptive |
| `$continueEndpointFix` | Runs when that check has finished: decides whether to ask, and queues the fix |
| `$getEndpointConfirmationText`, `$askEndpointConfirmation` | The question before a disruptive fix (default answer No) |
| `$startEndpointAction`, `$startPendingEndpointAction` | Run `Invoke-KNATEndpointAction` in the worker, not cancellable; start the queued fix |
| `$getServiceName`, `$runServiceFix` | Validate the service name and start a service fix |
| `$relaunchElevated` | Starts KNAT elevated and closes this window if that worked |
| `$getNumberedTabs` (beside the command list code) | The tabs that are shown, for Ctrl+1 to Ctrl+9 |

Original helpers changed in UI ways: `$writeStatus` takes `-Tone` and `-Lead`; `$setResults` takes `-Lead`, groups the rows (it calls `$getStatusColumn` and gives the table a grouped view), and calls `$updateGauges`; `$markInvalid` and `$clearInvalid` also fill and clear the error line and the label colour; the busy state (`$setBusy`) also sets the running tab's `ItemStatus`, the activity bar, and Cancel, and calls `$refreshEndpointControls`; status calls pass a tone.

`$completeAction` runs one hook after the busy state is left: an `OnComplete` callback may put a script block in `$state.ChainedAction`. The Tanium tab uses it to save a remembered token and to start the answer wait; `$continueEndpointFix` uses it to start the fix after the signed-in check. The Tanium helpers of 0.22.0 are unchanged in name (`$getTaniumToken`, `$checkTaniumToken`, `$getTaniumCertificate`, `$newTaniumVariables`, `$getTaniumPayload`, `$applyTaniumOutcome`, `$refreshTaniumTokenState`, `$showTaniumSetupStatus`, `$refreshTaniumControls`, `$fillTaniumCertificates`, `$startTaniumTokenSave`, `$startTaniumQuestionWait`).

Rules for new hooks: keep them in the controller next to related helpers; never call an action command from a UI helper; a fix goes through `$runEndpointFix` and nothing else; respect `$animate` for anything that moves; add new element names to `$requiredControls` or `$uiControlNames`; and say in the change report that a hook was needed.

## 14. WPF and PowerShell pitfalls

- A storyboard cannot animate a transform declared inside a template; use a Style setter (section 11).
- Values stored in a resource dictionary from PowerShell must be plain: use `[Type]::new()` (section 10).
- `CornerRadius` larger than half the height draws an ellipse; use half the height (section 5).
- A `TextBox` template must not bind the `PART_ContentHost` margin to `Padding` (section 6).
- A `TabItem` must never carry a `Margin`; `TabPanel` takes it off twice (section 12).
- `StrokeDashArray` counts in multiples of the stroke width, not in pixels, and its text form needs a period as the decimal mark. Build it with `ToString('0.###', [Globalization.CultureInfo]::InvariantCulture)`, as `$newGauge` does; `GuiEndpoint.Tests.ps1` runs `$newGauge` under the de-DE culture to hold this.
- A list passed to a constructor through `New-Object -ArgumentList` is wrapped with a leading comma: `-ArgumentList (,$list)` (see the `ListCollectionView` in `$setResults` and `$refreshPalette`).
- Grouping a `DataGrid` is done on the view, not on the grid: give `ItemsSource` a `ListCollectionView` with a `PropertyGroupDescription`. The grid's `IsGrouping` then turns on the tree row style and the 26 px rows. The table style sets `VirtualizingPanel.IsVirtualizingWhenGrouping`; keep it.
- A trigger bound to `{x:Static SystemParameters.HighContrast}` (the `Panel` outline, the pill outline in a selected row) follows the real system setting. A High Contrast simulation that only re-runs the controller's block does not fire it (section 15).
- In a `DataTemplate`, a named `Run` can be the target of a trigger `Setter`; use that to add optional inline text such as "new".
- WPF shows keyboard focus visuals only after real keyboard input; a script that calls `Focus()` will not show the `FocusVisualStyle` ring.
- `DataGrid` creates rows only when they are in view. Call `ScrollIntoView`, let the dispatcher run, then read the row container.
- PowerShell 5.1: no `?:`, `??`, `?.`, `&&`, or `||`; `[Type]::new()` is fine. Under `Set-StrictMode -Version Latest`, reading a property that does not exist throws, so test with `$object.PSObject.Properties['Name']` first (`$describeSession` and `$readIdentityFlag` do).
- `pwsh -File script.ps1 -List a,b` passes `a,b` as one string; split it inside the script. A value that starts with a dash can be read as a parameter name (`-max` matched `-Maximize`).
- Line-ending checks: Git Bash `grep` and `awk` hide carriage returns; count `\r\n` with Python or PowerShell instead.
- Under strict mode, dot access to a missing key of an ordered dictionary (the effective configuration) throws, for example `$c.Tanium.api.enabled` when `api` is absent. Read optional settings through a helper that uses the indexer (`Get-KNATTaniumApiSettings`), as the controller does for `Identity['administrativeAccountSuffixes']`.
- `PasswordBox.SecurePassword` hands out a new `SecureString` each time; dispose every copy, and clear the box when the window closes.

## 15. Verifying a UI change

Run these before reporting a change, in both Windows PowerShell 5.1 and PowerShell 7 where a host is named:

1. **Files**: ASCII, CRLF, no BOM, no stray LF. For example, in Python: `b = open(p, 'rb').read(); b.count(b'\r\n'), b.count(b'\n') - b.count(b'\r\n'), any(c > 127 for c in b), b[:3] == b'\xef\xbb\xbf'`.
2. **Parse**: `[System.Management.Automation.Language.Parser]::ParseFile(<path>, [ref]$null, [ref]$errors)` reports no errors in both hosts.
3. **Load**: `.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru` returns a session whose `ModeState` is `Ready`, in both hosts (the same check as `Start-KNAT -Mode Gui -NoGuiShow`).
4. **Tests**: run the suites: `Tests\Invoke-KNATAllSelfTests.ps1` (the foundation and runtime self-tests) and `Invoke-Pester -Path '.\Tests\Unit'` with Pester 3.4.0. The GUI subset is `Tests\Unit\Gui*.Tests.ps1`. `GuiEndpoint.Tests.ps1` is the one that pins this build: the tab order and the collapsed Diagnostics tab, the three Active Directory sections, the command bar and its list, the absence of a status bar, the eight tiles and seven views, the gauge bindings, the group style, the token values and the ban on literal colours, the admin-only list, the fix path (through `Invoke-KNATEndpointAction`, forced, not cancellable, with no state-changing cmdlet in the controller), the signed-in rule, the Enter map, the command list's read-only rule, the one tone of a status word in pills, group headers, and gauges, and the Alt keys of the Endpoint tab (no letter twice among the controls on show together). The suites run live read-only inventory queries of the local computer. If a live query fails (the BitLocker status query has done so on a build machine where BitLocker is off), compare with the previous release on the same machine, and report such failures as environmental.
5. **Offscreen render**: `..\dev-tools\render-window.ps1 -XamlPath <MainWindow.xaml> -Width 1240 -Height 860 -Tab Endpoint -Rows 20 -Out <png>` loads the XAML alone, selects a tab by the start of its header, puts synthetic rows in the result table, and saves a `RenderTargetBitmap` of the window body from a host window placed off screen. `dev-tools` sits beside the source trees and is not part of the package. It is quick and touches nothing, but it runs no controller code: there are no gauges, no grouping, no overview text, and no High Contrast mapping in its picture. Use it for tokens, sizes, radii, the tab row, the tiles, and the background.
6. **Look at the window.** Judge the final result only from PrintWindow or `RenderTargetBitmap` captures of KNAT's own window. Put the Endpoint tab beside `reference.png` at a similar size and check, as the spec's section 8 lists: the colour tokens and the gradient, the region heights and gaps, the corner radii, the gauge rings, the selected tab's marker, the group headers and tree connectors, the glows and contour lines, and that there is no status bar. Then capture at least: first launch (tiles, not connected), connected (overview line and gauges), each tile view, a normal account (admin notice, locked tiles), the command list (empty, with a computer name typed, with no match), a grouped result with one group closed, a flat result, running, failed, rejected input, the copy menu and toast, the recent menu, the shortcut sheet, maximized, a narrow window, and a light and a dark contrast simulation. Do this at 100, 125, and 150 percent, and look at every image.

`..\dev-tools\gui-harness.ps1` drives the real window with synthetic local operation records and one live Computer Summary of the local computer. It was written for 0.20.0; check that it still finds its controls before relying on it for 0.23.0.

How to stage and capture the real window with a temporary scratch script that is not part of the package (the method of the 0.21.0 captures):

- Import the module, hook the window's `ContentRendered` from inside the module scope (`& (Get-Module KNAT) { ... }`) so the script sees the controller's variables, and start `Show-KNATMainWindowCore` as usual.
- Block real input while the script drives the window: `[System.Windows.Input.InputManager]::Current.add_PreProcessInput(...)` and cancel key, text, mouse button, and wheel events. Remove the handler at the end.
- Stage states with the controller's own helpers and synthetic rows, never by running a real action against another computer and never by pressing a fix: for example `& $setResults ...` with rows that have two State values (a grouped tree), `& $writeStatus ... -Tone Warn`, `$state.EndpointOverview = <a synthetic overview>` followed by `& $updateGauges`, `& $showEndpointView 'Power'`, and `$state.AdminAvailable = $false` followed by `& $refreshEndpointControls`.
- Capture with `RenderTargetBitmap` at `96 * scale` DPI and save as PNG. Menus and tooltips are separate popups: render each popup's child and draw it at its screen offset.
- A screen smaller than the window caps the window size. In the scratch script only, add an `HwndSource` hook for `WM_GETMINMAXINFO` (0x0024) that raises the maximum track size (`Marshal.WriteInt32` at offsets 32 and 36), then set `Width` and `Height`.
- Simulate High Contrast without changing a system setting: take the text of the controller's High Contrast block, replace `[Windows.SystemColors]::$systemBrushName` with a lookup in a test palette (or keep the system colours for a light theme), and dot-source it against the loaded window. Build the palette brushes with `[System.Windows.Media.SolidColorBrush]::new(...)`. The XAML triggers on `SystemParameters.HighContrast` do not fire in a simulation, so the `Panel` outline and the outlined pill of a selected row are missing from it; leave those two for the person at the machine.
- The Windows session must be connected. In a disconnected remote session, `RenderTargetBitmap` draws nothing, even for a plain `DrawingVisual`. Check with `qwinsta` (the session shows `Active`, not `Disc`).

Some things cannot be scripted and need a person at the machine: keyboard focus rings after pressing Tab, snap layouts, a real High Contrast theme, the relaunch-as-administrator prompt on an admin account, and every fix against a real endpoint (restart, shut down, and log off are only ever simulated on the build machine).

## 16. Where the build differs from the chosen design (reference.png / KNAT-UI-SPEC.md)

Layout (the first, fourth, and fifth follow the user's 0.23.0 decisions in section 2):

- The Endpoint page is the target row, the overview line, and action tiles, not the arena's form row of Target, Inventory view, and Run Inventory, because the user chose action tiles. The inventory form is the Inventory tile's view.
- The "More filters" popover was not built. Every inventory filter and option shows in the Inventory view; the option toggles are switches, as the spec asked.
- The Target field carries the Recent button, not the arena's "answered 14:22" tag.
- The tab row is Endpoint, Active Directory, Tanium, Operations, DRA. The reference shows the nine tabs of 0.22 in three groups.
- On the Endpoint tab the first gauges are Uptime and Signed in; the arena's row was the result total and three status counts.

Gauges and results:

- Gauge panels are 68 high, not 76, and there can be up to five, not four.
- A gauge's arc takes a chart series colour and its value takes the status colour, as `reference.png` shows. The spec's text asks for the arc in the status colour; the picture was followed.
- Status words still sit in pills, in grouped rows too (the reference has none). Flat rows have no 3 px status edge and no SemiBold status text.
- Tree rows show every generated column in the table's 13 px text (names in `MonoFont`); the arena drew a name and a 12 px muted description.
- The summary line is the status line: one line with a dot ("<action> completed with N result(s) in <duration>."), not a summary of the result beside separate status messages.

Look:

- Letter spacing is not applied (a WPF `TextBlock` has none).
- The panel shadow is one `DropShadowEffect` (`DeepShadowEffect`: blur 36, depth 18, opacity 0.55) standing in for the spec's CSS shadow (`0 30px 60px -24px`), which has a negative spread that WPF cannot draw.
- The primary button's glow is a blurred shape under the lower part of the button (`BlurEffect` 30), not a shadow with offset 6 and blur 18.
- The two top glows are placed at fixed distances from their corners and the bottom glow at 58 percent of the width, 91 px below the edge. This equals the spec's percentages at 1200x760 and differs at other sizes.
- Small sizes: the focused command bar has a 1 px `FocusBrush` edge inside its 4 px halo (other fields and the spec have a 1.5 px ring); the page subtitle is 13 (spec 12.5); keycaps are 11.5 with padding 6,4,6,3 and a bottom edge (spec 11, padding 2 x 8); mono text takes the size of its surroundings (spec 12.6); the group caret is the 16 px chevron icon (spec 11); panel padding is 12,10,12,0 and 14,12,14,10 (spec 12 and 14).
- The tab row can wrap onto a second row in a narrow window; the reference shows one row.

Kept from Ember:

- In High Contrast the primary button uses the plain button style instead of a highlighted gradient.
- Long cell text is trimmed with an ellipsis and shows the full value in a tooltip.
- There is no Windows 11 snap-layout flyout on the maximize button, because KNAT draws its own caption buttons.
- Maximized, 28 px of the 36 px caption strip stay on screen.

## 17. Recipes

**Add a colour.** Add a `SolidColorBrush` key in the right group at the top of `MainWindow.xaml`, or in the 0.23.0 block, with a comment on its use. Read it with `{DynamicResource ...}`. Add it to the High Contrast map or the transparent list. Measure its contrast against every surface it sits on and add the pair to section 4.

**Add a panel.** Put a `Grid` where the panel goes, and in it a `Border` with `Style="{StaticResource PanelShadow}"` followed by a `Border` with `Style="{StaticResource Panel}"` that holds the content and sets its own `Padding`. Do not add a border or a second shadow.

**Add a button.** Use the implicit style, or `PrimaryButton` only if it is the row's main read-only action. Put an icon `Path` before the label, an underscore before a free access key (section 8; on the Endpoint tab a test fails when two controls on show together share a letter), and set `AutomationProperties.Name` when the content is not plain text. Add the name to `$requiredControls` and the control to `$actionButtons`, so it is off while an action runs. For a read-only action that belongs in the command list, add its name to `$paletteActions`; never add a fix, a write, or a submit action. The shortcut sheet picks up its access key from the tab.

**Add a fix button.** A fix changes a computer, so it has more steps and stricter rules:

1. The action must be in `Get-KNATEndpointActionDefinition`; the catalog decides whether it is disruptive. A new action is a backend change, described in `Documentation\ENDPOINT-ACTIONS.md`, not a UI change.
2. In the XAML, add a plain `Button` (never a `PrimaryButton`) to the view it belongs to, with a tooltip that says what it does to the computer.
3. In the controller, add its name to `$requiredControls`, and the control to `$actionButtons` and to `$adminOnlyControls`.
4. Its Click handler calls `& $runEndpointFix -Action '<catalog name>' -Label '<text>'`. The label is the action name in the status line, in Session History, and in the question. Pass `-Extra @{ Name = ...; SessionId = ...; ProcessId = ... }` for what the action needs (only those three keys are passed on), and `-AlwaysConfirm` when the operator must be asked even with nobody signed in. Check typed input first with `$prepareInput` and `$failInput`, as `$runServiceFix` does.
5. Never add it to `$paletteActions` (the command list) or to `$enterActions` (the Enter-key map), and never call a state-changing cmdlet from the controller.
6. Add its name to `$script:AdminOnlyNames` in `Tests\Unit\GuiEndpoint.Tests.ps1`: the test compares that list with `$adminOnlyControls` exactly.

**Add a tile and its view.**

1. In `EndpointHomeView`, add a `Button` to one of the two `UniformGrid`s with `Style="{StaticResource Tile}"` or `TileSmall`, an `x:Name` ending in `TileButton`, the icon geometry in `Tag`, the title in `Content` with an underscore before a free letter, and the one-line description in `AutomationProperties.HelpText`. Each grid has four columns; a fifth tile in a grid starts a new row.
2. Beside the other views, add `<StackPanel x:Name="Endpoint<Name>View" Visibility="Collapsed">` with the view's rows (the field-row `Grid` pattern below).
3. In the controller: the tile's name in `$requiredControls`, the view's name in `$uiControlNames`, an entry in `$endpointViews` (`Element`, `Title`, `Tile`, and `First`, the control that takes focus), and `$controls.Endpoint<Name>TileButton.Add_Click({ & $showEndpointView '<Name>' })`. The Back row, Alt+Left, and focus need nothing more.
4. A tile that only makes sense in an admin session also goes in `$adminOnlyControls` and `$actionButtons`, and in the test's list.
5. Update the tests that pin the page: the tile count, the first four tile names, and the view list in `GuiEndpoint.Tests.ps1`, and the name list in `Gui.Tests.ps1`.

**Add a field.** Put it in a field-row `Grid`: its `FieldLabel` text in row 0 and the control in row 1 of the same column, with the row's one `FieldError` line in row 2. `$getFieldParts` finds the label and the error line from there (it climbs at most three parents). Set `AutomationProperties.Name`, `Tag` for a placeholder, and `MonoFont` for names, IDs, and paths. Reject input only through the existing path: `& $failInput <control> <message>` in the input helper the action's prepare step runs (such as `$getTarget`); `$rejectInput` then shows the error line, the red label, and the Warn status. To let Enter run the row's read-only action, add the field to `$enterActions` and, for a button that is not there yet, to the allow-list of the test "maps Enter only to read-only buttons" in `GuiResponsiveWorkspace.Tests.ps1`.

**Add a tab.** Give the `TabItem` a `Header` (it is also the page heading), an icon `Geometry` in `Tag`, a subtitle in `AutomationProperties.HelpText`, and the `ScrollViewer` plus 700-minimum grid pattern. Add `AutomationProperties.ItemType="GroupStart"` to draw a separator before it. Ctrl+number and the command list follow the order of the tabs that are shown, and Ctrl+number stops at 9. A gated tab ships disabled with "(Parked)" in its header and `IconPause` (DRA, Tanium); the controller renames it and swaps the icon only when its gate is the Boolean `true`. A rarely used tab can ship with `Visibility="Collapsed"`, like Diagnostics: it has no place in the row and no number, and the command list's "Go to" group opens it. Update the tab-order test in `GuiEndpoint.Tests.ps1`.

**Add a section to the Active Directory tab.** Add a `TabItem` with `Style="{StaticResource SegmentTab}"` to `DirectoryViewTabControl`, with the same `ScrollViewer` pattern. Its read-only buttons can go in `$paletteActions`; they are listed under "This tab" for the whole Active Directory tab. Update the section test in `GuiEndpoint.Tests.ps1`.

**Add a gauge.** Add one `& $newGauge <label> <value> <tone> <series> <fraction>` to `$updateGauges`, inside the limit of five. Tone is Ok, Warn, Bad, Accent, or empty; series is 1 to 4; the fraction (0 to 1) is the arc. A fifth series colour needs a brush key, a `DataTrigger` in `GaugeTemplate`, and an entry in the High Contrast map.

**Add a status word.** Add it in all three places of section 7 with the same tone: a `DataTrigger` in `StatusCell` (the pill: fill and text), a `DataTrigger` in `ResultGroupItem` (the group header), and the right list in `$statusToneWords` (the gauge value). The test of section 7 fails when one is missing. Then list the word in section 7.

**Add a column to group by.** Add its name to the candidate list in `$getStatusColumn`; order matters, because the first candidate with 2 to 8 different values wins. `GuiEndpoint.Tests.ps1` holds the cases.

**Add an overlay.** Use a `RisePanel` over a scrim, open and close it with `$openOverlay` and `$closeOverlay`, name its parts in `$uiControlNames`, add it to the list of layers in `$hideLayer`, make sure Esc closes it and focus returns, and capture it in every scale and contrast check.

## 18. History

- 0.21.0: guide created with the Ember build, after the elimination test.
- 0.21.1: Esc order (overlay, then the focused control, then cancel of a cancellable run), `StatusText` announced by its text, context-menu widths (238 to 420) with trimmed recent names, and command-list rows that do not take focus and use the hover text colors.
- 0.22.0: Tanium tab (parked by default), implicit `PasswordBox` style, `IconNodes`, Ctrl+9, `$state.ChainedAction`, and the nine-tab row that wraps at the 1240 default.
- 0.23.0: the "Indigo Beacon" look replaced Ember (new token values, Corbel and Segoe UI Black, 28 px controls, corners 4, 6, and 8, switches, duotone icons, the three-glow background with contour lines, `Panel` surfaces). The window became endpoint-first: the command bar with Connect, the Endpoint page with its overview line, tiles, views, fixes, and admin rules, one Active Directory tab with three sections, Diagnostics moved to the command list, the Health tab folded into a tile, gauges, grouped results, and no status bar. This guide was rewritten for it; the Ember board (`UI-DESIGN\final-look.html`) no longer applies.
