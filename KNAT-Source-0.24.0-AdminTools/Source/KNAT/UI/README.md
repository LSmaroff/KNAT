# KNAT WPF Interface

This folder holds the WPF window, `MainWindow.xaml`. Its controller is `Private\UI\Show-KNATMainWindowCore.ps1`. `Documentation\UI-DESIGN-GUIDE.md` explains the look ("Indigo Beacon", 0.23.0), every theme resource, each control's states, and the rules and recipes for extending the window. `Documentation\ENDPOINT-ACTIONS.md` is the design of the commands behind the Endpoint page.

The window runs in a dedicated single-threaded apartment (STA) runspace, and each action runs in a background worker so the window stays responsive. All module implementation helpers stay private.

Validate WPF availability without opening the window:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
```

Open the workspace:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui
```

## The window (0.23.0)

Version 0.23.0 made the window endpoint-first and replaced the 0.21.0 "Ember" look. Top to bottom:

1. **Title bar** (36 px, drawn by KNAT): the logo tile, "KNAT", the full name, the version and identity text (`SessionText`), and the caption buttons. Drag to move, double-click to maximize, Alt+Space for the window menu.
2. **Command bar** (`CommandBar`): a text box, `CommandPaletteTextBox`. Ctrl+K puts the cursor in it. While it has focus a list of matches (`CommandPaletteOverlay`) is open under it: "Connect to <name>" when a computer name is typed, this session's recent computers, the current tab's read-only actions, and the tabs.
3. **Workspace tabs** (`WorkspaceTabControl`): a centred row with a gradient marker under the selected tab.
   - **Endpoint**: one computer at a time (below).
   - **Active Directory**: three sections in `DirectoryViewTabControl`: Search AD, AD Tools, AD Reports.
   - **Tanium**: open by default since 0.24.0 ("Tanium (Parked)" and disabled only when a site closes the Tanium gates).
   - **Operations**: local operation history, read-only.
   - **DRA (Parked)**: disabled unless the DRA gate is open.
   - **Diagnostics**: not in the row (`Visibility="Collapsed"`). Open it from the command bar: Ctrl+K, type "diag", and choose Diagnostics under "Go to".
   Ctrl+1 to Ctrl+9 count only the tabs that are shown.
4. **Gauge row** (`GaugeItemsControl`): ring gauges. On the Endpoint tab after Connect: Uptime and Signed in. On every tab: Rows, and the most common status values of the result on show. At most five; the row is hidden when it has nothing to show.
5. **Workspace panel**: the selected tab's name as the page heading, then its content. Each tab scrolls when the window is small.
6. **Grip** (`ResultSplitter`): drag it, or focus it and use the arrow keys, to resize the workspace and the results.
7. **Results panel**: the view switch (Table, JSON, Session History), the status line (`StatusText`) with its dot, the busy bar and **Cancel** while an action runs, **Export Results**, and **Clear**.

There is no status bar. What it used to show is in the results header: the status line is also the summary of the last run (`ResultSummaryText` is still filled but is collapsed). The window closes from the title bar.

Results that have a status column are grouped by it. KNAT groups by the first of Status, State, Severity, IsMember, and Result that has 2 to 8 different values; each group has a header that opens and closes its rows and shows the row count. Other results are a flat table. The Table view shows arrays and nested objects as short text; the JSON view and export keep the original objects. Right-click a cell to copy a value or a row.

## The Endpoint page

