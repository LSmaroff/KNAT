## 0.24.0 - in progress

Admin tools from the original feature plan (the prompts handed back from the earlier AI
tool), built in batches. The module exports 95 commands, up from 73.

### Added

- **Active Directory (ideas from the FIDI search tool).** A domain picker on Search AD lists
  this computer's domain and every enabled profile in `ActiveDirectory.domainProfiles`; AD Tools
  and AD Reports use the same domain (`Get-KNATADDomainProfile -Name Automatic` now works with
  profiles configured). User search adds DoD ID, first name, last name, organization, and rank
  (`Find-KNATADUser -Rank`, exact `personalTitle`); group search adds the group type; computer
  search can add IP addresses from DNS (`Find-KNATADComputer -ResolveIPAddress`); org mailboxes
  can be searched from Search AD. User detail reads lastLogon, IA training date, VPN (dial-in),
  employee type, and, at Advanced, the Exchange fields, org-box membership, send permissions,
  and managed objects. Object detail has `LockoutRecorded`.
- **Remote tools** tile: Remote Desktop, Computer Management, Event Viewer, Services console,
  and the C$ share for the computer (`Start-KNATRemoteTool`); a GPResult HTML report
  (`Export-KNATGroupPolicyReport`, saved under `Documents\KNAT\Reports\GroupPolicy` and opened);
  BitLocker recovery passwords (`Get-KNATBitLockerRecoveryKey`: returned only, never stored in
  Operations or logged).
- **User profiles** inventory kind (`Get-KNATUserProfile`: account, folder, loaded, last used).
- **Software and updates**: silent uninstall by exact name or product code
  (`Uninstall-KNATSoftware`: msiexec /x for Windows Installer programs, otherwise the program's
  own QuietUninstallString; nothing typed by the operator is run); Microsoft Update Catalog search
  and download (`Find-KNATUpdateCatalog`, `Save-KNATUpdateCatalogFile`); install an .msu or .cab
  on the computer (`Install-KNATUpdatePackage`, wusa or dism, no restart).
- **Your scripts**: list the .ps1 files of a folder such as the share drive
  (`Get-KNATScriptCatalog`; parsed, never run) and run one on the computer or on this PC
  (`Invoke-KNATScript -RunOn Target|Local`; a script with a ComputerName parameter gets the
  computer's name). The GUI remembers the folder.
- **Copy a file** to a folder on one or more computers with a SHA-256 check
  (`Copy-KNATFileToComputer`).
- **RSAT on this PC** (Diagnostics tab): `Get-KNATRsatStatus` and `Install-KNATRsat` (Features
  on Demand; `RSAT.featureSource` for an offline source; refused when `RSAT.allowInstall` is false).
- **Profile cleanup** (Remote tools): `Remove-KNATUserProfile` runs the operator's own cleanup
  script, shipped unchanged as `Tools\Remove-InactiveUserProfiles.ps1`, on the computer.
  Preview cleanup runs it with `-WhatIf`; KNAT reads the script's log back into one row per
  profile (Removed, Would remove, Skipped with the reason, Failed). Exclusions come from the
  `Profiles` settings.
- **Package deployment** (Software and updates): `Invoke-KNATPackageDeployment` copies a
  PSAppDeployToolkit package folder to the computer, runs `Deploy-Application.ps1` (toolkit 3) or
  `Invoke-AppDeployToolkit.ps1` (toolkit 4) as SYSTEM through a temporary scheduled task
  (Install, Uninstall, or Repair; NonInteractive), returns the exit code and the end of the
  toolkit log, and keeps the staged copy after a failure. Built from the operator's
  deployment script, without its credential prompt.

- **Storage map** (Remote tools): **Scan drive** measures every folder on a drive of the
  computer and opens a map of coloured blocks in its own window: one block per folder or
  large file, a bigger block uses more space, and a folder's contents are drawn inside its
  block. Pointing at a block shows its path, size, share of the used space and file count;
  double-click a folder to look inside it, **Up one folder**, Backspace or the folder trail
  to go back; right-click copies the path or opens the folder in File Explorer. The largest
  top-level folders are also listed in the results. **Show last map** opens the map again.
  `Get-KNATStorageMap` does the scan: it reads folder listings only (no file is opened,
  nothing is changed), does not follow junctions or folder links, counts cloud files that
  are not downloaded as zero, and returns what it has when it runs out of time. A whole
  drive takes from seconds to a few minutes.

- **Tanium setup in the app.** The Tanium tab is no longer parked: `Tanium.api.enabled` and
  `Tanium.api.allowTokenPersistence` now ship `true`. The tab starts with a three-step setup:
  the Tanium Server address (**Save Address** writes `Tanium.api.serverUrl` to the user's
  settings with `Set-KNATTaniumServerUrl`, and the window uses it at once), the API key, and
  when the key expires (a date, or the number of days chosen in Tanium). **How to get an API
  key** shows six steps for the Tanium Console, with this PC's IP address to copy into the
  key's trusted IP addresses; the steps are open until a key is saved. After a successful
  **Test Connection** the key is saved for the Windows account (DPAPI, as before) and the
  expiry date is recorded beside it (`Set-KNATTaniumApiTokenExpiration`,
  `Get-KNATTaniumApiTokenExpiration`). A banner on the tab says when the key expires; from
  `Tanium.api.tokenExpiryWarningDays` (2) days before, and once expired, KNAT also says so
  at startup. **Forget Saved Key** removes the key and its date. Nothing is sent to Tanium
  until an address is saved, and live questions stay off (`Tanium.api.allowLiveQuestions`).

- **Find computers in Tanium.** A new section on the Tanium tab searches the data the Tanium
  Server already holds (computers are not contacted): by serial number, last logged-in user,
  IP address, MAC address, computer name, model, manufacturer, operating system, or domain,
  with Contains, Equals, Starts with, or Ends with (`Find-KNATTaniumEndpoint`). **Any
  sensor...** searches the stored reading of a sensor you name or pick from **Load Sensor
  List** (`Get-KNATTaniumSensor`) and shows the reading beside each computer; Tanium stores
  readings only for the sensors its administrators registered, and KNAT says so for any other.
  The value and the sensor name are sent as variables, never as query text. Double-click a
  computer in the results (or right-click, **Open in Endpoint**) to open it in the Endpoint
  tab and connect; this also works for Active Directory computer results.

- **Tanium connection problems say where they stop.** `KNAT_TANIUM_UNREACHABLE` covered three
  different failures and the window showed the same code for each. Now: a connection that was
  made and then dropped is `KNAT_TANIUM_CONNECTION_CLOSED` (it was reported as "could not
  connect"); a failure at the Windows web proxy is `KNAT_TANIUM_PROXY` (it was reported as a
  wrong server name); the messages name the port and say what to check. When **Test
  Connection** gets no answer at all, KNAT checks the path step by step and lists the steps in
  the results: the address, the name lookup, the web proxy Windows uses for this account, the
  port, the secure (TLS) connection, whether the server answers a test request that carries no
  API key, and what Windows reported for KNAT's own request, then one sentence on what to do.
  The check says when the server asks for a CAC/PIV certificate that KNAT is not set to
  present. The check (`Test-KNATTaniumConnection -Diagnose`, private
  `Test-KNATTaniumNetworkPath`) never uses the API key, sends no query, and never changes
  certificate validation. The result also carries `ErrorDetail`, the scrubbed text Windows
  reported.

- **CAC/PIV switch on the Tanium tab.** **This server needs my CAC/PIV certificate** saves
  `Tanium.api.clientCertificateMode` (`SmartCard` or `None`) to the user's settings with the
  new `Set-KNATTaniumClientCertificateMode`, and the window uses it at once: the certificate
  picker appears, and the next request presents the certificate (Windows asks for the PIN).
  It was a settings-file edit and a restart before. The step-by-step check names the switch
  when the server asks for a certificate. A search or lookup that gets no answer now points
  at **Test Connection** in the Tanium status line.

- **Tanium details for a computer that does not answer.** When **Connect** on the Endpoint
  page cannot reach a computer and Tanium is set up (a saved server address and a usable API
  key), KNAT looks the name up in Tanium at once (`Get-KNATTaniumEndpoint -IncludePrimaryUser`,
  cached Tanium data only). The line under the target then says when Tanium last saw the
  computer and who used it last, with its full name, IP address, operating system, model and
  serial number, and every field Tanium returned is in the results below. The local computer
  and IP addresses are not looked up. Without Tanium set up, the line says where to set it up.

- One new remoting seam, `Invoke-KNATRemoteSessionOperation`, holds the fixed script blocks for
  uninstall, update install, script run, and file copy; it stages files under the target's
  `Windows\Temp\KNAT-<id>` and removes them.

### Changed

- **Results pane (property sheet).** One result (Computer Summary, an object detail) shows as
  cards: its fields are grouped (General, Status, Windows, Hardware, Storage, Network, Users and
  accounts, Dates and times, Files and paths, Identifiers, Record) and the cards are laid out
  in as many columns as the pane has room for. Several results show only the key columns, and
  the cards of the selected row sit under the table; "Details" in the results header hides
  them to give the table the whole height, and "All columns" brings back every column. Column
  headers read as words ("Total physical memory").
- **Compact tables.** Rows are 22 px high (28 before) with 12.5 px text, so long lists show
  more rows at once.
- **Readable values.** Sizes show as GB, MB, or TB instead of bytes, dates as local
  `yyyy-MM-dd HH:mm`, True and False as Yes and No, percentages as "30.2%", and time spans as
  "2 d 1 h 10 min". JSON,
  Copy, and Export keep the original values.
- **Speed.** The module loads its 360 source files as one script block (about 2.5 times faster
  here, more with antivirus scanning); the per-file load remains as a fallback that names a file
  that fails. Without graphics acceleration or in a Remote Desktop session, the blur glow and
  drop shadows are left out (`KNAT_VISUAL_EFFECTS=Full` keeps them). The results divider moves
  on release instead of on every pixel, and the table virtualizes its columns.
- Uninstall, update install, script runs, file copy, profile cleanup, and deployments cannot be
  cancelled halfway (Esc), so a computer is never left in between.

## 0.23.1 - 2026-12-16

Fixes from the first NIPR field test of 0.23.0.

### Fixed

- The six ConfigMgr actions failed on a remote computer with WMI error `0x8004101e`
  (`SMS_Client` methods cannot be called through a remote CIM session). A remote computer now runs
  `SMS_Client.TriggerSchedule` itself over PowerShell remoting, through the new private seam
  `Invoke-KNATEndpointRemoteCommand`, the only endpoint code that calls `Invoke-Command`. Local
  calls still use CIM.
- `Save-KNATTaniumApiToken` (and "Remember on this PC") failed on a normal account the second
  time with "SeSecurityPrivilege": `Set-Acl` rewrote the audit section of a protected file. The
  token file and folder now get their access rules through `SetAccessControl`.
- Signed-in users had no Active Directory names on an account without a configured domain
  profile. With no `ActiveDirectory.domainProfiles` at all, `Get-KNATADDomainProfile` now returns
  an "Automatic" profile for the signed-in user's domain (`USERDNSDOMAIN`; search base built from
  the domain name). Nothing is guessed when profiles exist or the user has no domain.
