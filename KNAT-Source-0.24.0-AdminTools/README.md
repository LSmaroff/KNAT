# Kirtland NIPR Admin Tool (KNAT)

This cumulative 0.24.0 source package contains the KNAT foundation, execution runtime, inventory, Active Directory services, endpoint-health services, diagnostics, disabled-by-default DRA group-move command-line and GUI workflows, and a read-only GUI operation-history workspace through Block 96, with a responsive GUI workspace (background actions, resizable results, inline validation) added in 0.20.0, a disabled-by-default, read-only Tanium Gateway client added in 0.22.0, an endpoint-first workspace with remote fixes added in 0.23.0, the fixes from the first NIPR field test in 0.23.1, and the admin tools of 0.24.0.

Current capabilities include:

- Windows inventory and bounded local/remote execution services
- Active Directory search, detail, membership, and comparison
- Organizational-unit, disabled-account, and stale-account reports
- Administrative-account and organizational-mailbox discovery
- Local diagnostic snapshots and protected support-bundle ZIP export
- Parked optional DRA source plus disabled-by-default CSV group-move planning and execution controls
- Endpoint disk/restart health assessment
- ConfigMgr and Tanium client health evidence
- Endpoint overview with signed-in users, a remote PowerShell window, and remote fixes (restart, log off, services, processes, print queue, DNS, Group Policy, ConfigMgr and Tanium client actions) for admin accounts
- Disabled-by-default Tanium Gateway lookups (endpoints, installed applications, computer groups) and separately gated live questions
- Bounded Windows Update operational status without initiating a scan
- A Windows WPF workspace for selectable health evidence, endpoint inventory, bounded directory workflows, local diagnostics, protected support-bundle creation, read-only local operation history, structured result views, session history, and local export

The local self-test does not contact another endpoint. Remote inventory is available
through CIM over WSMan but requires operational validation on authorized systems.

## 0.24.0 admin tools (in progress)

Built from the original feature plan. See CHANGELOG.md for the full list.

- **Active Directory**: domain picker; user search by DoD ID, first and last name,
  organization, and rank; group type; computer IP lookup; org mailboxes in Search AD; more user
  detail fields (from the FIDI search tool).
- **Endpoint > Remote tools**: Remote Desktop, Computer Management, Event Viewer, Services
  console, C$ share, Group Policy (GPResult) report, BitLocker recovery key, your scripts (run on
  the computer or on this PC), and copy a file to the computer.
- **Endpoint > Remote tools > Storage map**: **Scan drive** shows what is filling a drive of
  the computer as a map of coloured blocks (a bigger block uses more space). Double-click a
  folder to look inside it. The scan only reads folder listings; it changes nothing.
- **Endpoint > Software and updates**: uninstall a program silently; find an update in the
  Microsoft Update Catalog and install it, or install an .msu or .cab you already have.
- **Endpoint > Inventory**: User profiles. **Remote tools**: profile cleanup with your own
  script (preview first). **Software and updates**: deploy a PSAppDeployToolkit package.