- **Target and Connect.** Type a computer name (or a period for this computer) and press Enter or **Connect**. Connect is read-only: it shows whether the computer answered, who is signed in (each user as `username (DisplayName, Title) - State`, with the name and title from Active Directory), the operating system, and the uptime. The Recent button and Alt+Down list the computers used in this session. When the computer does not answer and Tanium is ready (`Tanium.api.serverUrl` saved, and a saved or typed API key), Connect queues **Look Up In Tanium** as its follow-up action (`$queueEndpointTaniumLookup`, `$startEndpointTaniumLookup`): `Get-KNATTaniumEndpoint -IncludePrimaryUser` for that name. `Get-KNATGuiTaniumEndpointSummary` turns the rows into the overview line (last seen, last user; name, IP address, operating system, model, serial number), and the rows are the results on show. The answer is dropped when the target changed meanwhile.
- **Tiles.** Ten tiles (0.24.0 adds Remote tools: Remote Desktop, Computer Management, Event Viewer, Services console, C$ share, GPResult report, BitLocker recovery key, your scripts, file copy, and the storage map; Software and updates gains uninstall and update install): Quick fixes (0.23.1: Flush DNS cache, Update Group Policy, Clear print queue, Restart print spooler, ConfigMgr machine policy, Restart Tanium client, each also in its own view), Remote PowerShell, Restart / log off, Policy and client refresh, Software and updates, Inventory, Health checks, Processes and printing, Services. Remote PowerShell opens a separate PowerShell window connected to the computer. Each of the others opens a view of the page; the **Actions** button or Alt+Left goes back to the tiles.
- **Admin-only controls.** Remote PowerShell and every fix need an admin account (a name ending in one of `Identity.administrativeAccountSuffixes`, shipped as `.adw` and `.adf`) and KNAT run as administrator. Otherwise they are greyed out with the reason as a tooltip, and a notice line says so. KNAT never asks for other credentials. On an admin account that is not elevated, KNAT offers **Relaunch as administrator** (a button, and a question when the window is first shown).
- **Fixes.** Restart and Shut down, Log off user, Update Group Policy, the six ConfigMgr client actions, Restart Tanium client, service Start, Stop, and Restart, End process, Clear print queue, and Flush DNS cache. A fix that does not interrupt a user starts at once. Restart, Shut down, and End process first read who is signed in and ask only when somebody is, or when that could not be read; Log off user always asks, and needs a user from the signed-in list (a session without an ID is refused with the reason under the row). The question names the users and its default answer is No. A fix cannot be cancelled once it starts, the window cannot be closed until it finishes, and every fix is recorded in Operations and in Session History.

## What is read-only and what changes something

Connect, inventory, health, directory, operation-history, Tanium read, and diagnostic-snapshot actions are read-only. Directory result limits are bounded to 500 records. Management-server names stay excluded unless the operator selects the matching health-assessment option.

These GUI actions write data, submit changes, or change a computer, and each needs an explicit operator action:

- The fixes on the Endpoint page change the target computer (see above and `Documentation\ENDPOINT-ACTIONS.md`). Remote PowerShell opens a console window on the operator's computer.
- Export Results writes the shown results to a local JSON or CSV file. The path goes through `Resolve-KNATLocalGuiExportPath`, which rejects UNC (`\\` and `//`), URI, provider-qualified, drive-relative, wildcard, and mapped-network paths. A PowerShell drive is resolved to its real folder first, and drives that cannot be identified as local are rejected. JSON exports are always an array and write dates as ISO 8601 text.
- Write Health Report (Endpoint page, Health checks view) writes a local CSV or JSON report under the `Export-KNATHealthReport` path rules.
- Create Support Bundle (Diagnostics) writes a local ZIP under the `Resolve-KNATLocalSupportBundlePath` rules.
- Create DRA Handoff Artifact, Preview DRA Group Moves (-WhatIf), and Execute DRA Group Moves are on the DRA tab, which stays disabled while `DRA.enabled` is false (the shipped value). Group moves also need `DRA.allowGroupMove`, a validated plan, a change ticket and a reason, and the typed confirmation phrase. A batch stops submitting after the first `SubmissionFailedOrUnknown` row and records the remaining rows as `NotSubmitted`. Each DRA gate opens only for the Boolean value `true`; text such as `"false"` keeps it closed. Once a batch is submitted, Execute stays off and the phrase is cleared for that plan, whatever the outcome; import and validate the plan again before another execution.
- Remember on this PC, Forget Saved Token, and Ask Live Question are on the Tanium tab, which stays disabled while `Tanium.api.enabled` is false (the shipped value). Remember saves the typed token (DPAPI, current Windows account) only after a successful Test Connection and only while `Tanium.api.allowTokenPersistence` is true; Forget deletes the saved token after a Yes/No prompt. A live question needs `Tanium.api.allowLiveQuestions`, a sensor from the allow-list, and a Yes/No warning prompt; endpoints run the sensor, and the question cannot be cancelled once issued.