- The live BitLocker Pester test and the self-test check failed on a normal account. Without
  elevation they accept the `AccessDenied` result.

### Added

- GUI: a **Quick fixes** tile, first on the Endpoint page (Flush DNS cache, Update Group Policy,
  Clear print queue, Restart print spooler, ConfigMgr machine policy, Restart Tanium client).
  The top row of tiles has five columns, with shorter descriptions.
- A service that is not found names up to five services with a similar name (read-only query).
- Field test: `-PickLogOffUser`; `-LogOffUserName` accepts `DOMAIN\name`; the Tanium token prompt
  can take the token from the clipboard and clears it.

## 0.23.0 - 2026-12-14

Endpoint workspace. KNAT becomes an endpoint-first remote management tool, and the window gets
the "Indigo Beacon" look.

### Added

- Commands (the module exports 73, up from 69): `Get-KNATEndpointOverview`, `Get-KNATSignedInUser`,
  `Invoke-KNATEndpointAction`, `Start-KNATRemoteConsole`.
- `Invoke-KNATEndpointAction` actions: RestartComputer, ShutDownComputer, LogOffSession,
  StartService, StopService, RestartService, StopProcess, ClearPrintQueue, ClearDnsCache,
  UpdateGroupPolicy, six ConfigMgr client schedule triggers, and RestartTaniumClient. All run
  through CIM; every one is recorded in category `EndpointAction` as state-changing.
- Signed-in rule: RestartComputer, ShutDownComputer, LogOffSession and StopProcess read who is
  signed in first. With nobody signed in they proceed; otherwise KNAT names each user (user name,
  Active Directory display name and title, session state) and asks. `-Force` skips the question.
- Admin accounts: `Identity.administrativeAccountSuffixes` (shipped `.adw` and `.adf`).
  `Get-KNATIdentityContext` gains `IsAdministrativeAccount`, `MatchedAdministrativeSuffix`,
  `AdministrativeFeaturesAvailable` and `ElevationRecommended`. Remote PowerShell and the fixes
  need an admin account that is elevated, in the commands as well as in the window.
- Refusals: KNAT does not restart or shut down the computer it runs on, log off its own session,
  or end protected Windows processes.
- GUI: a command bar at the top (type a computer name and press Enter to connect, or pick a
  command; Ctrl+K), a Connect action with an overview line, eight action tiles with one page each,
  ring gauges, results grouped by status, and a "Relaunch as administrator" offer on an admin
  account that is not elevated.

### Changed

- GUI look: "Indigo Beacon" replaces "Ember". Corbel text, Segoe UI Black headings, a magenta to
  violet to indigo accent, 28 px controls, slightly rounded corners, a colour mesh and contour
  lines in the background, switches in place of check chips.
- GUI tabs: Endpoint, Active Directory, Tanium, Operations, DRA. The three Directory tabs are
  sections of Active Directory (Search AD, AD Tools, AD Reports). The Health tab's controls are
  the Health checks tile on the Endpoint page and use the page's Target. Diagnostics is reached
  from the command bar.
- GUI: the status bar is gone. The status line, the busy bar and Cancel are in the results
  header, and the Close button is the title bar's.
- GUI: an inventory run is named after its view (for example "Services") in the status line and
  Session History, in place of "Endpoint Inventory".
- GUI: Enter in the Target box connects (it ran Computer Summary before). Computer Summary is on
  the Inventory page.
- Status words: Stopped, NotFound, AccessDenied, TimedOut and Offline are red; Disconnected,
  Paused, NoResponse, Cancelled and SucceededWithWarnings are amber, in pills, group headers and
  gauges alike.

### Removed

- GUI: the quick "Health Assessment" button and its two "Include ... server names" switches on
  the Endpoint tab (the Health checks page has both), and the status bar's Close button.

### Notes

- Temporary: `Tests\Manual\Invoke-KNATFieldTest.ps1` runs the checks that only a NIPR workstation
  can answer (environment, identity, Connect with Active Directory names, the build, the fixes
  against a named test computer, the remote console, Tanium, and the window) and writes a full
  report and a shareable copy with names and IDs replaced. It will be removed once those
  questions are answered.
- Not verified against real remote computers; see `Documentation\ENDPOINT-ACTIONS.md`.
- Deployment, uninstall, KB install, profile clean-up, a storage map, script plugins and the
  Tanium serial search and question builder are planned for later releases.