- **Tanium**: the tab is open by default. Type the Tanium Server address, paste your API key
  (the tab shows how to get one), and say when it expires; KNAT remembers the key for your
  Windows account and warns before it expires. **Find computers** searches Tanium by serial
  number, user, address, model, or any stored sensor; double-click a result to open it in Endpoint.
  When **Test Connection** cannot reach the server, the results list each step KNAT checked
  (name, proxy, port, secure connection, a test request without a key, and what Windows
  reported for KNAT's own request) and what to do next, including when the server asks for a
  CAC/PIV certificate. **This server needs my CAC/PIV certificate** turns that certificate on
  from the tab.
- **Results**: one result shows as grouped cards in columns, several show key columns in a
  compact table with the cards of the selected row under it; sizes in GB, readable dates, Yes/No.
- **Speed**: faster module load, and no blur or shadows without graphics acceleration.

Everything that changes a computer needs an elevated admin account, asks first in the GUI,
never restarts the computer, and writes one event to the KNAT log. Recovery keys and script
output are never written to a log.

## 0.23.1 NIPR field fixes

The first field test of 0.23.0 on NIPR (normal account and `.adw` account, one test computer)
found four faults. This release fixes them and adds what the test asked for:

- **ConfigMgr actions work on a remote computer.** The six ConfigMgr client actions failed with
  WMI error `0x8004101e`: the client's `SMS_Client` methods cannot be called through a remote CIM
  session. KNAT now runs the call on the computer itself over PowerShell remoting (the same
  WinRM connection Remote PowerShell uses). The computer KNAT runs on still uses local CIM.
- **"Remember on this PC" works on a normal account.** Saving the Tanium token a second time
  failed with "The process does not possess the 'SeSecurityPrivilege' privilege". KNAT now sets
  only the file's access rules, which any account may do.
- **Signed-in users show their Active Directory names without a domain profile.** With no
  `ActiveDirectory.domainProfiles` configured, KNAT uses the signed-in user's own domain
  (`USERDNSDOMAIN`). The same applies to the Active Directory tab. Configured profiles still win.
- **A service that is not found names the services with a similar name**, so a fault like the
  "Tanium Client" restart on the test computer shows what that computer has.
- **Quick fixes tile.** The first tile on the Endpoint page: Flush DNS cache, Update Group Policy,
  Clear print queue, Restart print spooler, ConfigMgr machine policy and Restart Tanium client in
  one place. Each one is still in its own view as well.
- **Tests on a normal account.** The live BitLocker test and the BitLocker self-test check
  accept "access denied" when KNAT is not elevated: BitLocker's WMI namespace answers
  administrators only.
- **Field test.** `-PickLogOffUser` lists the signed-in users and logs off the one you pick, so
  no user name is needed with a smart card sign-in. The Tanium token prompt says that pasting
  works, shows how many characters arrived, and on an empty answer takes one `token-...` value
  from the clipboard and clears the clipboard. The window's token box already accepts Ctrl+V.

Validated on Windows 11 (build 26100) with Windows PowerShell 5.1 and PowerShell 7.7, Pester 3.4.0:

- Pester: 925 tests. Elevated, all pass in both hosts except the live BitLocker test in Windows
  PowerShell 5.1 on the development PC (BitLocker is off there and Windows' query times out).
  From a normal token (`runas /trustlevel:0x20000`) with a domain set, all 925 pass.
- Self-tests: 171 PASS messages in both hosts (BitLocker check skipped on the development PC).
- `Start-KNAT -Mode Gui -NoGuiShow`: `ModeState Ready`, 73 commands, in both hosts.

Not yet verified on NIPR: the ConfigMgr actions over PowerShell remoting, the Restart Tanium client
action on the test computer, and the automatic domain on a normal account. Run the field test
again (see `Tests\Manual\README.md`).

## 0.23.0 Endpoint workspace

This release turns KNAT into an endpoint-first remote management tool and gives the window a new
look ("Indigo Beacon"). You type a computer name in the bar at the top, KNAT connects and shows
who is signed in, and the page offers that computer's actions as tiles.

What is new:

- **Connect.** Type a computer name in the command bar (Ctrl+K) and press Enter, or use the
  Target box on the Endpoint tab. KNAT shows whether the computer answered, who is signed in
  (with the name and title from Active Directory), the operating system, the model, the uptime,
  and whether a restart is pending. `Get-KNATEndpointOverview` and `Get-KNATSignedInUser` do the
  same from the command line. When the computer does not answer and Tanium is set up, KNAT
  asks Tanium instead and shows when Tanium last saw it, who used it last, and its IP address,
  model and serial number.
- **Action tiles.** Remote PowerShell, Restart / log off, Policy and client refresh, Software and
  updates, Inventory, Health checks, Processes and printing, and Services. Health checks are now
  a tile on the Endpoint page; there is no separate Health tab.
- **Remote PowerShell.** Opens a separate PowerShell window connected to the computer
  (`Start-KNATRemoteConsole`).
- **Fixes** (`Invoke-KNATEndpointAction`): restart or shut down the computer, log off a user,
  start, stop or restart a service, end a process, clear the print queue, flush the DNS cache,
  update Group Policy, trigger six ConfigMgr client actions, and restart the Tanium client.
  Every fix is recorded in Operations as a state-changing operation.
- **Signed-in check.** Before a restart, shut down, log off or end process, KNAT reads who is
  signed in. With nobody signed in it goes ahead. Otherwise it names each user and asks first.
  A log off always asks. The other fixes run straight away.
- **Admin accounts.** Remote PowerShell and the fixes need an admin account, which is an account
  whose name ends in one of `Identity.administrativeAccountSuffixes` (shipped `.adw` and `.adf`),
  running KNAT as administrator. On any other account those controls are greyed out with the
  reason, and the read-only views still work. On an admin account that is not elevated, KNAT
  offers to relaunch as administrator. KNAT never asks for another account's credentials.
- **Tabs.** Endpoint, Active Directory (Search AD, AD Tools and AD Reports in one tab), Tanium,
  Operations and DRA. Diagnostics opens from the command bar. There is no status bar; the status
  line is in the results header.
- **Results.** Rows that share a status are grouped under a header per status. The gauges above
  the page show uptime and signed-in users for the connected computer, then counts for the result
  on show.

KNAT never restarts or shuts down the computer it runs on, and never logs off its own session.
`Documentation\ENDPOINT-ACTIONS.md` describes every action and what it runs on the computer;
`Documentation\UI-DESIGN-GUIDE.md` describes the new look.

The module now exports 73 commands (4 new: `Get-KNATEndpointOverview`,
`Get-KNATSignedInUser`, `Invoke-KNATEndpointAction`, `Start-KNATRemoteConsole`).

Not yet verified against real remote computers. On the development PC the fixes were run only
against that PC itself (a DNS cache flush and a print spooler restart); restart, shut down, log
off and end process were exercised with simulated calls only. Test each fix on an authorized
computer before relying on it; the temporary `Tests\Manual\Invoke-KNATFieldTest.ps1` runs those
checks and writes one report (see `Tests\Manual\README.md`). The Windows PIN prompt for an admin account and the elevation
prompt were not tested either.

Validated on Windows 11 (build 26100) with Windows PowerShell 5.1 and PowerShell 7.7, Pester 3.4.0:

- Pester: `Invoke-Pester -Path .\Tests\Unit` runs 911 tests. All pass in both hosts except the live
  BitLocker inventory test, which times out on the development PC because Windows' own BitLocker
  query hangs there. It passes on a workstation with BitLocker turned on.
- Self-tests: `Tests\Invoke-KNATAllSelfTests.ps1` prints 171 PASS messages (159 foundation and
  12 runtime) in both hosts, with the BitLocker check skipped on the development PC for the same
  reason.
- The window was opened on the development PC and driven through Connect, the tiles and the
  read-only views, and compared with the chosen design at 1200 x 760.

## 0.22.0 Tanium Gateway

This release adds a client for Tanium Gateway, Tanium's GraphQL API
(`https://<server>/plugin/products/gateway/graphql`). It ships turned off: with the shipped
configuration KNAT never contacts Tanium, and the new Tanium tab shows as "Tanium (Parked)".
`Documentation\TANIUM-GATEWAY.md` is the full design, including what the Tanium administrators
must set up and what can only be confirmed on a real server.

What it adds (9 commands; the module now exports 69):

- `Test-KNATTaniumConnection` checks the server, the token, the Tanium user and persona.
- `Get-KNATTaniumEndpoint` looks up computers by name in Tanium's cached data (TDS): OS,
  serial number, model, IP and MAC addresses, first and last seen. The primary user and last
  logged-on user are shown only with `-IncludePrimaryUser`.
- `Get-KNATTaniumInstalledApplication` lists one computer's installed applications, optionally
  filtered by name.
- `Get-KNATTaniumComputerGroup` lists computer groups, finds one by name, or checks which
  groups a computer belongs to (one request per group, at most
  `Tanium.api.maximumMembershipGroups`).
- `Invoke-KNATTaniumQuestion` asks a live question: the named endpoints run one sensor and
  KNAT waits a bounded time for the answers. It has its own gate
  (`Tanium.api.allowLiveQuestions`, shipped `false`), accepts only sensors in
  `Tanium.api.liveQuestion.sensorAllowList` (shipped empty), at most 25 computers, and asks
  for confirmation (`ConfirmImpact` High). A question cannot be cancelled once it is issued.
- `Get-KNATTaniumProvider` reports the gates and settings without network activity.
  `Get-KNATTaniumClientCertificate` lists the smart-card certificates KNAT could present.
  `Save-KNATTaniumApiToken` and `Remove-KNATTaniumApiToken` remember and forget a token.

KNAT only reads. It sends its own constant GraphQL queries, never a mutation, and never falls
back to the older Tanium REST API. Use a token bound to a read-only persona.

To turn it on, set in the user configuration (`Source\KNAT\Config\README.md` lists every key):

```json
{ "Tanium": { "enabled": true, "api": { "enabled": true, "serverUrl": "https://tanium.example.mil", "clientCertificateMode": "SmartCard" } } }
```

- **API token.** KNAT asks for it each session (the GUI token box, or `-ApiToken` as a
  SecureString). It is never a configuration value and never written to logs, operation
  records, errors, or support bundles. With `Tanium.api.allowTokenPersistence` set to `true`,
  "Remember on this PC" saves it encrypted with Windows DPAPI for the current Windows user in
  `%LOCALAPPDATA%\KNAT\Secrets`; "Forget saved token" deletes it.
- **CAC/PIV.** With `clientCertificateMode` `SmartCard`, KNAT presents a certificate from the
  current user's store that has a private key and the Client Authentication purpose. When
  several qualify, choose one on the Tanium tab, pass `-ClientCertificate`, or pin it with
  `Tanium.api.clientCertificateThumbprint`. Windows shows its own PIN prompt.
- **Server certificate.** It must chain to a certificate authority Windows trusts. KNAT has no
  way to skip certificate validation.

Not yet verified against a real Tanium Server: everything that needs one, including the PIN
prompt, how Tanium stores computer names, and which Gateway options the server supports. Run
`Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1` (see `Tests\Manual\README.md`) on an
authorized workstation before relying on it.

GUI: the ninth workspace tab, Tanium (Ctrl+9). With nine tabs the tab bar wraps onto two rows
at the default 1240-pixel window width.

Validated on Windows 11 (build 26100) with Windows PowerShell 5.1 and PowerShell 7.7, Pester 3.4.0:

- Pester: `Invoke-Pester -Path .\Tests\Unit` runs 746 tests. All pass in both hosts except the live
  BitLocker inventory test, which times out on the development PC because Windows' own
  BitLocker query hangs there (the BitLocker service is stopped). It also fails on an unchanged
  0.21.1 copy on that PC.
- Self-tests: `Tests\Invoke-KNATAllSelfTests.ps1` prints 171 PASS messages (159 foundation and
  12 runtime) in both hosts, with the BitLocker check skipped on the development PC for the
  same reason. Confirm both on a workstation where the BitLocker query works.
- No test contacts a Tanium Server: the HTTP seam is mocked, and the smoke test script was run
  against a simulated Gateway and against an unreachable local port.

## 0.21.1 code-review hotfix

This release fixes the defects found in a full code review of 0.21.0. It does not add workspaces or commands: the module still exports 60 commands, DRA stays parked and disabled, and every 0.21.0 control, validation rule and confirmation is still there. `CHANGELOG.md` lists every fix. The changes most likely to matter to an operator:

- **GUI stability.** A background action that fails before it returns rows no longer closes the window or leaves it busy. In PowerShell 7 the process exits normally after the window is closed during a run. An action that completes with warnings shows an amber status instead of green, and configuration warnings appear once at startup in Session History and the status bar.
- **Native LDAP.** Text attributes are no longer returned as byte arrays, an empty search no longer adds a blank first row, and `whenCreated`, `whenChanged` and never-set FILETIME values read correctly. Primary-group nesting, contacts, foreign security principals and ranged attributes (for example `member` above 1500 values) are handled.
- **Operation history.** Results and progress can be read while an operation is still writing them. A line that is still being written, a line damaged by an interrupted write, or a tail of NUL bytes left by a power loss, is skipped with one warning, and the other records stay readable. A run that ends early is recorded as `Interrupted` instead of staying `Running` or reporting `Completed`.
- **Target rows.** `Import-KNATTarget` reports `RowNumber` as the physical line on which each record starts, counting comment lines, blank lines and quoted fields that span lines. `-ComputerNameColumn` is honoured even when the file also has `ComputerName`, `DnsHostName` or `Name` columns. For direct input, an object's `RowNumber` is used only when it is a positive whole number; otherwise it is kept in `Metadata`.
- **DNS and ICMP checks** show the underlying failure reason on Windows PowerShell 5.1.
- **Configuration.** Domain profiles may leave out `server` and `preferredProvider`. Relative configuration paths are resolved against the PowerShell location. Values of the wrong type are reported as field errors. When the user configuration is invalid and the last-valid copy is used, the DRA gates stay closed at their shipped values.
- **CSV exports** (GUI export and health reports) put an apostrophe before text that starts with =, +, -, @, a tab or a line break, so spreadsheet programs do not run it as a formula.
- **DRA group moves.** A batch stops submitting after the first `SubmissionFailedOrUnknown` row and records the remaining rows as `NotSubmitted`. `Stop-KNATOperation` stops a batch between rows. The DRA gates open only for the Boolean value `true`. The GUI binds a plan to the file it was imported from and requires a change ticket and a reason before validation.
- **Launcher.** KNAT starts from folders whose path contains `[` or `]`, and a damaged `Application\Current.json` is reported by name.

Data-contract changes. No property was removed or renamed:

- `KNAT.AD.ObjectDetail` is now schema 1.1, with `TruncatedAttributes` and `Warnings`. Each multi-valued attribute is capped at `ActiveDirectory.maximumResultLimit` (500 by default).
- `KNAT.AD.GroupMemberRecord.ObjectType` can also be `Contact`, `ForeignSecurityPrincipal`, another directory class name, or `Unknown`. Managed service accounts are reported as `Computer`.
- `KNAT.WindowsUpdateStatus` gains `TotalInstalledHotFixCount`, `MaximumHotFixes` and `Truncated`.
- `KNAT.EventInventory`, `KNAT.LogonEventInventory` and `KNAT.WindowsUpdateEventInventory` gain `Truncated`. `KNAT.SessionInventory` gains `RawSessionText` and `Warnings`, and on the quser.exe fallback its `SessionCount`, `ActiveSessionCount` and `DisconnectedSessionCount` are `$null` (unknown); each `KNAT.SessionRecord` then carries `RawText`.
- In `KNAT.PrinterRecord`, `Default`, `Local`, `Network` and `WorkOffline` are `$null` when unknown, and `Default` is always `$null` for remote computers.
- An inventory result's `Data` gains a `Warnings` string array when the collector reported warnings and `Data` had no warning property of its own.
- DRA group-move plan items gain `ImportValidationErrors`. Group-move rows can end `NotSubmitted`, and operations can end `Interrupted`.
- Logs, saved results, GUI JSON exports and health JSON reports store dates as ISO 8601 text with their offset in both PowerShell editions.

`Source\KNAT\Config\README.md` lists the configuration settings that are checked but not yet applied, and the fixed execution bounds.

Validated on Windows 11 (build 26100) with Windows PowerShell 5.1 and PowerShell 7.7, Pester 3.4.0:

- Pester: `Invoke-Pester -Path .\Tests\Unit` runs 468 tests, and all 468 pass in both hosts.
- Self-tests: `Tests\Invoke-KNATAllSelfTests.ps1` prints 170 PASS messages (158 foundation and 12 runtime) in both hosts.
- `.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru` succeeds in both hosts.

Both suites run live read-only inventory queries of the local computer, including BitLocker status. On the development PC BitLocker is turned off. The BitLocker query failed or timed out there for 0.20.0 and 0.21.0, but it now completes. Confirm it on a workstation with BitLocker turned on.

## 0.21.0 Ember GUI look

This release changes how the WPF window looks and how it is used from the keyboard, not what it is allowed to do:

- A darker look: a warm near-black background with a soft amber and rose glow, Segoe UI Variable text, and Consolas for computer names, account names, IDs, and paths. Each row of controls has at most one amber-to-rose primary button, and Status, State, and Severity values in the Table view sit in tinted pills (green, amber, red, or neutral).
- KNAT draws its own dark title bar. Drag it to move the window, double-click it to maximize, and press Alt+Space for the window menu. Windows 11 snap layouts no longer appear over the maximize button.
- **Ctrl+K** opens a command list with the read-only actions on the current tab, the tabs, and the computers used in this session. Write and submit actions are never listed; they stay on their tabs. **F1** lists the keyboard shortcuts for the current tab, and **Ctrl+1** through **Ctrl+7** switch tabs.
- The Endpoint target field has a **Recent** button, and Alt+Down in the Endpoint or Health target field opens the same list of computers used in this session. The list is not saved when the window closes.
- Right-click a result cell to copy its value, the row, or the selected rows. A short confirmation appears above the status bar.
- Rejected input also shows its reason in red under the field. The dot in the status bar shows how the last action ended (green, amber, or red), and a short activity bar moves while an action runs.
- High Contrast themes replace every theme color with system colors and drop gradients, glows, and shadows. When Windows animation effects are off, panels appear without fading and the busy indicators stand still.

No public command, configuration key, schema, action, validation rule, confirmation, or DRA default changed; the module still exports 60 commands. DRA stays parked and disabled. `Documentation\UI-DESIGN-GUIDE.md` holds the design rules for future UI work.

## 0.20.0 responsive GUI workspace

This release changes how the WPF window behaves, not what it is allowed to do:

- Actions run in one background PowerShell runspace, so the window keeps redrawing, scrolling, and switching tabs while a query runs. The status bar shows a progress bar, the elapsed time, and a **Cancel** button; Esc also cancels. A cancelled action keeps the previous results. Actions that write files or submit work (health report, support bundle, DRA handoff artifact, DRA `-WhatIf` preview, and DRA execution) cannot be cancelled midway, and the window does not close until they finish.
- The workspace and the result area are separated by a draggable splitter, and the result area gets the larger share by default. At 1240x860 the Table view now shows about 16 rows on every tab (0.19.0 showed 0 to 12 depending on the tab); at 800x560 it shows about 7. Each tab scrolls instead of clipping, and the window fits itself to the screen's work area when it opens.
- Input that fails validation no longer replaces the current results. The field gets a red border, a tooltip with the reason, and keyboard focus, and Session History records the attempt as `Rejected`.
- Inputs that do not apply to the selected inventory view, directory report, or health assessment are disabled, and only the inputs that apply are validated.
- The Table view shows arrays, nested objects, and byte arrays as short text and gives every row the same columns. Long cells are trimmed with the full text in a tooltip. The JSON view and **Export Results** still use the original objects.
- A summary line above the results names the action, row count, time, and duration. Session History has a Duration column.
- Enter in a query field runs that tab's read-only action (never a write or submit action). Read-only buttons have access keys, every input has an accessible name, and high-contrast themes use the system button style.
- The Operations list has fixed columns and grows with the window instead of being capped at about five rows.

No public command, configuration key, schema, or DRA default changed; the module still exports 60 commands. DRA stays parked and disabled, the typed confirmation and final warning stay, the Operations tab stays read-only, and exports stay local.

## 0.19.0 read-only GUI operation history

Blocks 93 through 96 add an **Operations** tab that shows operation records already stored on this computer:

- **List Operations** reads bounded history from the default KNAT Operations folder, or from an operator-entered folder that already exists on a local drive. The row limit defaults to 100 and accepts 1 through 1000. Optional exact function and status filters narrow the list.
- Selecting a row fills in the operation ID without reading anything. **Show Detail**, **Current Progress**, **Progress History**, and **Target Results** then read that operation through the existing `Get-KNATOperation`, `Get-KNATOperationProgress`, and `Get-KNATOperationResult` commands.
- Detail shows status, function, counts, start, end, duration, report and checkpoint paths, which progress and result files exist, whether cancellation was requested, and the latest 10 failed or timed-out targets with their error category, code, and summary. The sample comes from at most the latest 1000 unsuccessful target results. Cancelled, skipped, declined, and similar targets without an error are not counted as failures. `FailedTargetSummary` repeats the sample as one line of text for the Table view, next to `FailedTargetTotal` and `FailedTargetSampleCount`. A notice explains when more failures exist, when older results were not scanned, or when the record reports failures that the stored results do not show.
- Progress history and target results return the newest rows up to the row limit and report when older rows were left out. Target results stay one row per target; collected data is kept in a `ResultData` column instead of being expanded.
- If one stored operation record cannot be read, the list still shows every readable operation and adds an `Unreadable` row, with the read error, for each damaged folder.
- Results appear in the shared Table, JSON, and Session History views and can be saved with the existing **Export Results** button.

The workspace is read-only. It cannot delete, purge, or stop operations, and it contacts no endpoint, directory, or DRA service. Network, mapped-network, URI, provider-qualified, wildcard, relative, and missing folders are rejected. No public command was added; the module still exports 60 commands.

## 0.18.0 guarded GUI DRA group-move workflow

Blocks 89 through 92 add a WPF operator workflow over the 0.17.0 command-line foundation:

- local CSV selection, import, structured preview, and offline validation;
- explicit ticket and reason input plus read-only online DRA preflight;
- plan-specific, case-sensitive typed confirmation and a final high-impact warning;
- `-WhatIf` preview, sequential execution through `Invoke-KNATDRAGroupMove`, operation refresh, and existing local JSON or CSV result export.

The shipped configuration still sets both `DRA.enabled` and `DRA.allowGroupMove` to `false`. The DRA tab remains disabled until an authorized configuration enables DRA, and actual moves remain blocked until the separate group-move gate is also enabled. KNAT does not retry submitted moves or perform automatic rollback.

## 0.17.0 DRA group-move foundation

Blocks 85 through 88 begin the approved next steps without un-parking DRA by default:

- imports bounded CSV plans using `distinguishedName` plus `TargetContainer` or `MoveToOU`;
- rejects malformed, duplicate, cross-domain, and oversized plans and reports no-op rows;
- adds offline safety validation and optional read-only online DRA preflight;
- adds a separate shipped-false `DRA.allowGroupMove` state-changing gate;
- executes only online-validated plans through `Move-DRAGroup` with high-impact
  ShouldProcess confirmation, sequential processing, operation records, and no move retries; and
- verifies the expected distinguished name with bounded DRA polling.

The GUI remains parked in this increment. KNAT does not bypass certificate validation, collect
alternate credentials, retry an uncertain submission, or perform automatic rollback. See
`Documentation\DRA-GROUP-MOVE.md` and the synthetic CSV under `Examples\DRA`.

```powershell
$plan = Import-KNATDRAGroupMovePlan -Path '.\MoveToOU_Grps.csv'
Test-KNATDRAGroupMovePlan -Plan $plan
```

## 0.16.0 diagnostics and support-bundle workspace

Blocks 81 through 84 park DRA in the shipped configuration and continue development with
local troubleshooting services:

- DRA defaults to disabled, its GUI tab is visibly parked, and startup performs no DRA
  discovery or installation prompt;
- `Get-KNATDiagnosticSnapshot` reports local runtime, configuration validation, GUI
  availability, application paths, and manifest-file integrity without remote activity;
- `Export-KNATSupportBundle` creates a local ZIP with diagnostics and an inventory note;
- effective configuration and bounded local application logs are explicit opt-in bundle
  contents; and
- the WPF workspace adds a Diagnostics tab for snapshots and support-bundle creation.

DRA source remains in the module for later development but is not active in the shipped
configuration. Support bundles must use local file-system paths and should be reviewed
under organizational handling and release procedures before sharing.

Since 0.21.1, with `-IncludeLogs`, `logs.json` is always a JSON array. It holds the most
recent events (up to `-LogTail`) from the newest 7 days of application logs, including the
`%TEMP%\KNAT\Logs\Application` fallback log, and `README.txt` in the bundle lists the event
count and the dates included. Log events and saved results store dates as ISO 8601 text
with the UTC offset in both PowerShell editions. `Get-KNATLog` still reads older Windows
PowerShell 5.1 lines, returns every `Timestamp` as local time, skips damaged lines with one
warning instead of failing, and never leaves the log file locked.

```powershell
Get-KNATDiagnosticSnapshot
Export-KNATSupportBundle -Path '.\KNAT-Support.zip'
Export-KNATSupportBundle -Path '.\KNAT-Support.zip' -IncludeLogs -IncludeConfiguration -Force
```

## 0.15.0 optional DRA PowerShell integration

Blocks 77 through 80 add an optional DRA provider without bundling vendor software:

- discovers installed modules by their exported read-only `Get-DRA*` commands;
- imports the detected module, including Windows PowerShell compatibility fallback when available;
- adds `Get-KNATDRAProvider` and `Get-KNATDRAObject` for user, computer, group, and organizational-unit reads;
- asks the interactive GUI user whether to select and launch authorized local DRA installation media when the extensions are missing; and
- preserves the existing local `SubmissionState = NotSubmitted` handoff workflow.

KNAT does not download DRA, silently install software, bypass certificates, collect alternate
credentials, or expose DRA modification commands. The installer workflow accepts only an
explicit local MSI or EXE chosen by the user and relies on the vendor installer and Windows
UAC for the installation decision. DRA authorization and powers remain authoritative.

Command-line discovery and an authorized read-only example:

```powershell
Get-KNATDRAProvider
Get-KNATDRAProvider -Import

Get-KNATDRAObject `
    -ObjectType User `
    -Domain 'example.mil' `
    -Identity 'authorized.test.user' `
    -Attribute DisplayName, DistinguishedName
```

If the extensions are missing, open the GUI and respond to the installation prompt, or
install the matching DRA client PowerShell Extensions through your organization's approved
software-distribution process. Do not substitute a different DRA release without compatibility
testing against its installed command metadata.

## 0.14.0 GUI health assessment and reporting

Adds Blocks 73 through 76 while retaining the validated 0.13.0 workspace:

- adds selectable endpoint, ConfigMgr, Tanium, Windows Update, endpoint-security, Windows-baseline, and consolidated health views;
- adds validated disk warning/critical thresholds and bounded recent-hot-fix collection;
- keeps Tanium and endpoint-security management server names explicitly opt-in; and
- writes the most recent successful health results to an explicit local CSV or JSON report path through the existing health-report service.

The GUI remains limited to one operator-selected target per assessment. Health results are
operational evidence for triage, not compliance certification. The interface does not start
an update or security scan, invoke client actions, repair, install, restart, or remediate.
CSV health reports omit management-server names; network, URI, provider-qualified, wildcard,
and mapped-network report paths remain rejected by the existing exporter.

Since 0.21.1, CSV rows from the six single-component health commands fill only that
component's columns and leave `OverallState` blank; a consolidated assessment fills every
column. CSV text that begins with =, +, -, @, a tab, or a line break is prefixed with an
apostrophe so spreadsheet programs show it as text; JSON is unchanged. Session-only
PowerShell drive letters are resolved to the folder they map to before the local-path
checks, and drive letters that are not local Windows drives are rejected.

Automated validation without opening a window:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
```

Expected validation for 0.21.0: the cumulative foundation and execution-runtime self-tests (170 PASS messages: 158 foundation and 12 execution-runtime) plus 177 Pester tests. Run the Windows test suite and an interactive GUI smoke test before enabling DRA or group moves.

With the Pester 3.4.0 release built into Windows, the unit suite took about 3.5 minutes under Windows PowerShell 5.1 and about 35 seconds under PowerShell 7 on the release machine. Under heavy machine load the 5.1 run took over 20 minutes, so run it in the background.

Interactive smoke test:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui
```

In Health, run each assessment kind against the local system or another authorized target.
Confirm invalid threshold relationships are rejected, management-server values remain absent
until selected, and a successful assessment enables local CSV or JSON report creation. Use
non-sensitive test data and validate remote behavior only with the current authorized identity.

In Diagnostics, run a local snapshot and create a minimal support bundle. Confirm the DRA
tab is visibly parked and disabled, no DRA prompt appears at startup, and the minimal ZIP
contains only `diagnostics.json` and `README.txt`. Test the configuration and log options only
with non-sensitive local data.

## 0.13.0 GUI endpoint inventory expansion

Adds Blocks 69 through 72 while retaining the validated 0.12.0 workspace:

- adds operating-system, hardware, network-adapter, session, and pending-restart views;
- adds installed-software, process, and service views with process owner and command-line data opt-in;
- adds bounded network-connection, printer, print-job, and BitLocker views; and
- adds bounded logon and Windows Update event views with explicit lookback and result limits.

The GUI invokes existing public read-only commands for one operator-selected target and
adds no public commands. The selected limit bounds network/event queries and displayed
rows. It does not stop processes or services, change network or print state, expose
BitLocker recovery material, initiate an update scan, or perform reverse DNS.

Automated validation without opening a window:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
```

Expected validation for 0.13.0: 143 foundation PASS messages, 12 execution-runtime
PASS messages (155 total), and 107 Pester tests.

Interactive smoke test:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui
```

In Endpoint, run one view from each inventory group. Confirm filters and limits are
honored, process owner/command-line fields remain absent until selected, and event
views respect the selected lookback. Validate remote behavior only against systems
you are authorized to query with the current Windows identity.

## 0.12.0 GUI directory reports and local DRA handoff

Adds Blocks 65 through 68 while retaining the validated 0.11.0 workspace:

- adds bounded organizational-unit discovery;
- adds disabled and stale user/computer reports with explicit replicated `lastLogonTimestamp` limitations;
- adds administrative-account and organizational-mailbox discovery; and
- adds confirmed local JSON DRA handoff creation from effective configured request types.

The DRA workspace creates a local artifact with `SubmissionState = NotSubmitted`. It does
not connect to DRA, submit a request, modify Active Directory, accept credentials, or
write to a network path. Optional parameters must be supplied as one JSON object and
remain subject to the existing sensitive-name, type, count, and size validation.

Automated validation without opening a window:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
```

Expected validation for 0.12.0: 139 foundation PASS messages, 12 execution-runtime
PASS messages (151 total), and 103 Pester tests.

Interactive smoke test:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui
```

Confirm each Directory Reports mode returns bounded rows and preserves truncation or
provider warnings. For a stale report, confirm the replicated-activity limitation remains
visible. In DRA Handoff, create a non-sensitive test artifact in a local folder, verify the
confirmation prompt, and confirm the result reports `NotSubmitted`. Do not use test data
that your organization does not authorize for the selected local path.

## 0.11.0 GUI directory details and membership workflows

Adds Blocks 61 through 64 while retaining the validated 0.10.0 workspace:

- normalizes nested directory search and membership response collections into usable table, JSON, history, and export rows while preserving truncation and provider warnings in status/history;
- adds bounded read-only user, computer, and group detail lookup;
- adds user/computer group-membership and group-member enumeration; and
- adds bounded user/computer membership comparison.

The GUI uses the existing public directory commands and effective startup configuration.
It adds no public commands and exposes no Active Directory mutation operation. Group-member
enumeration accepts Direct or Transitive mode; membership comparison applies only to users
or computers.

Automated validation without opening a window:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
```

Expected validation for 0.11.0: 135 foundation PASS messages, 12 execution-runtime
PASS messages (147 total), and 99 Pester tests.

Interactive smoke test:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui
```

Confirm Directory Search returns individual rows. In Directory Tools, validate object
Detail for each object type, Membership for a user/computer and a group, and Compare for
two users or two computers. Confirm Table, JSON, Session History, and local export remain
consistent.

## 0.10.0 GUI workspace, directory search, and local export

Adds Blocks 57 through 60 while retaining the validated 0.9.1 foundation:

- workspace navigation for endpoint and directory workflows;
- bounded read-only user, computer, and group name searches using the effective configured default domain profile;
- structured table, JSON, and in-session history views; and
- operator-selected local JSON or CSV result export.

The GUI introduces no new public commands. Endpoint and directory actions remain
read-only. GUI export rejects UNC, URI, provider-qualified, and mapped-network paths.
Since 0.21.1, in GUI CSV exports a text cell that starts with =, +, -, @, a tab, a
carriage return, or a line feed gets a leading apostrophe so spreadsheet programs show it
as text. Numbers and plain signed numbers such as - or -1 are unchanged, and the JSON
export keeps the original values.

Automated validation without opening a window:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
```

Expected validation for 0.10.0: 130 foundation PASS messages, 12 execution-runtime
PASS messages (142 total), and 94 Pester tests.

Interactive smoke test:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui
```

Confirm the Endpoint and Directory Search tabs open, each successful action populates
the Table and JSON views, Session History records the action, and local JSON or CSV
export succeeds.

## 0.9.1 Pester version-assertion compatibility hotfix

Corrects the health Pester suite so its imported-module version is derived from the
module manifest instead of retaining the prior `0.8.4` literal. This keeps the
cross-version import guard while allowing the cumulative 0.9.x package to validate.
Production health, reporting, inventory, directory, execution, and GUI behavior is
unchanged.

Expected current validation: 126 foundation PASS messages, 12 execution-runtime
PASS messages (138 total), and Pester Passed: 90, Failed: 0.

## 0.9.0 GUI foundation

Adds Blocks 53 through 56 as the first functional WPF application layer. GUI
availability is validated explicitly, and the window runs in a dedicated STA
runspace so it can be launched from Windows PowerShell 5.1 or PowerShell 7. The
initial shell exposes existing read-only computer-summary and consolidated-health
actions for one target. It starts no endpoint query until the operator presses an
action button and continues to omit management-server names by default.

Automated GUI validation without opening a window:

```powershell
.\Launcher\KNAT.ps1 -Mode Gui -NoGuiShow -PassThru
```

Expected current validation: 126 foundation PASS messages, 12 execution-runtime
PASS messages (138 total), and Pester Passed: 90, Failed: 0.


## 0.8.4 Pester 3 throw-assertion compatibility hotfix

The cumulative self-test already uses explicit try/catch handling and validates that
the production exporter rejects a UNC report path. This package applies the same
Pester 3.4.0-compatible pattern to all four prohibited health-report path cases.
Each check runs inside the imported module session state, captures the exception
directly, and verifies the local file-system-path error. Production export and path
validation code are unchanged.

Expected current validation: 124 foundation PASS messages, 12 execution-runtime
PASS messages (136 total), and Pester Passed: 86, Failed: 0.

## 0.8.3 Pester UNC regression-fixture hotfix

The cumulative self-test already validates rejection of an inline UNC report path.
This corrective package changes the Pester regression fixture to use that same
explicit PowerShell UNC literal, verifies that its first two character codes are 92,
and passes the literal directly to `Export-KNATHealthReport`. Production report-path
validation and public command behavior are unchanged.

Expected current validation: 124 foundation PASS messages, 12 execution-runtime
PASS messages (136 total), and Pester Passed: 86, Failed: 0.

## 0.8.2 foundation-version and path-validation hotfix

Corrects the cumulative foundation self-test so its expected application version is
derived from `KNAT.psd1`, matching the execution-runtime self-test pattern. The
self-test and health unit suite remove any previously loaded KNAT module before
importing the package manifest. Health-report network-prefix checks now compare the
first two path characters directly and reject both UNC (`\\server\share`) and
forward-slash (`//server/share`) network forms before normalization or file access.

Expected current validation: 124 foundation PASS messages, 12 execution-runtime
PASS messages (136 total), and Pester Passed: 86, Failed: 0.

## 0.8.1 health-report path hotfix

Corrects UNC-path validation so network report destinations are rejected before
any file-system access. The validator also rejects mapped network drives, URI paths,
and provider-qualified paths. CSV conversion now supplies `NoTypeInformation` only
on Windows PowerShell 5.1, avoiding the obsolete-parameter warning on PowerShell 7.

Expected current validation: 124 foundation PASS messages, 12 execution-runtime
PASS messages (136 total), and Pester Passed: 86, Failed: 0.

## 0.7.1 Windows Update empty-hotfix correction

Corrects a strict-mode `IndexOutOfRangeException` when Windows Update status is converted with no installed-hotfix rows. An empty result now produces `LatestInstalledHotFix = $null` and an empty `InstalledHotFixes` collection. No public interface or collection behavior changed.

## Early Windows validation (historical)

The count in this section belongs to an early release. The expected result for the current
release is in the 0.21.1 section at the top of this file.

```powershell
pwsh.exe -NoProfile -File .\Tests\Invoke-KNATAllSelfTests.ps1
```

Expected result at the time: 138 [PASS] messages and no terminating errors.

Windows PowerShell 5.1:

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-KNATAllSelfTests.ps1
```

Optional Pester 3.4.0 suite:

```powershell
Invoke-Pester -Path .\Tests\Unit
```


## 0.3.2 corrective release

This release corrects the cumulative execution-runtime self-test so it derives the
expected KNAT version from `KNAT.psd1` instead of retaining an older hard-coded
version. The inventory implementation is unchanged from 0.3.1.

Expected optional Pester summary:

```text
Passed: 34
Failed: 0
```


## 0.3.6 extended inventory

Adds network adapter and IP configuration inventory, Terminal Services session
inventory, evidence-based pending-restart detection, and registry-based installed
software inventory. The software provider does not query Win32_Product and does
not return raw uninstall command strings.

Windows validation:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected current self-test total: 81 PASS messages.
Expected current Pester summary: Passed: 34, Failed: 0.


## 0.4.0 operational inventory

Adds read-only process, service, printer, print-job, and BitLocker status inventory.
Process owner and command-line data require explicit switches. BitLocker status
returns protector types only and excludes recovery passwords and protector identifiers.

Expected cumulative self-test result: 86 [PASS] messages.
Expected optional Pester summary: Passed: 38, Failed: 0.


## 0.4.4 network and event inventory

Adds bounded TCP/UDP endpoint inventory, generic Windows event-log queries, a
Security-log logon preset, and a Windows Update Client event preset. Event queries
use source-side filters and MaxEvents limits. Network connection inventory does not
perform reverse DNS and does not modify connections or owning processes.

Since 0.21.1 `Get-KNATLogonEvent -InteractiveOnly` selects logon types 2, 7, 10, and 11
in the Security-log query itself, so MaxEvents no longer hides interactive logons behind
newer network logons, and event results set `Truncated` when more matching
events existed than MaxEvents. In network connection inventory, a filter value that
matches nothing returns no rows. `State`, `RemoteAddress`, and `RemotePort` filter TCP
connections only, so UDP endpoints are not returned when one of them is used.

Windows validation:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected results: 94 PASS messages and Pester Passed: 43, Failed: 0.


## 0.4.5 Security-log compatibility correction

Reading the Windows Security log depends on the current token and local policy. The
self-test now distinguishes a successful bounded query from an explicit typed
`AccessDenied` result. Synthetic event data always tests the logon-record conversion
logic, even when the test process cannot read the Security log.

Expected validation:

```text
95 self-test PASS messages
43 Pester tests passed, 0 failed
```


## 0.5.0 directory search foundation

Adds configured read-only Active Directory provider discovery, safe LDAP escaping,
bounded paging and result limits, and user, computer, and group search commands.
Automated tests use synthetic directory records and do not contact a domain controller.

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected results for 0.5.0: 105 PASS messages and Pester Passed: 51, Failed: 0.


## 0.5.1 directory filter correction

Corrects strict-mode failures when user or computer searches contain zero or one
text criterion. It also preserves an Active Directory provider's single returned
row as a collection before result-limit processing.

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected results: 106 PASS messages and Pester Passed: 52, Failed: 0.


## 0.5.2 nullable Boolean filter correction

PowerShell binds values supplied to `Nullable[bool]` parameters as boxed Boolean
objects. Directory filters now cast those bound values directly after a null check
instead of accessing a nullable `.Value` property. User enabled/disabled, computer
enabled/disabled, and group mail-enabled/not-mail-enabled filters are covered.

Expected validation:

```text
106 cumulative self-test PASS messages
52 Pester tests passed, 0 failed
```


## 0.5.3 object GUID correction

Preserves binary Active Directory objectGUID values during first-value extraction
and conversion. Synthetic user, computer, and group tests now verify exact GUID
round trips.

Expected results: 107 PASS messages and Pester Passed: 53, Failed: 0.


## 0.5.7 directory details and membership

Adds bounded user, computer, and group detail commands, direct/nested/primary group
membership, group-member enumeration, and membership comparison. Automated tests
use synthetic directory records and do not contact a domain controller.


## 0.5.8 directory membership hotfix

Corrects live-directory membership behavior discovered during Native LDAP testing.
Direct memberships now resolve each exact group object instead of submitting a
batched distinguished-name equality filter. User detail and membership commands
also accept `DOMAIN\username`. Combined membership reports preserve direct and
primary results with an explicit incomplete-state warning if the transitive query
times out or is rejected.

Automated tests remain synthetic/static and do not contact a domain controller.

Expected validation: 104 foundation PASS messages, 12 execution-runtime PASS messages (116 total), and Pester Passed: 61, Failed: 0.

## 0.5.9 primary-group SID hotfix

Corrects the remaining live Native LDAP `Inappropriate matching` failure. The
membership workflow no longer searches the constructed `primaryGroupToken`
attribute. It derives the group SID from the account `objectSid` and
`primaryGroupID`, then performs an exact SID bind through the selected provider.
If a combined transitive query is rejected, direct and primary results remain
available with `IsComplete = $false` and a warning.

Automated tests remain synthetic/static and do not contact a domain controller.

Expected validation: 105 foundation PASS messages, 12 execution-runtime PASS
messages (117 total), and Pester Passed: 63, Failed: 0.

## 0.5.10 ADSI path slash hotfix

Corrects exact Native LDAP group resolution for distinguished names whose relative
name contains a forward slash, such as `CN=58SOW/SC Mailbox,...`. KNAT now escapes
unescaped slashes before constructing the ADSI binding path and leaves existing
escaped slash sequences unchanged. Directory-entry cleanup is also isolated so a
cleanup failure cannot replace the original provider exception.

Automated tests remain synthetic/static and do not contact a domain controller.

Expected validation: 106 foundation PASS messages, 12 execution-runtime PASS
messages (118 total), and Pester Passed: 64, Failed: 0.


## 0.6.0 directory reports and DRA handoff

Adds Blocks 41 through 44: bounded organizational-unit discovery; disabled and
stale user/computer reports; administrative-account and organizational-mailbox
discovery; and local JSON DRA request artifacts. Stale reports use replicated
`lastLogonTimestamp` and identify that approximation in their response. The DRA
command does not submit a request or modify Active Directory, and it rejects
password, credential, token, and other sensitive parameter names. Since 0.21.1 a
name is sensitive when it contains password, passphrase, smartcardpin, pincode,
token, secret, credential, recoverykey, recoverypassword, privatekey, apikey,
accesskey, authorization, or cookie (any case, anywhere in the name), or when `pin`
or `pins` is its own word (PIN, UserPin, pin_code) or the name ends in `pin`. Names
that merely contain the letters p-i-n, such as DesktopInteract or Ping, are accepted
and no longer redacted from logs.

Windows validation:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected validation: 113 foundation PASS messages, 12 execution-runtime PASS
messages (125 total), and Pester Passed: 71, Failed: 0.

## 0.6.1 Native LDAP timeout hotfix

Corrects a live-directory hang in broad report searches. The Native LDAP provider
now uses `System.DirectoryServices.Protocols.LdapConnection` with an explicit bind
timeout, server search limit, and remaining wall-clock request timeout instead of
waiting inside `DirectorySearcher.FindAll()`. Automatic provider selection now
honors the configured profile preference and otherwise selects the timeout-aware
Native LDAP provider before the Active Directory module fallback.

Windows validation:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected validation: 114 foundation PASS messages, 12 execution-runtime PASS
messages (126 total), and Pester Passed: 72, Failed: 0.


## 0.6.2 directory converter scope hotfix

Corrects the `ConvertTo-KNATADAccountReportRecord is not recognized` failure
after a successful directory search. Account-report and administrative-account
converters now receive command-specific values as explicit arguments through the
module's search service. They no longer use `GetNewClosure()`, whose dynamic
module scope could not resolve KNAT private conversion functions.

Windows validation:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected validation: 114 foundation PASS messages, 12 execution-runtime PASS
messages (126 total), and Pester Passed: 72, Failed: 0.


## 0.7.0 endpoint and management health

Adds Blocks 45 through 48: endpoint health triage; ConfigMgr client health;
Tanium client health; and bounded Windows Update operational status. All four
commands are read-only. Tanium server names require explicit selection. Windows
Update status does not initiate an update scan and explicitly reports that
applicability and compliance were not evaluated.

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected validation: 119 foundation PASS messages, 12 execution-runtime PASS
messages (131 total), and Pester Passed: 80, Failed: 0.


## 0.8.0 consolidated health assessment and local reporting

Adds Blocks 49 through 52: read-only Trellix or McAfee endpoint-security evidence;
Windows and OEM baseline evidence, including the legacy SDC label; a consolidated
six-component health assessment; and local CSV or JSON report export. Management
server names remain opt-in. CSV reports intentionally omit management-server names.
Network report paths are rejected. No command initiates update scans, security scans,
policy actions, repairs, remediation, or compliance evaluation.

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected validation: 123 foundation PASS messages, 12 execution-runtime PASS
messages (135 total), and Pester Passed: 86, Failed: 0.