Read-only actions can be cancelled with **Cancel** or Esc; a cancelled action keeps the previous results. The fixes and the background write and submit actions cannot be cancelled midway, and the window cannot be closed until they finish. CSV exports and CSV health reports put an apostrophe in front of text that starts with `=`, `+`, `-`, `@`, a tab, or a line break, so spreadsheet programs show it as text instead of evaluating it.

Invalid input marks the field with a red ring, shows the reason under the row and as a tooltip, moves focus to the field, keeps the current results, and is recorded as `Rejected` in Session History. Inputs that do not apply to the selected view are disabled.

## Keyboard

Ctrl+K goes to the command bar; F1 lists the shortcuts for the current tab; Ctrl+1 through Ctrl+9 switch tabs; Alt+Left goes back to the Endpoint tiles; Alt plus an underlined letter presses a button or tile; Esc closes an open list or sheet, and otherwise stops a cancellable run. Enter in a query field runs that field's read-only action: Enter in the Target field connects, and Enter in the service and process boxes lists.

Fixes are never in the command list and never run from Enter. The command list is built from the read-only allow-list `$paletteActions`, and the Enter-key map `$enterActions` names read-only buttons only; tests hold both.

High Contrast themes use system colors only, and the Windows animation setting is respected.

## Control names

The controller finds every control by its `x:Name` at launch and stops with "The KNAT main-window control '...' was not found" when one is missing, so never rename one without changing the controller and the tests.

- A name is the area, what the control is for, and its type: `EndpointServiceNameTextBox`, `DirectoryMatchModeComboBox`, `HealthOverwriteCheckBox`, `OperationsRefreshButton`, `TaniumQuestionHintText`. The areas are `Endpoint`, `Health`, `Directory`, `Tanium`, `Operations`, `DRA`, `Diagnostic` and `Support`, `Result`, `CommandPalette`, `Shortcut`, `Title`, and `Toast`.
- Switches are still `CheckBox` controls and keep `...CheckBox` names. The Tanium token field is `TaniumApiTokenBox` (a `PasswordBox`).
- The health controls moved onto the Endpoint page in 0.23.0 and kept their `Health...` names. The command list kept its `CommandPalette...` names.
- Workspace tabs are `<Area>WorkspaceTabItem`; the Active Directory sections are in `DirectoryViewTabControl`; the result views are in `ResultViewTabControl`.
- On the Endpoint page a tile is `Endpoint<Name>TileButton` and its view is `Endpoint<Name>View` (`EndpointPowerTileButton` and `EndpointPowerView`). The overview line is `EndpointStateDot`, `EndpointStateText`, `EndpointUserText`, and `EndpointSystemText`; the ConfigMgr actions are `EndpointCcm...Button`.
- A few names from the first versions have no area: `TargetTextBox`, `SummaryButton`, `ExportButton`, `ClearButton`, `StatusText`, `SessionText`, `OutputTextBox`.
- In the controller, a control that an action reads or presses is listed in `$requiredControls` and reached as `$controls.<Name>`; a UI-only element (a view, the overview texts, an overlay, the gauges) is listed in `$uiControlNames` and reached as `$ui.<Name>`.

## Adding to the window

`Documentation\UI-DESIGN-GUIDE.md`, section 17, has the full recipes. The two that are specific to the Endpoint page:

### A tile and its view

