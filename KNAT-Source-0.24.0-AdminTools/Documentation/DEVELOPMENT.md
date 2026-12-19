## 0.24.0 Admin tools (in progress)

- `KNAT.psm1` loads every Private and Public file as one script block. Every source file must
  therefore only define functions (no `using` statements, no code at file level). A load error
  falls back to the per-file load, which names the file.
- `Source\KNAT\Tools` holds scripts that KNAT copies to a computer and runs there (the
  operator's `Remove-InactiveUserProfiles.ps1`). They are not loaded into the module.
- Tanium setup (0.24.0): the Tanium gates ship open and the operator saves the server address
  in the tab. `Set-KNATTaniumServerUrl` (in `Public\Configuration`, because Tanium files hold no
  `$script:` state) and `Set-KNATTaniumClientCertificateMode` (the CAC/PIV switch) are the only
  code that writes `knat.user.json`; each changes one key and refuses a file it cannot read or
  would make invalid. The token's expiry is a date in
  `tanium-api-token.expiry.json` beside the saved token (never the token); Tanium does not
  report a caller's own expiry, so the operator types it.
- Tanium search (0.24.0): `Find-KNATTaniumEndpoint` reuses the endpoint documents with one
  `EndpointFieldFilter` (`{path, op, value}`, or `{sensor: {name}, op, value}` for a sensor) and
  adds three `KnatEndpointSearchSensor` documents that read `sensorReadings` for the same
  sensor. `Get-KNATTaniumSensor` pages the `sensors` list with no server-side filter and falls
  back to `KnatSensorsMinimal` on a schema mismatch. The sensor filter, the `sensors` query, and
  its `category`, `harvested`, and `hidden` fields were written from the Gateway reference
  without a server to try them on: see section 15 of `TANIUM-GATEWAY.md`.
- Results display: `ConvertTo-KNATGuiFriendlyValue`, `ConvertTo-KNATGuiFriendlyLabel`, and
  `Get-KNATGuiKeyColumn`; only the display rows change, never the objects behind JSON and Export.
  The property sheet groups fields by property name in `Get-KNATGuiDetailGroup` (first matching
  pattern wins; add a name there when a new result puts a field in the wrong card) and lays the
  groups out in columns with `Split-KNATGuiDetailGroup`.
- New remoting seam `Private\Endpoint\Invoke-KNATRemoteSessionOperation.ps1`: the only code
  that opens a PowerShell session for the 0.24.0 commands. Add an operation there as a fixed
  script block and list it in its `ValidateSet`; the static tests in
  `EndpointAction.Tests.ps1` name every caller and every process starter.
- New process starters: `Invoke-KNATGpResult` (gpresult.exe) and `Invoke-KNATLocalScript`
  (a script on this PC). `Start-KNATConsoleProcess` now also starts the Remote tools.
- `Invoke-KNATCimReadMethod` is the read-only CIM method helper (BitLocker recovery password).
- Recovery passwords must never reach `Invoke-KNATInventoryOperation` (it stores results in
  Operations) or a log event.
- The AD domain picker reads `Get-KNATADDomainChoice`; every AD call in the GUI passes the
  selected `-DomainProfile`.

## 0.23.1 Field fixes

- PowerShell remoting for an endpoint action goes through `Invoke-KNATEndpointRemoteCommand` only
  (a static test allows `Invoke-Command` in that file and nowhere else). Add an operation there
  with a fixed script block and validated arguments; never build a script block from text.
- Run the Pester suite once from a normal token as well as elevated: on this PC
  `runas /trustlevel:0x20000 "powershell.exe -NoProfile -File <script>"` starts a process without
  the admin rights, which is how the token-save fault was reproduced. Tests that need admin rights
  (BitLocker) must accept a clean refusal without them.

## 0.23.0 Endpoint workspace (window)

`Documentation\UI-DESIGN-GUIDE.md` describes the window. Rules for changing its controller
(`Private\UI\Show-KNATMainWindowCore.ps1`); the commands it calls are in the next section:

- The controller holds no state-changing cmdlet. A fix button calls `$runEndpointFix`, is listed
  in `$adminOnlyControls` and `$actionButtons`, and never appears in the command list
  (`$paletteActions`) or the Enter-key map (`$enterActions`).
- Whether a fix asks first comes from `Disruptive` in `Get-KNATEndpointActionDefinition`; the
  window has no list of its own. It reads who is signed in, asks when it must
  (`$continueEndpointFix`), and then calls `Invoke-KNATEndpointAction -Force`.
- The window greys out admin-only controls from `Get-KNATIdentityContext`, but the commands are
  the control: `Invoke-KNATEndpointAction` checks the identity again in the worker runspace.
- A value that may be one object or several is wrapped in `@()` before `.Count` is read: under
  strict mode a single PSCustomObject has no Count.
- Status words have one tone everywhere. A new word goes into `$statusToneWords`, the
  `StatusCell` triggers and the `ResultGroupItem` triggers together; a test compares the three.

## 0.23.0 Endpoint overview and quick fixes

`Documentation\ENDPOINT-ACTIONS.md` is the design of record. Rules for changing the endpoint code
(`Public\Endpoint`, `Private\Endpoint`, and the gate in `Private\Identity`):

- Every CIM call that changes an endpoint goes through `Invoke-KNATEndpointCimMethod`
  (Private\Endpoint), the only function that calls `Invoke-CimMethod` for an action. Unit tests
  mock it. A static test lists every file that calls `Invoke-CimMethod` and fails when another
  one appears; the earlier callers only read (registry, process owner, BitLocker status, the
  ConfigMgr restart flag).
- The endpoint code uses no `Invoke-Command`, `Restart-Computer`, `Stop-Computer`, `Stop-Process`,
  `Restart-Service`, `Stop-Service`, or `Start-Service`, and opens no CIM session of its own: the
  transport is `New-KNATCimQueryContext`, as for inventory. A static test enforces this.
- `Start-KNATConsoleProcess` is the only `Start-Process` caller in the endpoint code, and
  `Request-KNATEndpointActionConfirmation` the only `ShouldContinue` caller. Tests mock both.
- `Invoke-KNATEndpointAction` and `Start-KNATRemoteConsole` call `Assert-KNATAdministrativeSession`
  first, before any network activity or record. Tests pass the gate by mocking
  `Get-KNATIdentityContext`; never weaken the gate. `Get-KNATProcessIdentity` is the one place
  that reads the process account and elevation, so identity tests mock it.
- `-WhatIf` must stay free of network activity: nothing that contacts the endpoint, the
  signed-in check included, may run before `ShouldProcess`.
- Tests never restart, shut down, or sign out anything, never stop a process or a service, and
  never open a window, on any computer. The only real calls are read-only queries of the local
  computer.
- `Win32_Process.Create` command lines are constants plus a validated number. A name that
  reaches a WQL filter goes through `ConvertTo-KNATWqlStringLiteral`.
- `Invoke-KNATEndpointAction` runs in the calling runspace and writes its own operation record
  (as `Invoke-KNATDRAGroupMove` does), not through `Invoke-KNATExecutionPlan`: a state change
  must not be cut off by a worker timeout or retried. `Get-KNATEndpointOverview` uses the
  inventory worker.
- With Pester 3.4.0 under PowerShell 7, a bare `Should Throw` (no message) reports "not thrown"
  for an error that was thrown. Give `Should Throw` a message, or catch the error and assert on
  its `FullyQualifiedErrorId`.

Private contract additions: the session collector (`Get-KNATSessionInventoryTarget`) gives up
on the Terminal Services API call after `TimeoutSeconds` and no longer falls back to `quser.exe`
after such a timeout; `KNAT.SessionRecord` gained `LogonTime` and `IdleTime` (`$null` in
`quser.exe` fallback rows); `Get-KNATIdentityContext` reads the process identity through
`Get-KNATProcessIdentity`.

## 0.22.0 Tanium Gateway

`Documentation\TANIUM-GATEWAY.md` is the design of record. Rules for changing the Tanium code:

- Every Tanium request goes through `Invoke-KNATTaniumHttpRequest` (Private\Tanium), the only
  function that calls `Invoke-WebRequest`. Unit tests mock it; a static test fails if another
  function calls `Invoke-WebRequest` or `Invoke-RestMethod`.
- Queries are named constants in `Get-KNATTaniumQueryText`, checked by
  `Assert-KNATTaniumQueryText`: `query Knat...` only, never `mutation` or `subscription`.
  Values travel only as GraphQL variables. Alias any introspection field (`schemaType: __type`):
  Windows PowerShell 5.1's `ConvertFrom-Json` reads a `__type` key as a .NET type hint and fails.
- The token crosses function boundaries only as a SecureString. No function, public or private,
  may have a `[string]` parameter whose name contains `token` or `session` (a static test
  enforces this), because PowerShell module logging records string parameter values. The plain
  text exists only inside the headers dictionary built in the seam.
- Read settings through `Get-KNATTaniumApiSettings`, which uses dictionary indexers: under strict
  mode, dot access to a missing key of the effective configuration throws. Gates open only for
  the Boolean `true`.
- Parse responses with `Get-KNATTaniumJsonValue` (no direct property access on parsed JSON), and
  read `errors` before `data`.
- Requests are sequential. Never add parallel requests: Tanium answers concurrent load with 503.

## 0.21.1 review hotfix

GUI worker and completion:

- One long-lived worker runspace runs every action, each on its own STA thread (`PSThreadOptions` `UseNewThread`). The thread ends with its action, so a busy worker released with `BeginStop` and `CloseAsync` (the window closed mid-action, or the five-second cancel abandonment) leaves no thread that keeps PowerShell 7 running. Do not switch back to `ReuseThread`. The first action imports the KNAT module, and the worker keeps the import for later actions.
- If the worker cannot import the module, the action fails with "The KNAT module could not be imported in the GUI worker. <reason>".
- `$completeAction` marks the run finished before it renders the outcome. Showing the outcome and running `OnComplete` have separate `try`/`catch` guards ("finished, but the window could not show the result" and "could not apply the result"), so `OnComplete` runs exactly once even when showing the result fails, and always before `$setBusy $false`, which runs in `finally`. A failure in either step is reported in the status bar and never ends the window session. Keep them separate: the DRA Execute `OnComplete` records the submitted operation. An error that escapes a WPF event handler ends `ShowDialog` and the whole session, so keep every handler guarded.
- Outcomes built outside the worker (it could not start, it failed, or its result could not be read) carry no `Results`; a single `KNAT.GuiWorker` failure row is shown for them.

Keyboard:

- Esc closes an open overlay in the window `PreviewKeyDown` (tunneling) handler. Esc-to-cancel is a bubbling window `KeyDown` handler that acts only when the running action can be cancelled. An open drop-down therefore closes before a run is cancelled, and during a run that cannot be cancelled Esc is left to other controls.

DRA group-move workspace:

- A plan is bound to the path text it was imported from (`$draPlanMatchesPath` compares the trimmed path box with `DRAGroupMovePlanPathText`). After a path change, Validate, Preview, and Execute stay disabled until Import is selected again, and an import whose path changed while it ran is discarded.
- A validation that finishes after a path, ticket, or reason edit is stored but marked dirty, as before. Both validations start from the imported plan, never from an earlier validation, and the GUI Ticket and Reason apply to every row.
- The group-move buttons are disabled while any action runs. Import and Browse refuse while busy without clearing the plan or operation ID.

Files and logging:

- `Write-KNATJsonLine` no longer uses the `Local\KNAT.ApplicationLog` named mutex, which failed with Access Denied across accounts and elevation levels. Writers serialize through the file share mode (`FileMode.OpenOrCreate`, `FileAccess.ReadWrite`, `FileShare.Read`). The writer reads the last byte first and ends a cut-short final line with a line break before it appends the new record, so it needs read as well as write access; do not switch it to `FileMode.Append`, which cannot read or seek back. Writers retry a sharing violation for a bounded time: 30 seconds by default (`-TimeoutMilliseconds`, 0 to 300000), or 5 seconds for application log events that can fall back to the temporary log. Readers must open with `FileShare.ReadWrite` and `FileShare.Delete` so they never block a writer (`Read-KNATSharedTextFile`, `Read-KNATJsonLinesFile`, `Get-KNATLog`).
- `Write-KNATJsonFile` retries a short sharing violation during `File.Replace` or `File.Move`, and restores the original file if `File.Replace` failed after renaming it to the backup name.
- File helpers resolve every path once with `Resolve-KNATFileSystemPath`, against the PowerShell location, because PowerShell and .NET resolve relative paths against different directories. Paths outside the file system are rejected.
- Log events and persisted results store dates as ISO 8601 text with an offset in both PowerShell editions (Windows PowerShell 5.1 used to write `\/Date(ms)\/` and lose the offset). `Get-KNATLog` still reads older 5.1 lines and returns every `Timestamp` as local time. It skips damaged lines (for example an interrupted write) with one warning that gives the count and the first line number, and it never leaves the log file locked.
- A failure after the GUI window opened is logged as `FunctionFailed` (function `Show-KNATMainWindow`, "The KNAT GUI session failed.") instead of `ApplicationStartupFailed`. `ApplicationClosed` after any failure has `Status` and `ModeState` `Failed`; its `GuiActionCount` is null when the GUI session failed (unknown) and 0 when the GUI never started.

Sensitive names (`Test-KNATSensitiveLogName`, used for log, support-bundle, and DRA parameter redaction or rejection):

- A field name is sensitive when, after removing characters other than letters and digits, it contains `password`, `passphrase`, `smartcardpin`, `pincode`, `token`, `secret`, `credential`, `recoverykey`, `recoverypassword`, `privatekey`, `apikey`, `accesskey`, `authorization`, or `cookie`, in any case and anywhere in the name.
- `pin` matches only as its own word (`PIN`, `UserPin`, `pin_code`, also `pins`) or at the end of the name. Names that merely contain the letters p-i-n, such as `DesktopInteract`, `mappingMode`, or `Ping`, are no longer redacted or rejected.

GUI export and notices:

- CSV text cells go through `ConvertTo-KNATCsvSafeValue`: text that starts with `=`, `+`, `-`, `@`, a tab, a carriage return, or a line feed gets a leading apostrophe. Numbers, text that is only a signed number (such as `-` or `-1`), and the JSON export are unchanged. `Export-KNATHealthReport` CSV output uses the same helper.
- CSV nested values are JSON. A collection is always an array: one item gives `["x"]` and no items gives `[]`. Version, URI, and IP address values are written as text.
- A target result with `Status` `SucceededWithWarnings` produces the GUI notice "The collector reported warnings for <target>; the results may be incomplete."

Health:

- A consolidated assessment gives each component an equal share of the remaining budget: `TimeoutSeconds` less a reserve of 20 percent (at least 1 second and at most 30 seconds), divided among the components still to run. A stalled component is then recorded as unavailable instead of the worker deadline discarding all evidence. The share becomes the component collector's CIM time budget (`New-KNATCimQueryContext -TimeoutSeconds`). Remote sessions also use it as `New-CimSession -OperationTimeoutSec`, and every query or registry call made through the context, local or remote, passes the remaining budget as `-OperationTimeoutSec`. The BitLocker `Invoke-CimMethod` calls are not bounded by it yet.

Private contract additions (no public command or parameter changed):

- `Read-KNATJsonFile -RequireObject` (configuration files must hold one JSON object); `Write-KNATJsonLine -TimeoutMilliseconds`; `Test-KNATConfigurationData` returns a `Warnings` string array; `Test-KNATConfiguration` also writes those warnings with `Write-Warning`, and its result shape is unchanged.
- New private files: `Private\Paths\Resolve-KNATFileSystemPath.ps1`, `Private\Configuration\ConvertTo-KNATSafeJsonErrorDetail.ps1` (keeps the Windows PowerShell 5.1 parser reason and position without the file content), `Private\Configuration\Read-KNATSharedTextFile.ps1`, `Private\Operations\Read-KNATJsonLinesFile.ps1`, `Private\Results\ConvertTo-KNATCsvSafeValue.ps1`, `Private\Targets\Get-KNATCsvRecordLineNumber.ps1`, `Private\UI\Get-KNATGuiConfigurationNotice.ps1`, `Private\UI\ConvertTo-KNATGuiJsonValue.ps1` (copies a record with every date as ISO 8601 text for the GUI JSON export), `Private\Inventory\Get-KNATCimOperationTimeout.ps1`, and `Private\Inventory\ConvertTo-KNATCimTimeoutException.ps1`.
- `Resolve-KNATADGroupDistinguishedNames` returns `[pscustomobject]@{ Records = <group results>; Failures = <@{ DistinguishedName; Message }> }` and no longer throws when an explicit provider fails for one DN. Its only caller is `Get-KNATADGroupMembershipInternal`. `Invoke-KNATADSearch` throws "Native LDAP search returned an object that is not a directory row." if the native provider ever emits something other than a dictionary.
- `Get-KNATEventInventoryTarget -FilterXPath` (optional; used instead of the hashtable filter, for example by the logon preset's `-InteractiveOnly`) and `ConvertFrom-KNATEventXmlData -ErrorList` (optional `List[string]`).
- `-ServiceQuerySucceeded` on `New-KNATConfigMgrClientHealthData`, `New-KNATTaniumClientHealthData`, and `New-KNATEndpointSecurityHealthData`; `-TotalHotFixCount` and `-MaximumHotFixes` on `New-KNATWindowsUpdateStatusData`. All are appended last and default to the old behavior.
- A GUI action body can set `$ActionPayload.Warnings` to an array of strings. `Invoke-KNATGuiActionWork` adds them, without blanks or duplicates, to the outcome notice after the result-derived notices and before the display-limit notice. They are not added as result rows. The DRA group-move refresh uses this for the reader warning about an incomplete final line.
- Every CIM call made through one `New-KNATCimQueryContext` shares one time budget equal to the collector's `TimeoutSeconds`, counted from the context's creation. Each call passes the remaining time, rounded up to whole seconds, as `-OperationTimeoutSec` (`Get-KNATCimOperationTimeout`). Once the budget is used up, further calls fail with a timeout, and WMI `WBEM_S_TIMEDOUT` (HRESULT 0x40004) is converted to a timeout. The BitLocker `Invoke-CimMethod` calls do not use the budget yet.
- The GUI DRA gates are computed once as `$draEnabled`, `$draGroupMoveEnabled`, and `$draInstallPromptAllowed` with `($value -is [bool] -and $value)`. Do not reintroduce `[bool]` casts of DRA configuration values: `[bool]'false'` is `$true`.
- `Invoke-KNATExecutionPlan -CheckpointInterval` (default 25): the checkpoint is rewritten every 25 completed targets and when the run ends, and a failed checkpoint or progress write warns once instead of stopping the run.

Tests:

- Unit tests must not read or write the operator's `Documents\KNAT` folder. Pass `$TestDrive` configuration and log paths, or use `Mock -ModuleName KNAT Get-KNATDataRoot { $TestDrive }`.
- With Pester 3.4.0, a mock declared inside an `It` belongs to the enclosing `Context` and leaks into the later `It` blocks of that `Context`. Give each mocked test its own `Context`.
- `Tests\Unit\Directory.Tests.ps1` builds genuine `System.DirectoryServices.Protocols` results offline: the internal constructors of `SearchResultAttributeCollection`, `SearchResultEntry`, and `SearchResponse` are invoked through reflection, with the `isSearchResult` (.NET Framework) or `_isSearchResult` (.NET) field set. Pass `.PSObject.BaseObject` in reflection argument arrays. `LdapConnection` is replaced with `Mock -ModuleName KNAT New-Object` and a `TypeName` parameter filter. PowerShell swallows exceptions thrown in `ScriptProperty` getters, so a fake must fail from a method or from the mock itself.
- Static checks of `Show-KNATMainWindowCore.ps1` in `Gui.Tests.ps1` guard real behavior. If a later edit breaks one, report it rather than weakening the check.

## Version 0.21.0 GUI look and UI rules

- Read `Documentation\UI-DESIGN-GUIDE.md` before changing `MainWindow.xaml` or the UI parts of `Show-KNATMainWindowCore.ps1`. It lists the theme tokens, component states, the High Contrast map, the motion and scaling rules, the controller's UI helpers, and how to verify a change.
- Colors, radii, fonts, and icons are resources at the top of `MainWindow.xaml`. Controls read colors with `{DynamicResource ...}` so the High Contrast block in `Show-KNATMainWindowCore` can swap them at launch. A new brush key must also be added to that block's map, or it keeps its dark color in a contrast theme.
- UI helpers (`$showToast`, `$openPalette`, `$openShortcutSheet`, `$fillRecentMenu`, `$copyToClipboard`, and the others listed in the guide) only read and change WPF state. The command list starts an action only by raising an enabled button's Click event, and it lists only the read-only buttons named in `$paletteActions`.
- WPF rules learned in this release: a storyboard cannot animate a transform written inside a `ControlTemplate`, so animated transforms come from a Style setter; values stored in a resource dictionary from PowerShell must be created with `[Type]::new()` (a `New-Object` value arrives wrapped and `DynamicResource` readers fail); a `CornerRadius` larger than half a control's height draws an ellipse, so pills use exactly half their height; and a `TextBox` template must not bind the `PART_ContentHost` margin to `Padding`, because WPF already applies it.

## Version 0.20.0 GUI threading and layout

- The window still runs in its own STA runspace. Actions run in a second, long-lived runspace created on first use by `New-KNATGuiActionWorker`; it imports `KNAT.psd1` once (about 0.7 seconds) and is closed when the window closes. Since 0.21.1 each action runs on its own STA thread (`PSThreadOptions` `UseNewThread`) that ends with the action, so a busy worker released with `BeginStop` and `CloseAsync` leaves no thread that keeps PowerShell 7 running; the module import is kept in the worker for later actions.
- Every handler follows three phases. **Prepare** runs on the UI thread, reads controls, and validates; it calls `$failInput <control> <message>` to mark a field and stop. **Work** runs in the worker. **OnComplete** (optional, `param($Outcome, $Context)`) runs on the UI thread before the controls are re-enabled.
- Work is sent as script text and re-created in the worker inside module scope, so it can call private helpers but cannot see variables from the window. Pass everything it needs with `-Variables` (copied by value). Never touch WPF objects, `$controls`, or `$state` from work code. `$ActionPayload` is a hashtable the work can fill for OnComplete.
- `Invoke-KNATGuiActionWork` normalizes results with `ConvertTo-KNATGuiResultCollection`, applies notices and the display limit, builds display rows and JSON, and returns a `KNAT.GuiActionOutcome`. Failures become an error row instead of an exception.
- A 150 ms `DispatcherTimer` polls for completion. Cancel calls `BeginStop`; if the action has not stopped five seconds later, the worker is abandoned (`CloseAsync`) and a new one is created for the next action. Cancellation stops PowerShell pipelines only; a blocked network call may finish in the background, and its result is discarded.
- Use `-NotCancellable` for anything that writes a file or submits work. Cancel and Esc are hidden for those actions and closing the window is refused until they finish.
- Only one action runs at a time. All action buttons, Export Results, and Clear Results are disabled while one runs.
- DRA group-move validation passes `-Context @{ Generation = ... }`. Changing the CSV path, ticket, or reason increments `DRAGroupMoveInputGeneration`, and an outcome from an older generation is stored but marked dirty, so preview and execution stay disabled until validation runs again. Since 0.21.1 the plan is also bound to the path it was imported from (see the 0.21.1 section).
- The Table view binds to `ConvertTo-KNATGuiDisplayRow` output; `$state.LastResults` keeps the original objects for JSON and export.
- Tab content sits in a `ScrollViewer` whose child is bound to `ViewportWidth` with `MinWidth="700"`. Keep that pattern for new tabs so wide windows stretch and narrow windows scroll.
- `Tests\Unit\GuiResponsiveWorkspace.Tests.ps1` covers the display rows, the work envelope, a real worker (start, busy rejection, cancel within five seconds, reuse), markup, and controller guards. A real-window harness that drives the actual controls is kept outside the package (`dev-tools\gui-harness.ps1` in the development workspace).

## Version 0.19.0 GUI operation-history boundaries

- The Operations tab is read-only. It has no delete, purge, retention, stop, or cancellation control, and `Show-KNATMainWindowCore` does not reference `Stop-KNATOperation`.
- All operation data is read through `Get-KNATOperation`, `Get-KNATOperationProgress`, and `Get-KNATOperationResult`. The GUI helpers do not parse operation JSON themselves.
- The optional folder is resolved by `Resolve-KNATGuiOperationRoot`. Blank uses `Get-KNATOperationRoot` without creating it. A supplied folder must be an absolute path on a local drive that already exists; network, mapped-network, URI, provider-qualified, wildcard, relative, and drive-relative paths are rejected.
- Row limits are 1 through 1000 (default 100). Each reader asks for one extra row so the GUI can report truncation without reading more than the limit plus one. The underlying public readers still read each file in full, as they do from the command line.
- Selecting a row only fills in the operation ID. Every read starts from an explicit button.
- When the bulk list fails because one record is damaged, `Get-KNATGuiOperationList` reads each GUID-named folder through `Get-KNATOperation -OperationId` and returns an `Unreadable` row with the error for each folder it cannot read. Folders whose names are not operation IDs are reported, not read.
- Detail scans at most the latest 1000 unsuccessful target results (`-FailedTargetScanLimit`) and keeps the latest 10 rows that are failures (`-MaximumFailedTargets`). A row is a failure when it has an error record or its status names a failure, timeout, error, or unknown outcome (`Failed`, `TimedOut`, `VerificationFailed`, `SubmissionFailedOrUnknown`); `Cancelled`, `Skipped*`, `Declined`, and `WhatIf` rows without an error are not. The reader is asked for one extra row so the scan notice appears only when older unsuccessful rows exist. `FailedTargetTotal`, `FailedTargetSampleCount`, and the flat `FailedTargetSummary` sit next to the nested `FailedTargets` array, which the shared Table view cannot show. Truncation is reported against the larger of the error rows found and `FailedCount + TimedOutCount`.
- Stored error fields are read through `ConvertTo-KNATGuiTargetError`, which returns `$null` for a missing `Category`, `Code`, or `Summary` instead of failing under strict mode.
- Mapped-network detection goes through the private `Get-KNATGuiDriveType` helper so tests can simulate a network drive.
- Target-result rows rename `Data` to `ResultData` so the shared result normalizer does not expand collected inventory into many rows.
- Helper wrappers return `Items`, `Warnings`, and `Truncated` so the existing `ConvertTo-KNATGuiResultCollection` and `Get-KNATGuiResultNotice` handle display and notices without new view code.
- No public command, configuration key, or schema changed. DRA defaults are unchanged.

## Version 0.18.0 GUI DRA group-move boundaries

The GUI is a guarded adapter over the 0.17.0 public command workflow; it does not call `Move-DRAGroup` directly. The shipped DRA tab is disabled because `DRA.enabled` is false, while mutation also requires the independent `DRA.allowGroupMove` gate. Import and offline validation are local. Online validation is read-only. Actual execution requires a current online-ready plan, exact plan-specific typed confirmation, a final warning, and `Invoke-KNATDRAGroupMove -Confirm:$false` after the GUI has captured confirmation.

The GUI prevents repeat execution of the same in-memory plan, exposes `-WhatIf`, and refreshes only local KNAT operation records. It does not retry, parallelize, roll back, ignore certificate errors, accept alternate credentials, or bypass DRA powers. Runtime WPF and vendor integration still require authorized Windows testing.

## Version 0.17.0 DRA group-move boundaries

- Shipped `DRA.enabled`, `DRA.allowInstallPrompt`, and `DRA.allowGroupMove` remain false.
- Plan import and offline validation perform no DRA or Active Directory activity.
- Online validation is read-only and checks source groups, target OUs, and command metadata.
- Live moves require a separately enabled gate, online validation, and high-impact ShouldProcess approval.
- State-changing operations are sequential and never automatically retried.
- Verification polling may repeat read-only `Get-DRAGroup` queries but never resubmits a move.
- KNAT never supplies `IgnoreCertificateErrors` and does not implement automatic rollback.

# KNAT Development Notes

## Version 0.16.0 diagnostics and support boundaries

- Shipped `DRA.enabled` and `DRA.allowInstallPrompt` defaults are false. The WPF DRA tab is visible as parked but disabled, and startup skips DRA provider discovery.
- DRA source and public commands are retained for later controlled reactivation; this release adds no DRA capability.
- `Get-KNATDiagnosticSnapshot` performs local inspection only and records that no network, remote, or DRA discovery activity occurred.
- Module-integrity checks are bounded by the manifest FileList and reject paths outside the module root.
- `Export-KNATSupportBundle` accepts local ZIP destinations only. UNC, URI, provider-qualified, wildcard, and mapped-network paths are rejected.
- Effective configuration and bounded local application logs are opt-in. Existing sensitive-name protection is applied before those records are serialized.
- Support bundles require organizational handling and release review before external sharing.

## Version 0.15.0 DRA PowerShell integration boundaries

- DRA integration is optional and discovered by exported read-only `Get-DRA*` commands rather than a hard-coded vendor module name.
- `Get-KNATDRAProvider` performs local discovery; `-Import` may use Windows PowerShell compatibility when the runtime provides it.
- `Get-KNATDRAObject` supports user, computer, group, and organizational-unit reads and never passes `IgnoreCertificateErrors`, alternate credentials, or mutation commands.
- The GUI asks before opening a file selector for local authorized MSI or EXE media. It does not download software or perform an unattended installation.
- Installer paths must be absolute local paths; UNC paths, mapped network drives, and unsupported extensions are rejected.
- DRA powers and vendor-side policy remain authoritative. Automated tests use synthetic `Get-DRAUser` behavior and do not contact DRA.
- The existing JSON handoff remains local and explicitly `NotSubmitted`.

## Version 0.14.0 GUI health-assessment and reporting boundaries

Blocks 73 through 76 expose the existing read-only health providers and local report
service through a dedicated private WPF workspace.

- Each assessment accepts one operator-selected target and uses the current Windows identity.
- Endpoint and consolidated disk thresholds require a critical percentage lower than the warning percentage.
- Windows Update and consolidated recent-hot-fix evidence is bounded from 1 through 100 records.
- Tanium and endpoint-security management server names remain omitted unless explicitly selected.
- Health report creation requires a successful assessment in the current GUI session and an explicit local path.
- CSV reporting omits management-server names. JSON retains nested evidence subject to the selected opt-in values.
- Existing report-path enforcement rejects network, URI, provider-qualified, wildcard, and mapped-network paths.
- No health action initiates a scan, policy cycle, client action, repair, installation, restart, remediation, or compliance determination.
- Automated tests use XAML/source assertions and existing synthetic health/report coverage; live remote collection remains operational validation.

## Version 0.12.0 GUI directory-report and DRA boundaries

Blocks 65 through 68 continue the private WPF layer by exposing existing bounded
organizational-unit, account-report, administrative-account, organizational-mailbox,
and local DRA handoff commands.

- Every directory report uses the effective startup configuration and a result limit from 25 through 500.
- Stale reports use replicated `lastLogonTimestamp`; the interface does not describe the value as authoritative last-logon data.
- The GUI DRA request-type list comes from effective `DRA.requestTypes` configuration.
- DRA parameters must be one JSON object and pass the existing sensitive-name, credential, nesting, count, type, and size checks.
- A Yes/No confirmation precedes local handoff creation.
- Created artifacts retain `SubmissionState = NotSubmitted`, and that state is surfaced in status and session history.
- The GUI does not connect to DRA, submit requests, use alternate credentials, or modify Active Directory.
- DRA output remains restricted to an absolute local drive path by `New-KNATDRARequest`.
- Automated tests use synthetic records and parser inputs; they contact neither a domain controller nor a DRA service.

## Version 0.11.0 GUI directory-tool boundaries

Blocks 61 through 64 continue the private WPF layer. Nested directory response objects
are expanded only for presentation so the table, JSON view, history count, and export
operate on individual records. Standalone detail records remain intact, and response-level
truncation, completeness, and provider warnings remain visible in status and history.

- Detail lookup uses only `Get-KNATADUserDetail`, `Get-KNATADComputerDetail`, or `Get-KNATADGroupDetail`.
- Membership lookup uses only `Get-KNATADGroupMembership` or `Get-KNATADGroupMember`.
- Membership comparison uses only `Compare-KNATADGroupMembership` and is limited to users or computers.
- Result limits remain operator-selected and bounded from 25 through 500.
- The effective configuration loaded at application startup is passed to every directory action.
- No Active Directory create, set, enable, disable, add-member, remove-member, delete, credential, or alternate-identity operation is exposed.
- Automated tests use synthetic response containers and do not contact a domain controller.

## 0.9.x validation batch (historical)

Version 0.9.1 is a corrective release for the health Pester suite's imported-module
version guard. The suite now derives the expected version from the module manifest
instead of retaining the prior 0.8.4 literal. Production behavior is unchanged.

Version 0.9.0 begins Implementation Phase 7 with Blocks 53 through 56. It adds
explicit GUI availability validation, a declarative WPF main window, an STA-hosted
window controller compatible with Windows PowerShell 5.1 and PowerShell 7 callers,
and launcher integration. The first interface exposes only the existing read-only
computer-summary and consolidated-health commands for one operator-selected target.

## Boundaries

- Module import performs no remote activity and writes no logs by itself.
- The stable launcher imports the exact resolved KNAT manifest.
- Start-KNAT writes lifecycle events only when explicitly invoked.
- Auto mode currently selects the command-line foundation.
- GUI mode validates and loads the WPF shell only when explicitly selected.
- Operation history is local and uses one authoritative operation.json per operation.
- history.jsonl is an index and can be rebuilt later from operation directories.
- No credentials, alternate authentication, execution-policy changes, or unblocking are used.

## Compatibility

The source targets Windows PowerShell 5.1 and PowerShell 7. Source files use ASCII
characters and CRLF line endings. The isolated build environment cannot execute
PowerShell, so the included self-test must be run on an authorized Windows workstation.


## Phase 2 foundation batch

Blocks 9 through 12 add identity context integrated into application startup, target ingestion, operation-specific
capability probes, execution planning, and checkpoint persistence. The identity
provider permits direct elevated sessions only when the configured administrative
account suffix matches. Verified association cannot be disabled through user configuration, but does not infer the
relationship between a standard user and an alternate adw account. ProbeLevel None
performs validation only. Full and Required probes are read-only but may contact DNS,
ICMP, WSMan, or the administrative SMB share when explicitly requested.

The execution-plan block creates deterministic bounded batches but does not yet run
arbitrary work in parallel. A later execution-engine block will add worker scheduling,
cancellation, retries, and progress events against the plan contract.


## Blocks 13-16 execution runtime

The internal executor uses a bounded local runspace pool and accepts worker scripts
only from KNAT provider code. Public commands do not expose arbitrary scriptblock
execution. Cancellation is cooperative: it stops new scheduling, while work already
submitted is allowed to finish unless a later provider defines a safe stop method.

Retry decisions require an explicit retryable signal. Submitted state-changing work
is never automatically retried. Progress and per-target results are stored beneath
the authoritative operation directory. Sensitive result property names are redacted
before JSON Lines persistence. Since 0.21.1 a name is sensitive when it contains one of
the terms listed in the 0.21.1 section (password, token, secret, cookie, and others), or
when `pin` is its own word or ends the name; names such as `DesktopInteract` or `Ping` are
no longer redacted.

Optional unit tests now target the installed Pester 3.4.0 assertion syntax. The
no-dependency self-tests remain the primary compatibility checks.


## 0.2.5 corrective release

`Write-KNATJsonFile` now supplies a same-directory backup path to
`System.IO.File.Replace` when replacing an existing file. This preserves the
atomic replacement model and avoids the empty-path failure observed under the
operational PowerShell 7 runtime. Optional tests are written for the installed
Pester 3.4.0 assertion behavior.

## 0.3.0 core inventory batch

Blocks 17 through 20 add a read-only CIM provider, operating-system and hardware
inventory, and a quick summary. The local self-test uses only the current workstation.
Remote inventory uses CIM over WSMan with the current token and no credential prompt.


## 0.3.1 operating-system inventory correction

The Win32_OperatingSystem CIM class exposes the registered company value as `Organization`. KNAT maps that valid source property into the public `RegisteredOrganization` field. Requesting `RegisteredOrganization` directly from Get-CimInstance caused the entire mandatory operating-system query to fail in 0.3.0.


## 0.3.2 corrective release

The cumulative execution-runtime test now reads `ModuleVersion` from the loaded
release manifest. This prevents a valid later release from failing because a
standalone regression script retained an older literal version number.


## Blocks 21 through 24

The extended inventory batch adds network, session, restart-evidence, and installed
software collectors. Local tests use the current workstation only. Remote network,
session, restart, and software inventory remain operational-validation items.


## Blocks 25 through 28

Version 0.4.0 adds operational read-only inventory for processes, services, printers,
print jobs, and BitLocker status. Command-line process data is opt-in. BitLocker
status deliberately excludes recovery passwords, key material, and protector IDs.
Printer providers prefer PrintManagement and fall back to CIM where necessary.


## Blocks 29 through 32

Network endpoint inventory uses Get-NetTCPConnection and Get-NetUDPEndpoint when
available, with StandardCimv2 fallback. Process owners are opt-in and reverse DNS
is not performed. Event inventory uses Get-WinEvent FilterHashtable criteria with
an explicit MaxEvents bound. Logon and Windows Update commands are typed presets
over the generic event provider. No event command modifies audit policy or logs.
Since 0.21.1 the logon preset's `-InteractiveOnly` uses an XPath filter instead, so
logon types 2, 7, 10, and 11 are selected in the Security-log query itself (events
4647, 4648, and 4779 carry no logon type and stay unfiltered). Event results set
`Truncated` when more events matched than MaxEvents.


## 0.4.5 Security-log testing

Live Security-log access is environment dependent. Tests preflight access with the
current token. If access is available, KNAT must return bounded structured logon data.
If access is denied, KNAT must return `Status = AccessDenied` with an Authorization
error. A synthetic event independently verifies event-data extraction and logon-record
conversion in every environment.


## Blocks 33 through 36

The directory layer uses configured domain profiles and the current Windows security
context. Raw LDAP filters are not accepted by public commands. User input is escaped,
queries are bounded, and both the ActiveDirectory module and native DirectoryServices
providers are read-only. Live directory testing remains operational validation.


## 0.5.1 corrective release

PowerShell unrolls pipeline output when only one object is emitted. Under strict
mode, a scalar string does not expose the Count property expected by the original
filter builders. Filter criteria and provider rows are now explicitly captured as
arrays before Count or result-limit logic is used.


## 0.5.2 corrective release

The directory Boolean filters distinguish an omitted nullable parameter from an
explicit true or false value. After the null check, the bound value is converted
with `[bool]` because PowerShell may box it as `System.Boolean` rather than expose
a `Nullable[bool].Value` property under strict mode.


## 0.5.3 corrective release

Directory binary values are kept as single objects. `objectGUID` extraction accepts
direct byte arrays, nested byte arrays, and validated flattened 16-byte sequences.


## Blocks 37 through 40

Directory detail properties are selected from bounded profiles or explicitly named
attributes. Membership supports direct, nested, and primary group records. Group
member enumeration uses directory searches rather than modifying groups. Comparison
records are keyed by distinguished name. Live directory behavior remains an
operational validation item.


## Blocks 41 through 44

Version 0.6.0 adds organizational-unit discovery, disabled and stale account
reports, administrative-account and organizational-mailbox discovery, and local
DRA handoff artifacts. Directory functions accept structured criteria only and
remain bounded by the configured maximum result limit. Stale activity is based on
replicated `lastLogonTimestamp`, not a per-domain-controller authoritative query.
DRA artifacts are local JSON files with `SubmissionState = NotSubmitted`; KNAT does
not connect to DRA or modify Active Directory. Sensitive parameter names and
credential objects are rejected before the artifact is written.


## Blocks 45 through 48 boundaries

- Endpoint health is triage based on available disk and restart evidence; it is not compliance certification.
- ConfigMgr collection does not invoke policy, evaluation, repair, or installation methods.
- Tanium server names are omitted unless IncludeServerNames is selected.
- Windows Update collection does not initiate a scan, install updates, or evaluate applicability/compliance.
- All commands use the existing bounded target execution and CIM over WSMan paths.


## Blocks 49 through 52 boundaries

- Endpoint-security collection reads the masvc service and selected Trellix or McAfee registry evidence only.
- Endpoint-security management server names remain omitted unless explicitly selected.
- Windows baseline collection reports operating-system, hardware, and OEMInformation evidence; it does not certify an approved baseline.
- Consolidated assessments call existing bounded collectors and preserve partial evidence when a component is unavailable. Since 0.21.1 each component receives an equal share of the remaining assessment budget (`TimeoutSeconds` less a reserve of 20 percent, at least 1 second and at most 30 seconds), so a stalled remote component is recorded as unavailable instead of the worker deadline discarding all evidence. The share bounds local and remote CIM calls through the component's CIM time budget; the BitLocker `Invoke-CimMethod` calls are not bounded by it yet.
- Health reporting writes only local CSV or JSON files. CSV omits management-server names; network and URI output paths are rejected.
- No command invokes policy, update, scan, repair, install, restart, remediation, or compliance-evaluation actions.

## Blocks 53 through 56 boundaries

- GUI startup validates Windows, FullLanguage mode, WPF assemblies, and well-formed XAML before opening a window.
- The window is hosted in a dedicated STA runspace; no endpoint query starts during import or window creation.
- The initial interface invokes only existing read-only computer-summary and health-assessment commands.
- The initial interface accepts one target per action and retains the underlying command timeouts and result contracts.
- Tanium and endpoint-security management server names remain omitted unless selected for that health query.
- No restart, shutdown, repair, installation, remediation, profile deletion, credential, or directory-change action is exposed.
- `-NoGuiShow` validates readiness without displaying a window for automated testing and noninteractive consoles.


## 0.8.1 health-report path hotfix

The report-path resolver now uses an explicit ordinal UNC prefix check before path
normalization, repeats the UNC check after normalization, and rejects mapped network
drives through `System.IO.DriveInfo`. URI and provider-qualified paths remain
rejected. CSV conversion uses `NoTypeInformation` only on Windows PowerShell 5.1.

Windows validation:

```powershell
pwsh.exe -NoProfile -File '.\Tests\Invoke-KNATAllSelfTests.ps1'
Invoke-Pester -Path '.\Tests\Unit'
```

Expected validation for 0.8.1: 124 foundation PASS messages, 12 execution-runtime PASS
messages (136 total), and its then-current Pester suite.

## Version 0.10.0 GUI workspace boundaries

Blocks 57 through 60 expand the private WPF layer. The GUI may invoke only existing
read-only endpoint and directory commands. The GUI result-export helpers remain private,
write only JSON or CSV to validated local file-system paths, and reject network, URI,
provider-qualified, wildcard, or mapped-network destinations. Any future state-changing
administrative workflow requires a separate design and review boundary.


## Blocks 69 through 72 boundaries

- The Endpoint GUI invokes existing inventory commands for one target and adds no public command.
- Operating-system, hardware, network-adapter, session, restart, software, process, service, connection, printer, print-job, BitLocker, logon-event, and Windows Update event collection remains read-only.
- The GUI limit is passed to network and event providers and also bounds displayed/exportable rows after result normalization.
- Process owner and command-line data remain opt-in because they can require additional access and expose sensitive operational details.
- BitLocker recovery passwords, protector identifiers, and key material remain excluded by the underlying provider.
- Network connection collection performs no reverse DNS and does not alter connections or owning processes.
- Event collection uses explicit lookback and result bounds; Windows Update event collection does not initiate a scan or evaluate compliance.
- Live and remote provider behavior requires validation on authorized Windows endpoints with the current user token.