## 0.22.0 - 2026-12-09

Tanium Gateway client. Adds read-only access to Tanium Gateway (Tanium's GraphQL API) from the
command line and a new Tanium tab. Everything ships turned off. `Documentation\TANIUM-GATEWAY.md`
is the design.

### Added

- Commands (the module exports 69, up from 60): `Get-KNATTaniumProvider`,
  `Get-KNATTaniumClientCertificate`, `Test-KNATTaniumConnection`, `Get-KNATTaniumEndpoint`,
  `Get-KNATTaniumInstalledApplication`, `Get-KNATTaniumComputerGroup`,
  `Invoke-KNATTaniumQuestion`, `Save-KNATTaniumApiToken`, `Remove-KNATTaniumApiToken`.
- Configuration: `Tanium.api` (server URL, timeouts, result caps, busy retry, client
  certificate, token persistence, live questions). The API gate opens only when
  `Tanium.enabled` and `Tanium.api.enabled` are both the Boolean `true`; live questions and
  token persistence each need their own gate too. All gates ship closed, `serverUrl` ships
  empty, and the sensor allow-list ships empty. When the user configuration is invalid and
  the last-valid copy is used, the three `Tanium.api` gates return to their shipped values.
- Transport: one HTTP seam for every Tanium request. TLS 1.2 is added on Windows PowerShell 5.1
  only when the process does not already use the system default; certificate validation is
  never skipped; redirects are refused; HTTP 503 is retried a bounded number of times; and
  transport, HTTP and GraphQL errors become `KNAT_TANIUM_*` errors in both hosts.
- CAC/PIV: `clientCertificateMode` `SmartCard` presents a client certificate from the current
  user's store; `clientCertificateThumbprint` pins one.
- API token: passed as a SecureString, or saved encrypted with DPAPI for the current Windows
  user under `%LOCALAPPDATA%\KNAT\Secrets` when `allowTokenPersistence` is `true`. It is never
  a configuration value, and logs, operation records, errors and support bundles are scrubbed
  of anything shaped like a Tanium token.
- Operation records: cached reads are recorded in category `Tanium` (read-only); live questions
  in category `TaniumLiveQuestion` (state-changing, because endpoints run the sensor).
- Diagnostics: `Get-KNATDiagnosticSnapshot` reports the Tanium gates and whether a saved token
  exists, without reading it or contacting Tanium. Support bundles never include the token.
- GUI: a ninth workspace tab, Tanium (Ctrl+9), shown as "Tanium (Parked)" and disabled while the
  gate is closed. It has a token box (a PasswordBox read only as SecureString), "Remember on
  this PC" and "Forget saved token" when persistence is allowed, a certificate picker in
  SmartCard mode, Test Connection, endpoint lookup, installed applications, computer groups and
  membership, and a live-question panel that lists only allow-listed sensors and asks for
  confirmation (default No) before asking.
- Tests: `Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1`, an operator-run read-only check against
  a real Tanium Server (with an optional, confirmed live question), and Pester tests for every
  Tanium layer, including one that runs the smoke test against a simulated Gateway.

### Notes

- The two schema-check queries the smoke test uses alias the GraphQL introspection field
  (`schemaType: __type`), because Windows PowerShell 5.1's `ConvertFrom-Json` reads a `__type`
  key as a .NET type hint and fails.
- With nine tabs, the tab bar wraps onto two rows at the default window width.
- Not verified against a real Tanium Server; `Documentation\TANIUM-GATEWAY.md` section 15 lists
  what the smoke test checks.

## 0.21.1 - 2026-12-09

Code-review hotfix for 0.21.0. A full review of the package found defects in the GUI, the execution runtime, inventory, Active Directory, health, DRA group moves, configuration, logging, and the launcher. This release fixes them and adds regression tests for each fix. No public command was renamed or removed, the module still exports 60 commands, and DRA stays parked and disabled by default. Data-contract additions are listed in the README section for 0.21.1.

### GUI

- The highlight on the selected workspace tab is no longer cut off on the right. The gap between tabs moved from the TabItem margin, which WPF's TabPanel subtracts twice, into the tab template, and the keyboard focus ring follows it.
- The GUI window no longer closes when a background action fails without result rows (worker could not start, could not be read, or could not import the KNAT module). The failure is shown and the window always leaves its busy state, even if displaying a result fails.
- The GUI worker reports 'The KNAT module could not be imported in the GUI worker' with the reason, instead of a confusing '&' expression error.
- PowerShell 7 now exits after the GUI is closed during a running action or after a cancel that did not stop in time (the worker runs each action on its own STA thread).
- Esc closes an open drop-down during a run, and cancels only runs that can be cancelled.
- Screen readers announce the status bar text instead of the fixed word 'Status' (pwsh 7; Windows PowerShell 5.1 still runs WPF in legacy accessibility mode).
- Command palette rows no longer take keyboard focus, and hovered rows use the high-contrast hover text colors.
- The recent-computers menu grows up to 420 px, and long names end in an ellipsis with the full name in a tooltip.
- GUI CSV export: text cells that start with =, +, -, @, a tab, a carriage return or a line feed now get a leading apostrophe, so spreadsheet programs show them as text instead of running them as formulas. Numbers, plain signed numbers such as - or -1, and the JSON export are unchanged.
- GUI CSV export: nested values are always JSON arrays (one item gives ["x"], no items gives []). Version values, including the PowerShell 7 version, are written as text such as 10.0.26100 instead of JSON objects.
- GUI Table view: in PowerShell 7, PowerShell version values show as text (for example 7.7.0) instead of a JSON object.
- GUI notices: a target result with Status SucceededWithWarnings (for example an unreadable uninstall registry view or failed process-owner lookups) now shows 'The collector reported warnings for <target>; the results may be incomplete.' in the status bar, summary and Session History.
- GUI DRA handoff: in PowerShell 7.5 and later, DRA parameter JSON keeps date-like text exactly as typed (ConvertFrom-Json -DateKind String), matching Windows PowerShell 5.1.
- Actions that complete with warnings or other notices now show a warning (amber) status instead of a success status.
- The JSON view always shows results as a JSON array, even for a single result or error row.
- Warnings about an operation file that is still being written now appear in the Operations notice instead of the console.
- When one operation record is unreadable, the remaining history is ordered correctly across the daylight-saving fall-back hour.
- Configuration warnings are now shown once in the GUI at startup, and written as PowerShell warnings in command-line mode.
- Export paths on PowerShell drives are checked at their real location, and drives that cannot be identified as local are rejected.
- Health collection warnings are now included in the result notice.
- JSON exports write dates as ISO 8601 text with time-zone offset on Windows PowerShell 5.1 too.
- The window and background worker refuse to run KNAT code loaded from a folder other than the selected installation.
- If the window cannot display a finished action's result, it still records what the action did (for example, a submitted DRA group-move batch and its operation ID) instead of skipping that step.

### Launcher and application

- Launcher: KNAT now starts when -ModulePath is given in 8.3 short-name form (for example C:\PROGRA~1\KNAT\...\KNAT.psd1) instead of refusing it with 'KNAT did not import from the selected manifest'.
- Launcher: KNAT now validates and starts from folders whose path contains [ or ] (for example 'KNAT [Prod]'). It refuses to start, and names the folder, when the path has an unmatched [ (a lone ] is read literally and works) or when PowerShell's wildcard reading of the path also matches another folder (for example 'KNAT P'), so code from that other folder can never load. After import, the launcher checks that the module came from the validated folder.
- Launcher: an empty, partial or malformed Application\Current.json now fails with a message that names the pointer file instead of a strict-mode property error. Both hosts require schemaVersion "1.0" and a text activeVersion.
- Start-KNAT: a failure after the GUI window opened is logged as FunctionFailed (Show-KNATMainWindow) instead of ApplicationStartupFailed. ApplicationClosed after any failure has Status Failed, and GuiActionCount is null when the GUI session failed. Normal sessions log as before.

### Operations and execution

- Viewing the results or progress history of a running operation no longer makes the run fail with a file-sharing error; readers share the file and retry briefly.
- A result or progress line that is still being written, or a tail of NUL bytes left by a power loss, is skipped with a warning instead of making the read fail or hiding the complete records (also on PowerShell 7).
- A run that ends early (error, Ctrl+C, or a stopped pipeline) is now recorded as Interrupted, with unfinished targets marked Unknown, instead of staying Running or being reported as Completed.
- A timed-out worker that is blocked in a .NET call no longer freezes the scheduler or the end of the run; it is stopped asynchronously and abandoned after at most 3 seconds.
- A retry delay no longer pauses work on other targets.
- Changed: the execution checkpoint is rewritten every 25 completed targets and at the end, instead of after every target; a failed checkpoint or progress write now warns once instead of stopping the run.
- Progress records now report the current batch while a run is in progress.
- Import-KNATTarget -ComputerNameColumn is now honoured even when the file also has ComputerName, DnsHostName or Name columns.
- CSV RowNumber is now the physical line of each record, which stays correct with comment lines, blank lines and multi-line quoted fields.
- An input object whose RowNumber is not a positive whole number no longer aborts the run.
- A run that crosses the end of daylight saving time no longer fails at the end, and Get-KNATOperation now orders runs by UTC start time.
- DNS and ICMP failures now show the underlying cause on Windows PowerShell 5.1.
- Get-KNATOperationResult and Get-KNATOperationProgress now read the right file for drive-relative and single-letter PowerShell-drive -Path values.
- Get-KNATOperationResult, Get-KNATOperationProgress -History and the GUI Operations workspace skip a result or progress line damaged by an interrupted write, instead of failing to read the whole operation. Skipped lines are reported in one warning that gives how many were skipped and the first line number, never the line content; in the GUI the warning appears in the notice.
- An execution run that ends without an outcome for every target is now recorded as Interrupted instead of Completed.
- A JSON Lines record is no longer joined to a final line that an interrupted earlier write left without a line break.
- Stop-KNATOperation help now explains how a DRA group-move batch handles a stop request.

### Inventory

- Logon events: `-InteractiveOnly` now filters logon types 2, 7, 10 and 11 in the Security-log query, so `MaxEvents` no longer hides interactive logons behind newer network logons.
- Logon events: `Get-KNATLogonEvent` without `-EventType` (and the GUI Logon Events view with no filter values) no longer fails every target with "The property 'Count' cannot be found on this object".
- Event, logon and Windows Update event results add `Truncated` and a warning when more events matched than `MaxEvents`; the GUI shows its result-limit notice.
- Event records keep unnamed EventData values (`Value1`, `Value2`, ...) and keep a binary property as one value; event XML that cannot be read gives a warning instead of an empty EventData.
- Network inventory: adapters without a gateway, DNS server or subnet report empty lists; `PrimaryIPAddress` prefers an adapter with an IPv4 default gateway, skips loopback and link-local addresses, and is empty instead of failing when no IPv4 address exists.
- Network connections: a filter value with no match returns no rows instead of failing the target; `State`, `RemoteAddress` and `RemotePort` are documented as TCP-only and no longer return unfiltered UDP endpoints.
- Installed software: one unreadable, missing or mistyped uninstall value no longer drops the rest of the registry view (local and remote); failures are summarized in one warning per view, and remote reads skip values that are not needed.
- Sessions: the quser.exe fallback returns its rows as raw text (`RawText`, `RawSessionText`) with unknown counts instead of reporting zero sessions; 'No User exists' is reported as no sessions.
- Computer summary, hardware, operating-system and BitLocker inventory no longer fail with 'Index was outside the bounds of the array' on empty CIM results; a missing system drive gives a Partial summary with a warning.
- Printers: `Local` and `Network` come from the PrintManagement queue type, `Default` and `WorkOffline` from Win32_Printer (unknown values are empty, not False; `Default` is empty for remote computers), and the Win32_Printer fallback no longer fails with 'Invalid query'. Print jobs report `SubmittedAt` on the PrintManagement path.
- Inventory results now keep the collector's warning text in the result data, so the GUI notice and results.jsonl show the actual warnings.
- Inventory targets that fail with a .NET TimeoutException or the WinRM 'within the time specified' message are now reported as TimedOut instead of Failed.
- Computer summary failures now include the underlying cause (for example 'Access is denied.'), so they are classified correctly.
- CIM queries and registry method calls for one target now share one time budget (the BitLocker method calls do not use it yet), so a slow component cannot start again with the full timeout; WMI timeouts (WBEM_S_TIMEDOUT) are reported as timeouts.

### Active Directory

- Native LDAP searches returned text attributes as byte arrays, so names showed as numbers, accounts looked disabled, and GUIDs and dates were wrong. Text is now decoded, and binary attributes such as objectGUID and objectSid stay binary.
- Native LDAP searches no longer add a blank first result. An empty search returns no rows, and a detail lookup that finds one object no longer reports 'not resolved uniquely'.
- WhenCreated and whenChanged from Native LDAP (LDAP GeneralizedTime) now show as UTC dates instead of being empty.
- Never-set FILETIME values (0 or the maximum), such as accountExpires, pwdLastSet, lockoutTime and lastLogonTimestamp, now show as empty instead of 01/01/0001.
- Domain profiles that leave out the optional server or preferredProvider keys no longer fail. server defaults to the domain and preferredProvider to ActiveDirectory.defaultProvider.
- Get-KNATADGroupMembership in Both mode no longer drops nested groups when an account has many direct groups. When nested groups exceed the result limit, Truncated is true, IsComplete is false and a warning explains it.
- Transitive and Both group membership now include the groups that contain the account's primary group (for example BUILTIN\Users through Domain Users). If that search fails, the result is marked incomplete with a warning.
- One direct group that cannot be read (deleted, restricted or in another domain) no longer fails the whole membership lookup. It is listed by distinguished name, and the result is marked incomplete with a warning.
- Get-KNATADGroupMember now lists contacts and foreign security principals. Member ObjectType can be Contact, ForeignSecurityPrincipal, another directory class name or Unknown, and managed service accounts are reported as Computer.
- With Native LDAP, attributes with more values than the domain controller returns at once (for example member above 1500) are no longer empty. The first values are used, the search warns that the list is incomplete, and membership built from a partial memberOf is marked incomplete.
- Changed: Directory object details (schema 1.1) cap each multi-valued attribute at ActiveDirectory.maximumResultLimit (500 by default). They list capped or partial attributes in the new TruncatedAttributes property and explain them in the new Warnings property.
- Active Directory provider selection no longer fails with an index error under strict mode when a provider is missing from the provider list.

### Health

- Health reports: CSV rows from the six single-component health commands (endpoint health, ConfigMgr, Tanium, Windows Update, endpoint security and Windows baseline) now contain their values. This includes results read back from operation storage and raw component objects. OverallState stays blank on those rows.
- Health reports: skipped, cancelled and Windows baseline rows no longer show a phantom FindingCount or CollectionWarningCount of 1. AssessedAt falls back to CollectedAt, and JSON records keep the target name of skipped and cancelled results.
- Health reports: CSV text that begins with =, +, -, @, a tab or a line break is prefixed with an apostrophe so spreadsheet programs do not evaluate it. JSON is unchanged.
- Health reports: session-only PowerShell drive letters are resolved to the folder they map to before the local-path checks, and unknown drive letters are rejected. The folder check, folder creation and write all use the Windows file-system namespace.
- Endpoint health reports Unknown (coverage Partial) instead of Healthy/Complete when system-drive free space or every pending-restart check could not be evaluated. Windows Update status reports Unknown instead of Available when every restart check failed. Consolidated assessments in these cases report Incomplete.
- ConfigMgr, Tanium and endpoint-security client health now report Unknown instead of a 'service was not found' warning when the Win32_Service query itself failed.
- Consolidated health assessments, Windows baseline and endpoint health keep the collectors' failure causes (for example 'Access is denied.') when no evidence could be collected, so the target is classified AccessDenied instead of Failed.
- Consolidated health assessments give each component an equal share of the remaining time budget instead of the whole TimeoutSeconds. One stalled component is then recorded as unavailable instead of all evidence being lost at the worker deadline.
- Windows Update status adds TotalInstalledHotFixCount, MaximumHotFixes and Truncated. InstalledHotFixCount is still the number of returned records.
- Endpoint-security health now parses the agent's compact LastUpdateCheck timestamp (yyyyMMddHHmmss).
- Health JSON reports now store dates as ISO 8601 text with their offset in Windows PowerShell 5.1 as well as PowerShell 7.

### DRA group moves

- GUI: Execute DRA Group Moves turns off and clears the typed confirmation phrase as soon as the batch is submitted, so the same plan cannot be submitted twice, even after a failed run. Import and validate the plan again to run another execution.
- DRA group moves: `Stop-KNATOperation` now stops `Invoke-KNATDRAGroupMove` between rows. The row being submitted or verified finishes and keeps its outcome; every later row is recorded as `Cancelled` and is not submitted, and the operation ends `Cancelled` with `CancelledCount`.
- DRA group moves: after the first `SubmissionFailedOrUnknown` row, KNAT submits no further rows in the batch and records each remaining row as `NotSubmitted` (counted as skipped). A DRA outage no longer runs every remaining row into the vendor timeout.
- DRA group moves: before each `Move-DRAGroup` call, a progress record names the row. Ctrl+C or an unexpected error now records the row in progress (`SubmissionFailedOrUnknown` with `Submitted` = `Unknown`, or `MovedVerificationFailed` when verification was running; error code `KNAT_DRA_MOVE_INTERRUPTED`) and closes the operation as `Interrupted` with an end time instead of leaving it `Running`.
- DRA: `DRA.enabled`, `DRA.allowGroupMove` and a plan's `ReadyForExecution` now open only for the Boolean value `true`, so text such as `'false'` no longer opens them in `Invoke-KNATDRAGroupMove`, `Test-KNATDRAGroupMovePlan` or `Get-KNATDRAObject`. `Safety.confirmOncePerBatch` replaces the per-row prompts only when it is Boolean `true`.
- DRA online validation: when both DRA lookups for one row fail, the remaining rows skip their lookups (`Online lookup skipped because both DRA lookups failed for row N.`), so an outage costs two lookups instead of two per row. The `DRA group-move preflight failed.` error now names the first row errors.
- DRA group-move plans: `RowNumber` and duplicate-row messages now give the CSV line on which a row starts, including files with a `#TYPE` line, blank lines or quoted values that span lines.
- DRA group moves: a batch whose final operation record is rejected is now closed as `Interrupted` instead of staying `Running`. The daylight-saving fall-back failure itself is fixed in `New-KNATOperation`.
- DRA group-move plans are bound to the path they were imported from. Changing the path disables validation, preview and execution until the plan is imported again, and an import or validation whose path changed while it ran is not applied.
- DRA group-move buttons stay disabled while any action runs; Import and Browse refuse while busy without clearing the plan or operation ID.
- Changed: GUI group-move validation now requires a change ticket and a reason, applies them to every row (overriding per-row CSV values), and always validates the imported plan. Preview and Execute require a ticket and reason on every eligible move.
- When online validation does not authorize execution, the GUI shows the plan-level reasons. Offline validation shows plan-level errors. Rows whose DRA lookups were skipped show NotResolved instead of OnlineValidated.
- The DRA group-move completion message now explains that rows after a SubmissionFailedOrUnknown row are not submitted and are recorded as NotSubmitted.
- DRA settings given as text (for example "false") no longer enable the DRA workspace, group moves, or the installer prompt.
- Invalid DRA parameter JSON no longer repeats the entered text in the error on Windows PowerShell 5.1.
- When you refresh a DRA group-move operation and its results file ends with an incomplete record, KNAT now shows the skipped-record warning in the result notice. Before, the warning was dropped without a trace.
- Re-validating a DRA group-move plan no longer carries forward earlier online-lookup errors; CSV import errors are kept.
- The diagnostic snapshot now reports DRA as enabled only when the setting is the Boolean value true.

### Configuration, logging and support

- Fields named with a plural PIN, such as PINs, UserPINs, DevicePINs or userpins, are hidden in logs and support bundles again, and DRA requests with such parameter names are rejected. Ordinary names such as Ping, Mapping or DesktopInteract are still shown.
- An Active Directory domain profile that lists only name, domain, searchBase and enabled is validated correctly. A missing required key is reported as a field error and no longer as a strict-mode exception. An empty preferredProvider means the default provider. Unknown profile keys and doubtful server values are reported as warnings.
- On Windows PowerShell 5.1, a malformed configuration file is no longer copied into warnings, diagnostics.json, the application log or validation errors. The parser reason and the line and column are kept.
- Relative configuration paths are resolved against the PowerShell location. A bare file name no longer crashes, and a relative path no longer reads a different file than the one that was checked.
- A configuration file that is not a single JSON object, for example 'true', '5' or '[{}]', is rejected. It no longer replaces the last-valid copy with the shipped defaults.
- Configuration values of the wrong type, such as text for an integer, an array for a text setting or an object for a list, are reported as field errors and no longer cause host-dependent exceptions.
- Security: When the user configuration is invalid and the last-valid copy is used, the DRA enabled, allowInstallPrompt and allowGroupMove gates stay closed at their shipped values, with a warning.
- Get-KNATLog skips damaged lines with one warning and no longer fails on them. It never leaves the log file locked, reads while KNAT is writing, and returns timestamps as local time, including old Windows PowerShell 5.1 lines.
- Logs and saved results store dates as ISO 8601 with the UTC offset in both PowerShell editions. Windows PowerShell 5.1 used to write \/Date(ms)\/ and lose the offset.
- The support bundle's logs.json is always a JSON array. It holds the most recent events from up to 7 days of application logs, including the temporary fallback log, and the bundle README lists the dates included.
- Writing JSON Lines files no longer uses a named mutex, which failed with Access Denied when KNAT ran under another account or elevation level at the same time. Writers now wait a bounded time for the file instead.
- Configuration and operation JSON files can be read while KNAT is replacing them, and a short sharing violation no longer makes the replace fail.
- Field names that merely contain 'pin', such as DesktopInteract, mappingMode and Ping, are no longer redacted or rejected as DRA parameters. Passwords, PINs, tokens, secrets, keys and cookies are still redacted.
- The warning for a doubtful Active Directory profile server value now also covers a backslash, for example 'dc01\share', as well as a forward slash and whitespace.
- Support bundles and DRA request files now resolve session-only PowerShell drives to the real local folder, and reject unknown drive letters with a clear error.

### Tests

- The NotCancellable and window-closing tests now fail when their guards are removed; new behaviour tests cover the GUI completion, worker and DRA group-move paths.
- Gui.Tests and Application.Tests no longer write the operator's Documents\KNAT application log or knat.last-valid.json, and the shipped-configuration DRA test loads only the shipped defaults.
- Added 59 inventory regression tests to `Tests\Unit\Inventory.Tests.ps1`, including the CIM time-budget and timeout-classification tests.
- Changed: Directory unit tests now check the exact enabled/disabled polarity of generated LDAP filters.
- The identity unit tests no longer read or write the operator's Documents\KNAT configuration.
- The DRA installer rejection test now checks the guard messages behind launch and UNC tripwires, and the group-move online-validation guard test is no longer vacuous. New tests cover stop requests, the halt after a failed submission, interrupted batches, text gate values, preflight outages, a rejected final record and CSV line numbers (13 new Pester tests).

## 0.21.0 - 2026-12-08

- Restyled the WPF window with the "Ember" look: theme resources (colors, radii, fonts, icons) at the top of `MainWindow.xaml`, a custom title bar through `WindowChrome`, a pill-shaped tab bar, a raised results sheet with a segmented Table, JSON, and Session History control, tinted status pills, and a status-bar dot that follows the last outcome.
- Added a command list (Ctrl+K) limited to read-only actions, a keyboard shortcut sheet (F1), Ctrl+1 through Ctrl+7 tab switching, session-only recent targets (Recent button and Alt+Down), right-click copy for result cells with a confirmation toast, an error line under rejected fields, and a first-launch empty state.
- High Contrast themes map every theme brush to a system color; with Windows animation effects off, nothing fades or moves.
- `Show-KNATMainWindowCore` gained UI-only helpers for these features, and its status and result helpers take an optional tone and lead text. Actions run from the command list raise the existing button's Click event. Every control name, tab header, validation rule, confirmation, and DRA gate is unchanged.
- Added `Documentation\UI-DESIGN-GUIDE.md`. No public command, configuration key, schema, or DRA default changed, and no tests were added or removed.

## 0.20.0 - 2026-12-08

- GUI actions now run in a background runspace through new private helpers (`New-KNATGuiActionWorker`, `Start-KNATGuiAction`, `Receive-KNATGuiAction`, `Stop-KNATGuiAction`, `Close-KNATGuiActionWorker`, and `Invoke-KNATGuiActionWork`). The window stays responsive, shows progress and elapsed time, and offers Cancel and Esc for read-only actions. Write and submit actions cannot be cancelled and block closing the window until they finish.
- Replaced the fixed workspace/result layout with a draggable splitter and scrolling tabs. The Table view now shows about 16 rows at 1240x860 on every tab, and the window fits the screen's work area on start.
- Validation failures mark the field (border, tooltip, focus), keep the current results, and are recorded as `Rejected` in Session History.
- Inputs that do not apply to the selected endpoint inventory view, directory report, or health assessment are disabled and no longer validated.
- Added `ConvertTo-KNATGuiDisplayRow`, which flattens arrays, nested objects, and byte arrays for the Table view and builds a column union across rows. JSON and export are unchanged.
- Added a results summary line, a Session History Duration column, Enter-to-run for read-only query fields, access keys, accessible names for every input, and a high-contrast fallback for the primary button style.
- The Operations and Session History grids use explicit columns, and the Operations list is no longer capped at about five rows.
- DRA module check and read-only DRA query now run in the background worker. A guard ignores DRA group-move validation results that arrive after the plan inputs changed.
- Added `GuiResponsiveWorkspace.Tests.ps1` (21 Pester tests). No public command, configuration key, schema, or DRA default changed.

## 0.19.0 - 2026-12-08

- Added Blocks 93 through 96 for a read-only WPF Operations workspace over local operation history.
- Added bounded operation listing (row limit 1 through 1000, default 100) with optional exact function and status filters and an optional existing local operation-history folder.
- Added selection that fills the operation ID without reading history, plus Show Detail, Current Progress, Progress History, and Target Results actions through the existing public operation readers.
- Added detail fields for counts, timing, report and checkpoint paths, progress and result file availability, cancellation requests, and a bounded sample of failed or timed-out target errors. The sample is taken from at most the latest 1000 unsuccessful target results and is reported in `FailedTargets`, a flat `FailedTargetSummary` for the Table view, `FailedTargetTotal`, and `FailedTargetSampleCount`. Cancelled, skipped, declined, and similar rows without an error do not displace real failures, and notices report a truncated sample or scan.
- Added truncation notices for listing, progress history, and target results, and `Unreadable` rows that keep readable history visible when one stored record is damaged.
- Reused the shared Table, JSON, Session History, and Export Results behavior. No public command, configuration key, or DRA default changed.
- Added private helpers, a GUI operation-history Pester suite, and a foundation self-test check.
- Stored target-result errors missing `Category`, `Code`, or `Summary` no longer fail the Target Results and Show Detail actions under strict mode.
- Operations filter labels share one grid with their inputs, and the operation list is capped at about five rows so the shared Table view keeps room at the default window size.
- Fixed GUI DRA parameter JSON validation so arrays, one-element arrays, and scalar values are rejected in both Windows PowerShell 5.1 and PowerShell 7. Previously 5.1 accepted top-level arrays and both hosts accepted scalars.

## 0.18.0 - 2026-12-08

- Added Blocks 89 through 92 for the guarded WPF DRA group-move workflow.
- Added local CSV selection, import, structured preview, and offline and online validation actions.
- Added plan-specific case-sensitive typed confirmation, a final warning prompt, and `-WhatIf` preview.
- Added submitted-operation refresh through existing operation, progress, and result services.
- Retained shipped-false `DRA.enabled` and `DRA.allowGroupMove` gates, no automatic retry, and no automatic rollback.
- Added private normalization and confirmation helpers plus Pester coverage.

## 0.17.0 - 2026-12-08

- Added bounded CSV import for DRA group-move plans with `MoveToOU` compatibility.
- Added duplicate, no-op, distinguished-name, OU, domain, ticket, and reason validation.
- Added optional online read-only preflight for DRA groups, OUs, and command metadata.
- Added the separate shipped-false `DRA.allowGroupMove` state-changing gate.
- Added sequential high-impact execution, structured per-row results, operation history, and bounded verification.
- Added synthetic example data, focused documentation, and Pester coverage.

# Changelog

## 0.16.0 - 2026-12-08

- Added Blocks 81 through 84 for DRA parking, local diagnostic snapshots, protected support-bundle ZIP export, and GUI diagnostics integration.
- Disabled DRA and its installer prompt in shipped defaults while retaining the source for later reactivation.
- Added `Get-KNATDiagnosticSnapshot` with no network, remote, or DRA provider activity.
- Added `Export-KNATSupportBundle` with local-path enforcement and opt-in protected configuration and bounded local logs.
- Added a WPF Diagnostics workspace and cumulative synthetic/Pester coverage.

## 0.15.0 - 2026-12-08

- Added Blocks 77 through 80 for optional DRA PowerShell provider discovery, import, read-only object queries, and GUI integration.
- Added `Get-KNATDRAProvider` and `Get-KNATDRAObject` without exposing DRA mutation commands.
- Added a user-confirmed GUI prompt to select and launch authorized local DRA MSI or EXE media when extensions are missing.
- Added configuration for DRA enablement, installer prompts, default domain, servers, ports, and bounded timeout.
- Retained local non-submitted DRA handoff artifacts and added synthetic tests that contact no DRA server.

## 0.14.0 - 2026-12-08

- Added Blocks 73 through 76.
- Added a dedicated GUI health workspace with selectable endpoint, ConfigMgr, Tanium, Windows Update, endpoint-security, Windows-baseline, and consolidated evidence views.
- Added validated disk warning/critical percentages and bounded recent-hot-fix controls for one operator-selected target.
- Kept Tanium and endpoint-security management server names explicitly opt-in.
- Added local CSV or JSON health-report creation from the most recent successful health result through `Export-KNATHealthReport`.
- Preserved CSV management-server omission and local-path enforcement from the existing health-report service.
- Added no public commands and exposed no scan, client action, repair, installation, restart, remediation, or compliance-certification operation.
- Added cumulative and Pester 3.4.0-compatible static coverage; live and remote health collection remains operational validation.

## 0.13.0 - 2026-12-08

- Added Blocks 69 through 72.
- Expanded the existing Endpoint GUI workspace across core, operational, network, device, and event inventory.
- Added one-target operating-system, hardware, network-adapter, session, pending-restart, software, process, service, connection, printer, print-job, BitLocker, logon-event, and Windows Update event views.
- Added comma-separated filters, bounded event/network/display limits, and bounded event lookback validation.
- Kept process owner and command-line collection opt-in and preserved existing omission of BitLocker recovery material and reverse-DNS behavior.
- Normalized successful target-result Data and common inventory collections into table, JSON, history, and export rows.
- Preserved failed target results as explicit failure rows and surfaced nested truncation notices.
- Added no public commands and exposed no endpoint mutation, update scan, remediation, or restart operation.
- Added cumulative and Pester 3.4.0-compatible static/synthetic coverage; live remote inventory remains operational validation.

## 0.12.0 - 2026-12-08

- Added Blocks 65 through 68.
- Added bounded GUI organizational-unit discovery.
- Added disabled and stale user/computer reports with explicit replicated lastLogonTimestamp limitations.
- Added administrative-account and organizational-mailbox discovery in the GUI workspace.
- Added configured request-type loading and confirmed local JSON DRA handoff creation.
- Preserved `SubmissionState = NotSubmitted` in GUI status and session history.
- Added JSON named-value parsing while retaining existing sensitive-name, credential, nesting, count, size, and local-path validation.
- Added no public commands and exposed no Active Directory mutation or DRA submission operation.
- Added synthetic cumulative and Pester 3.4.0 coverage without contacting a domain controller or DRA service.

## 0.11.0 - 2026-12-08

- Added Blocks 61 through 64.
- Added GUI result normalization for nested directory search, membership, member, and comparison response collections.
- Preserved truncation, incomplete-result, and provider warnings in GUI status and session history.
- Added bounded read-only user, computer, and group detail lookup in the Directory Tools workspace.
- Added user/computer group-membership lookup and group-member enumeration with explicit result limits.
- Added user/computer membership comparison while explicitly rejecting unsupported group comparison.
- Added synthetic cumulative and Pester 3.4.0 coverage without contacting a domain controller.
- Added no public commands and retained all Blocks 1 through 60 behavior and interfaces.

## 0.10.0 - 2026-12-08

- Added Blocks 57 through 60.
- Added endpoint and directory workspace navigation without changing the public command surface.
- Added bounded GUI searches for Active Directory users, computers, and groups using the effective configuration loaded at startup.
- Added table, JSON, and session-history result views.
- Added private local JSON and flattened CSV export services with network-path rejection.
- Expanded cumulative self-tests and optional Pester coverage for the new GUI behaviors.

## 0.9.1 - 2026-12-08

- Corrected the health Pester suite to derive its expected imported-module version from the module manifest instead of retaining the `0.8.4` literal.
- Preserved the cross-version module-import guard and Pester 3.4.0 compatibility.
- Retained all Blocks 1 through 56 capabilities, production behavior, and public command interfaces unchanged.

## 0.9.0 - 2026-12-08

- Added Blocks 53 through 56 as the first functional WPF application layer.
- Added explicit Windows, language-mode, assembly, and XAML availability validation.
- Added a dedicated STA GUI runspace so PowerShell 7 MTA callers can open WPF safely.
- Added one-target read-only computer-summary and consolidated-health actions.
- Kept management server names opt-in and exposed no restart, repair, installation, remediation, deletion, credential, or directory-change actions.
- Added launcher `-NoGuiShow` support and synthetic XAML, privacy-boundary, readiness, and export-surface tests.
- Retained all Blocks 1 through 52 capabilities and existing public command interfaces.

## 0.8.4 - 2026-12-08

- Replaced the four health-report `Should Throw` assertions with explicit try/catch exception capture compatible with the project's Pester 3.4.0 baseline.
- Executes each prohibited-path check inside the imported 0.8.4 module session state so the test cannot resolve a stale or shadowing command.
- Verifies both that each path is rejected and that the rejection identifies the local file-system-path requirement.
- Retained the production report exporter, report-path validator, all Blocks 1 through 52 capabilities, and public interfaces unchanged.

## 0.8.3 - 2026-12-08

- Corrected the Pester UNC-path regression fixture to use the same explicit PowerShell UNC literal already validated by the cumulative self-test.
- Added assertions that the test path begins with two backslash characters before invoking the public export command.
- Removed the generated-path variable from the throw assertion so Pester executes the exact UNC literal under test.
- Retained the production health-report path validator, all Blocks 1 through 52 capabilities, and public command interfaces unchanged.

## 0.8.2 - 2026-12-08

- Corrected the cumulative foundation self-test to derive the expected KNAT version from the module manifest instead of retaining 0.8.0.
- Removed previously loaded KNAT modules before cumulative and health-unit imports to prevent cross-version command resolution.
- Replaced string-prefix UNC checks with explicit leading-character validation for backslash and forward-slash network forms.
- Constructed the UNC regression path independently of source-code escaping and retained URI and provider-path coverage.
- Retained all Blocks 1 through 52 capabilities and public command interfaces.

## 0.8.1 - 2026-12-08

- Corrected health-report UNC-path rejection by replacing the ambiguous regular-expression prefix check with an explicit ordinal prefix check.
- Added post-normalization UNC validation and mapped-network-drive rejection before report file access.
- Added URI, provider-qualified path, and cumulative UNC regression coverage.
- Avoided the obsolete `NoTypeInformation` warning on PowerShell 6 and later while preserving Windows PowerShell 5.1 CSV behavior.
- Retained all Blocks 1 through 52 capabilities and public command interfaces.

## 0.8.0 - 2026-12-08

- Added Blocks 49 through 52 as read-only endpoint health assessment and local reporting services.
- Added Trellix or McAfee endpoint-security service and registry evidence with management-server names omitted by default.
- Added Windows and OEM baseline evidence, including the legacy Standard Desktop Configuration label stored in OEMInformation Model.
- Added consolidated six-component health assessments that preserve partial evidence and aggregate findings.
- Added local UTF-8 CSV and JSON report export; CSV omits management-server names and network output paths are rejected.
- Hardened empty service and fixed-disk query handling under strict mode.
- Added synthetic Pester 3.4.0 and cumulative self-test coverage.
- Retained all Blocks 1 through 48 capabilities and public command interfaces.

## 0.7.1 - 2026-12-08

- Corrects `New-KNATWindowsUpdateStatusData` so an empty hotfix collection returns a null latest-hotfix value instead of indexing an empty array under strict mode.
- Adds explicit regression assertions for the empty-hotfix result.
- Retains all Blocks 1 through 48 capabilities and public command interfaces.

## 0.7.0 - 2026-12-08

- Added Blocks 45 through 48 as read-only endpoint and management health services.
- Added endpoint health assessment using operating-system, fixed-disk, and pending-restart evidence.
- Added ConfigMgr client health using CcmExec service and selected client registry values without triggering client actions.
- Added Tanium client health with server names excluded unless explicitly requested.
- Added bounded Windows Update service, policy, hot-fix, and restart status without initiating a scan or claiming compliance.
- Added synthetic Pester 3.4.0 and cumulative self-test coverage.

## 0.6.2 - 2026-12-08

- Corrected account-report converter execution after Native LDAP searches.
- Removed `GetNewClosure()` from directory converters because its dynamic module session state could not resolve KNAT private conversion functions.
- Added explicit converter argument passing through `Invoke-KNATADSearch`.
- Applied the same correction to administrative-account discovery, which used the same closure pattern.
- Added static self-test and Pester regression coverage without changing public command interfaces.

## 0.6.1 - 2026-12-08

- Replaced Native LDAP `DirectorySearcher.FindAll()` calls with timeout-aware `LdapConnection.SendRequest()` operations.
- Applied one wall-clock client budget across LDAP bind and search request processing.
- Disabled referral chasing for configured-domain subtree searches.
- Preserved bounded result collection with one LDAP page of at most 501 records.
- Honored the configured domain-profile provider preference and defaulted automatic selection to Native LDAP before the unbounded Active Directory module fallback.
- Added static self-test and Pester regression coverage for the reported disabled-user search hang.

## 0.6.0 - 2026-12-08

- Added bounded organizational-unit discovery under configured domain profiles.
- Added disabled and stale user/computer reports with explicit lastLogonTimestamp approximation metadata.
- Added administrative-account discovery using configured suffix and personal-title indicators.
- Added organizational-mailbox discovery using the directory employeeType G indicator.
- Added local JSON DRA handoff artifacts that do not submit or execute directory changes.
- Rejected sensitive DRA parameter names, credentials, nested objects, network output paths, and oversized values.
- Added synthetic and local-artifact regression coverage for Blocks 41 through 44.

## 0.5.10 - 2026-12-08

- Escaped unescaped forward slashes when constructing exact native LDAP ADSI paths from distinguished names.
- Preserved already escaped slash sequences to avoid changing valid distinguished names.
- Cached the directory property collection after binding and added a clear failure if properties are unavailable.
- Made `DirectoryEntry` cleanup non-throwing so disposal cannot mask the original provider error.
- Added regression coverage for group names such as `58SOW/SC Mailbox`.

## 0.5.9 - 2026-12-07

- Replaced the rejected `primaryGroupToken` equality search with exact primary-group SID binding.
- Derived the primary group SID from the account `objectSid` and `primaryGroupID` values.
- Added Active Directory module and native ADSI SID-binding paths without alternate credentials.
- Preserved available direct membership results and emitted a warning if primary-group resolution fails.
- Added string, binary SID, and source-regression checks.

## 0.5.8 - 2026-12-07

- Replaced batched distinguished-name equality filters with exact group-object binds for direct membership resolution.
- Added `DOMAIN\username` normalization for user identity lookup.
- Preserved direct and primary results with explicit warnings when a combined transitive membership query fails.
- Added completeness and warning fields to membership and comparison responses.
- Added regression checks for the live-directory failures reported against 0.5.7.

## 0.5.7 - 2026-12-07

- Added bounded user, computer, and group detail records.
- Added direct, nested, and primary group-membership reporting.
- Added direct and transitive group-member enumeration.
- Added structured group-membership comparison.
- Added synthetic tests that perform no live directory query.

## 0.5.3 - 2026-12-07

- Corrected binary objectGUID preservation through directory attribute extraction.
- Added conversion support for direct byte arrays and flattened 16-byte sequences.
- Updated native LDAP row collection to retain binary property values as single objects.
- Added user, computer, and group GUID regression coverage.

## 0.5.2 - 2026-12-07

- Corrected boxed Nullable Boolean handling in user and computer enabled-state filters.
- Corrected boxed Nullable Boolean handling in group mail-enabled filters.
- Added true and false regression coverage for all three Boolean filter families.
- Preserved the read-only LDAP search behavior and public command interfaces.

## 0.5.1 - 2026-12-07

- Corrected user and computer filter criteria so zero or one matching input remains an array under strict mode.
- Corrected Active Directory search collection handling when a provider returns exactly one row.
- Added regression coverage for single-field and enabled/disabled-only directory filters.

## 0.5.0 - 2026-12-04

- Added Active Directory provider discovery without network contact.
- Added validated domain profiles and provider selection.
- Added safe LDAP escaping, bounded native LDAP paging, and AD module fallback.
- Added read-only user, computer, and group searches.
- Added synthetic directory tests that require no live domain access.

## 0.4.5 - 2026-12-04

- Corrected the live logon-event tests so Security-log authorization is treated as an environment capability rather than a universal prerequisite.
- Added explicit Authorization and AccessDenied classification for inventory access failures.
- Added robust case-insensitive event-data extraction and a separately testable logon-event transformation helper.
- Added synthetic logon-event regression coverage that runs without Security-log access.

## 0.4.4 - 2026-12-04

- Added bounded TCP and UDP network connection inventory.
- Added generic source-filtered Windows event-log inventory.
- Added structured logon/logoff audit event presets.
- Added Windows Update Client event presets.
- Added local no-change regression and Pester tests.

## 0.4.0 - 2026-12-04

- Added read-only process inventory with opt-in owner and command-line data.
- Added structured Windows service inventory.
- Added printer and print-job inventory with PrintManagement and CIM providers.
- Added BitLocker status inventory without recovery secrets or protector identifiers.
- Added cumulative local tests for Blocks 25 through 28.


## 0.3.6 - 2026-12-04

- Added network adapter and IP configuration inventory.
- Added Terminal Services session inventory with a bounded fallback.
- Added evidence-based pending-restart detection.
- Added registry-based installed-software inventory without Win32_Product.
- Added primary IP address to the quick computer summary.

## 0.3.2 - 2026-12-04

- Corrected the cumulative execution-runtime self-test to derive its expected version from the module manifest.
- Added a regression test preventing future stale hard-coded runtime-test versions.
- Preserved the validated 0.3.1 inventory implementation without functional changes.

## 0.3.1 - 2026-12-04

- Corrected the Win32_OperatingSystem property selection from the invalid RegisteredOrganization name to Organization.
- Preserved the public RegisteredOrganization output field by mapping it from Win32_OperatingSystem.Organization.
- Added operating-system inventory regression checks.

## 0.3.0 - 2026-12-04

- Added shared local and remote CIM inventory query services.
- Added operating-system inventory with build and uptime data.
- Added hardware, BIOS, processor, memory, and fixed-disk inventory.
- Added a quick computer summary that reuses one CIM context per target.
- Added local inventory regression tests; remote paths remain operational-test items.

## 0.2.5 - 2026-12-04

- Corrected atomic replacement of existing JSON files by supplying a real backup path to File.Replace.
- Added an atomic JSON replacement regression test.
- Corrected Pester 3.4.0 collection containment assertions.
- Replaced fragile Pester 3 module-scope throw assertions with explicit exception checks.
- Corrected array type testing so PowerShell pipeline enumeration does not alter the assertion.

## 0.2.4 - 2026-12-04

- Added bounded local runspace worker scheduling.
- Added cooperative cancellation requests and safe retry decisions.
- Added structured progress snapshots and history.
- Added per-target result persistence and retrieval.
- Added a combined no-dependency test entry point.
- Converted optional unit tests to Pester 3.4.0 assertion syntax.

## 0.2.0 - 2026-12-04

- Added identity and interactive-session context reporting.
- Added target normalization, validation, duplicate handling, and CSV import.
- Added bounded read-only DNS, ICMP, WSMan, and SMB capability probes.
- Added execution-plan batching and operation checkpoint storage.
- Added regression and optional Pester tests for Phase 2 foundations.


## 0.1.7 - 2026-12-03

- Added authoritative local operation records and a JSON Lines history index.
- Added Get-KNATOperation with identifier, function, status, and tail filtering.

## 0.1.6 - 2026-12-03

- Added Start-KNAT application initialization and lifecycle logging.
- Added command-line mode and a clearly identified future-GUI placeholder.

## 0.1.5 - 2026-12-03

- Added the stable KNAT launcher and exact manifest resolution.
- Added installed-version pointer and development-tree resolution paths.

## 0.1.4 - 2026-12-03

- Added structured JSON Lines application logging.
- Added sensitive-field filtering, temporary fallback, and Get-KNATLog.

## 0.1.3 - 2026-12-03

- Added operation, target-result, and normalized error-record factories.

## 0.1.2 - 2026-12-03

- Added shipped defaults, user overrides, validation, and last-valid fallback.

## 0.1.1 - 2026-12-03

- Added application, user-data, and operation-temporary path services.

## 0.1.0 - 2026-12-03

- Created the KNAT module foundation, version/runtime commands, and self-test.