1. In `EndpointHomeView`, add a `Button` to the five-column top `UniformGrid` or the four-column second one with `Style="{StaticResource Tile}"` (54 high) or `TileSmall` (40 high). `Tag` is the icon geometry, `Content` the title (an underscore marks its Alt key; pick a letter that no tile, Connect, Export Results, or Clear uses, because a test fails on a letter used twice among the controls on show together), and `AutomationProperties.HelpText` the one-line description shown under the title.
2. Beside the other views, add `<StackPanel x:Name="Endpoint<Name>View" Visibility="Collapsed">` with the view's controls.
3. In the controller, add the tile's name to `$requiredControls` and the view's name to `$uiControlNames`, add an entry to `$endpointViews` (`Element`, `Title`, `Tile`, and `First`, the control that takes focus when the view opens), and wire the tile: `$controls.Endpoint<Name>TileButton.Add_Click({ & $showEndpointView '<Name>' })`. The Back row and Alt+Left then work without more code.
4. A tile that needs an admin session also goes in `$adminOnlyControls` and `$actionButtons`.
5. Update `Tests\Unit\GuiEndpoint.Tests.ps1` (the tile count, the tile names, the view list) and the name list in `Tests\Unit\Gui.Tests.ps1`.

### A fix button

1. The action must be in the catalog that `Get-KNATEndpointActionDefinition` returns; the catalog also says whether the action is disruptive. A new action is a change to the commands, described in `Documentation\ENDPOINT-ACTIONS.md`.
2. In the XAML, add a plain `Button` (never a `PrimaryButton`) to the view, with a tooltip that says what it does to the computer.
3. In the controller, add its name to the required control list (`$requiredControls`), and the control to `$actionButtons` (off while an action runs) and to `$adminOnlyControls` (off without an admin session, with the reason as its tooltip).
4. In its Click handler, call `$runEndpointFix` with the action's catalog name: `& $runEndpointFix -Action 'ClearDnsCache' -Label 'Flush DNS cache'`. Pass `-Extra @{ Name = ... }`, `SessionId`, or `ProcessId` when the action needs one, and `-AlwaysConfirm` to ask even when nobody is signed in. `$runEndpointFix` does the signed-in check and the question for a disruptive action and runs `Invoke-KNATEndpointAction` in the background worker, not cancellable. Do not call a state-changing cmdlet from the controller.
5. Do not add the button to `$paletteActions` or `$enterActions`: fixes never go in the command list or the Enter-key map.
6. Add its name to `$script:AdminOnlyNames` in `Tests\Unit\GuiEndpoint.Tests.ps1`, which compares that list with `$adminOnlyControls`.

## Operations workspace

Version 0.19.0 added the read-only Operations tab for operation records stored on this computer. **List Operations** reads bounded history (row limit 1 through 1000, default 100) from the default KNAT Operations folder or from an existing local folder the operator enters, with optional exact function and status filters. Selecting a row fills in the operation ID without reading anything; **Show Detail**, **Current Progress**, **Progress History**, and **Target Results** read that operation through the public operation commands and display it in the shared Table and JSON views, where **Export Results** can save it locally. Show Detail lists the latest 10 failed or timed-out targets from at most the latest 1000 unsuccessful results, flattened into `FailedTargetSummary` with `FailedTargetTotal` and `FailedTargetSampleCount`. The operation list grows with the window. The tab cannot delete, purge, or stop operations and contacts no endpoint, directory, or DRA service. Since 0.23.0 the fixes of the Endpoint page are recorded here too.

## Diagnostics workspace

Diagnostics runs local-only diagnostic snapshots and writes local support ZIP files. Configuration and bounded local logs are opt-in. Since 0.23.0 it has no tab in the row; the command bar's "Go to" list opens it.

## DRA workspace

The DRA tab ships as "DRA (Parked)", disabled, while `DRA.enabled` is false; no DRA discovery or installer prompt runs at GUI startup in the shipped configuration. When an authorized override enables DRA, the tab reports optional vendor PowerShell Extension status, supports read-only object queries, and creates local handoff artifacts: a confirmed local JSON file with `SubmissionState = NotSubmitted` that does not connect to DRA or modify the directory. When extensions are missing and policy allows, the interactive window asks whether the user wants to select and launch authorized local installation media. KNAT does not bundle, download, or silently install DRA.

Operators may import and inspect a local CSV group-move plan and run offline validation. Online validation uses read-only DRA lookups. `Preview -WhatIf` and `Execute Moves` additionally require `DRA.allowGroupMove`, a current online-ready plan, and the command-line safeguards from `Invoke-KNATDRAGroupMove`.

Actual execution requires the exact plan-specific confirmation phrase and a final warning prompt. Results use the shared table, JSON, history, and local export controls. A submitted operation identifier can be refreshed from local operation records. The GUI does not retry or roll back moves.

## Tanium Gateway workspace (0.22.0)

Since 0.24.0 the Tanium tab ships open: `Tanium.api.enabled` and `Tanium.api.allowTokenPersistence` ship `true`. It is "Tanium (Parked)", disabled, with the pause icon, only when a site sets `Tanium.enabled` or `Tanium.api.enabled` to something other than the Boolean value `true` (read once at startup, as for DRA). Open, it offers:

- **Set up Tanium** (0.24.0): three numbered fields. (1) `TaniumServerTextBox` and **Save Address** write `Tanium.api.serverUrl` to the user's settings (`Set-KNATTaniumServerUrl`); the window then updates the effective configuration and `$taniumSettings` in place, so no restart is needed. Until an address is saved, every Tanium read button is disabled. (2) The API key in the password box. (3) `TaniumKeyExpiryTextBox`: a date or a number of days (`ConvertTo-KNATTaniumExpiryDate`), required with a typed key. After a successful **Test Connection** the expiry is recorded (`Set-KNATTaniumApiTokenExpiration`) and, with **Remember on this PC** (on by default), the key is saved. `TaniumTokenExpiryBanner` shows the recorded expiry in the Ok, Warn, or Bad colours, and an expiring or expired key is also reported once at startup. **How to get an API key** (`TaniumTokenHelpButton`) shows or hides the six-step tutorial (`TaniumTokenHelpPanel`), which is open until a key is saved and opens again when Tanium rejects the key; it shows this PC's IPv4 address (`Get-KNATLocalIPv4Address`) with **Copy Address**.

- **Connection**: **Test Connection** (it calls `Test-KNATTaniumConnection -Diagnose`: when no answer comes back, the step-by-step network check becomes the result rows, in step order with an `Outcome` pill: address, name, proxy, port, TLS, a test request without a key, what KNAT's own request reported, and "What this means"; that last row is selected, and its text is the status line), and `TaniumSmartCardCheckBox` (**This server needs my CAC/PIV certificate**), which saves `Tanium.api.clientCertificateMode` with `Set-KNATTaniumClientCertificateMode` and takes effect at once (the mode is read through `$testTaniumSmartCard` each time, never fixed at startup); in `SmartCard` mode without a pinned thumbprint, a client-certificate picker with **Find Certificates** follows it. A search or lookup that gets no answer sets the status line to point at **Test Connection**. With `Tanium.api.allowTokenPersistence`, **Remember on this PC** and **Forget Saved Key** appear; an empty key box then uses the saved key.
- **Find computers** (0.24.0): `TaniumSearchFieldComboBox` (the `-By` values of `Find-KNATTaniumEndpoint`), `TaniumSearchMatchComboBox`, `TaniumSearchValueTextBox`, and **Find Computers**. Choosing **Any sensor...** shows `TaniumSearchSensorPanel`: the sensor name box, a pick list, and **Load Sensor List** (`Get-KNATTaniumSensor`; the results table lists the sensors, the pick list leaves out hidden ones). Enter in the value or sensor box searches. Both buttons are Tanium reads: disabled until a server address is saved and while an action runs. The "Include primary user" switch below applies to the search too.
- **Open in Endpoint**: double-clicking a result cell, or the results context-menu item, opens a computer row in the Endpoint tab and presses Connect (`$openResultInEndpoint`). A row qualifies when it has `TaniumId` and `Name`, or a `DNSHostName` (Active Directory computers), and the name is a plain host name; the menu item is hidden for other rows.
- **Endpoints (cached Tanium data)**: **Look Up Endpoints** for up to `Tanium.api.maximumLookupNames` names (commas, spaces, or new lines), with the primary and last logged-in user only when that option is on, and **Installed Applications** for one computer with an optional name filter.
- **Computer groups**: **List Groups** (optional name, Exact or Contains) and **Groups for Computer** (one computer, from the Endpoints names).
- **Live question**: computers (at most 25) and a sensor from `Tanium.api.liveQuestion.sensorAllowList`. Disabled unless `Tanium.api.allowLiveQuestions` is true.

The token leaves the password box only as a SecureString copy for one background action, which disposes it. It is never logged, shown, put in Session History, recent targets, the command list, or the configuration, and a token that Tanium rejects is cleared from the box. Reads and the answer wait can be cancelled; Ask Live Question, saving, and forgetting the token cannot. Cancelling the wait stops KNAT from reading answers; the question continues on the Tanium Server until it expires. Enter runs Look Up Endpoints, Installed Applications, or List Groups from their fields; the command list holds the read actions only. `Documentation\TANIUM-GATEWAY.md` is the design of record and the operator guide.

- **Results (0.24.0, property sheet).** One result: only the cards (`ResultDetailPanel`, full
  height). `Get-KNATGuiDetailGroup` sorts the fields into groups and `Split-KNATGuiDetailGroup`
  lays the groups out in columns (about 300 px each, recounted when the pane changes width).
  Several: the key columns from `Get-KNATGuiKeyColumn` (status first, no bookkeeping or repeated
  columns, at most six), and under the table the cards of the selected row, at most 40% of the
  height. **Details** hides the cards; **All columns** shows every column. Both switches are
  hidden for one result. Values are formatted for reading by `ConvertTo-KNATGuiFriendlyValue`.
- **Reduced effects (0.24.0).** With render tier below 2 or in a Remote Desktop session the
  window drops `PanelShadowEffect`, `DeepShadowEffect`, `PrimaryGlowEffect`, and the glow brush.
  `KNAT_VISUAL_EFFECTS=Full` or `Reduced` overrides.

## Storage map window

`StorageMapWindow.xaml` is the window that **Scan drive** (Endpoint > Remote tools) opens; `Private\UI\Show-KNATGuiStorageMapWindow.ps1` builds it from the result of `Get-KNATStorageMap`. It is a separate window that stays open beside the main one and closes with it; a new scan or **Show last map** replaces it.

- **What it shows.** One block per folder or large file, its area in proportion to its size. A folder block that is large enough has a title strip and its contents inside. What a folder holds beyond the listed items is one block, "Smaller files and folders". The line above the map gives the drive's free, total, used and measured space; the line below describes the block under the pointer.
- **Moving around.** Double-click a folder (or right-click, **Look inside this folder**) to show only that folder. **Up one folder**, Backspace, or a button of the folder trail goes back. Right-click also has **Copy path** and **Open in File Explorer** (for another computer through its administrative share).
- **Colours.** The eight largest items of the folder shown get the eight colours of `Get-KNATGuiStorageMapPalette` in size order, and everything inside an item keeps its colour; the rest is grey. Files are the full colour, folders a darker tint. Folder names are drawn on the blocks, so colour is never the only cue. In a Windows contrast theme the blocks are outlines in the system colours.
- **How it is drawn.** `Get-KNATGuiStorageMapScene` works out the blocks (`Get-KNATGuiTreemapLayout`), and `Update-KNATGuiStorageMapView` draws them as one picture, so a map of a few thousand blocks redraws in well under a second. The window takes its brushes and control styles from the main window's resources; its XAML has no literal colours. Its event handlers find the window from the control and keep their state in the window's `Tag`, and each one catches its own errors.
- **Keyboard.** The trail buttons and **Up one folder** work from the keyboard; the blocks themselves need the mouse. The same top-level folders are listed in the main window's results.
