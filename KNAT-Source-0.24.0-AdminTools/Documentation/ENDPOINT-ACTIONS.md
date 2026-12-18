# Endpoint overview and quick fixes (0.23.0)

Until 0.22.0 KNAT only read from computers. Version 0.23.0 adds four commands that the endpoint
page of the GUI calls: two that read (who is signed in, and a one-page overview) and two that
act (run a quick fix, and open a remote PowerShell window). This file is the design of record
for them.

| Command | Changes the endpoint | Needs an elevated administrative account | Operation record |
| --- | --- | --- | --- |
| `Get-KNATSignedInUser` | No | No | No |
| `Get-KNATEndpointOverview` | No | No | Yes, category `Inventory` |
| `Invoke-KNATEndpointAction` | Yes | Yes | Yes, category `EndpointAction` |
| `Start-KNATRemoteConsole` | No (opens a window on the operator's computer) | Yes | No; one application log event |

All four take one computer. The name must pass the KNAT target rules (`Resolve-KNATTarget`):
letters, digits, hyphens, and dots; `.`, `localhost`, and the local name mean the local
computer; an IP address other than a loopback address is rejected.

## Administrative accounts and elevation

An administrative account is the DoD ID followed by `.adw` (workstation administrator) or
`.adf` (server administrator). The endings come from `Identity.administrativeAccountSuffixes`
(see `Source\KNAT\Config\README.md`); the older single `Identity.administrativeAccountSuffix`
is honoured as well.

`Get-KNATIdentityContext` reports the state:

| Property | Meaning |
| --- | --- |
| `IsAdministrativeAccount` | The process account name ends with a configured suffix. |
| `MatchedAdministrativeSuffix` | The suffix that matched, or `$null`. |
| `AdministrativeFeaturesAvailable` | `IsAdministrativeAccount` and `IsElevated`. |
| `ElevationRecommended` | `IsAdministrativeAccount` and not `IsElevated`. |
| `AdministrativeAccountSuffixes` | The suffixes that were compared. |

`Invoke-KNATEndpointAction` and `Start-KNATRemoteConsole` call the private gate
`Assert-KNATAdministrativeSession` before anything else. It throws an error whose
`FullyQualifiedErrorId` is:

- `KNAT_ADMIN_ACCOUNT_REQUIRED`: the account is not an administrative account.
- `KNAT_ELEVATION_REQUIRED`: the account is administrative, but the session is not elevated.

Both messages name the configured suffixes. The gate applies to `-WhatIf` and `-Force` too.
KNAT never asks for other credentials and never starts a process under another account: every
call uses the Windows identity of the KNAT session. The read commands run under any account;
Windows on the endpoint decides what that account may read remotely.

## Get-KNATSignedInUser

```powershell
Get-KNATSignedInUser [[-ComputerName] <string>] [-Configuration <object>]
    [-TimeoutSeconds <int>] [-SkipDirectoryLookup]
```

Returns one `KNAT.SignedInUserReport`:

| Property | Meaning |
| --- | --- |
| `ComputerName` | The resolved computer name. |
| `Reachable` | `$false` when the session list could not be read. The command does not throw for that. |
| `Sessions` | One `KNAT.SignedInUser` for each session that has a user. |
| `SignedInCount` | Number of entries in `Sessions`; `$null` when `Reachable` is `$false`. |
| `ActiveCount` | Sessions in the state `Active`; `$null` when unknown. |
| `DirectoryLookup` | `Resolved`, `Partial`, `Unavailable`, or `Skipped`. |
| `CollectionProvider` | `TerminalServicesApi` or `QUserFallback`. |
| `Warnings` | Text for everything that could not be read or resolved. |
| `RetrievedAt` | When the report was built. |

`KNAT.SignedInUser` has `UserName`, `Domain`, `AccountName`, `SessionId`, `SessionName`, `State`
(`Active`, `Disconnected`, and the other Terminal Services states), `LogonTime`, `IdleTime`,
`DisplayName`, `Title`, `IsLocalAccount`, and `RawText`.

- "Signed in" means any session with a user, active or disconnected. A disconnected or locked
  user also loses work when the computer restarts.
- The sessions come from the collector behind `Get-KNATSession` (Terminal Services API, with
  its `quser.exe` fallback). The API call now gives up after `TimeoutSeconds`, and the session
  records carry `LogonTime` and `IdleTime`. `IdleTime` is `$null` for a session whose last input
  time Windows does not report (normally the active console session).
- With the `quser.exe` fallback, the localized columns are not parsed: each row has only
  `RawText`, `State` is `Unknown`, and `ActiveCount` is `$null`.
- `DisplayName` and `Title` are read from Active Directory (`displayName` and `title`) by
  sAMAccountName, in one search for all users, from the operator's computer, through the default
  Active Directory domain profile and the normal provider order (native LDAP, then the
  ActiveDirectory module). They stay `$null` for a local account (its domain is the computer
  name), when Active Directory cannot be searched (`Unavailable`), and for an account that is
  not found (`Partial`). `Skipped` means `-SkipDirectoryLookup`, or no domain account to look up.

## Get-KNATEndpointOverview

```powershell
Get-KNATEndpointOverview [[-InputObject] <object>] [-TimeoutSeconds <int>]
    [-OperationRoot <string>] [-Configuration <object>] [-SkipDirectoryLookup]
```

Follows the inventory pattern: it returns the standard KNAT target result and writes an
operation record. `Data` is a `KNAT.EndpointOverview`:

| Property | Source |
| --- | --- |
| `ComputerName`, `DnsHostName`, `Domain` | Target name; `Win32_ComputerSystem`. |
| `Reachable` | Always `$true` in a returned overview; a computer that did not answer gives a failed result. |
| `OperatingSystem`, `OsVersion`, `OsBuild` | Operating-system collector: caption, display version (for example `24H2`), full build. |
| `LastBoot`, `Uptime`, `UptimeText` | Operating-system collector. `UptimeText` shows two units: `3 d 4 h`, `5 h 7 min`, or `42 min`. |
| `PendingRestart`, `PendingRestartState` | Pending-restart collector. `$true` for `Pending`; `$false` for `NotPending` and `Partial`; `$null` when unknown. |
| `Manufacturer`, `Model`, `SerialNumber` | Hardware collector. |
| `SignedInUsers`, `SignedInCount`, `ActiveCount`, `SignedInUsersKnown`, `DirectoryLookup` | The signed-in report above. |
| `Warnings`, `CollectedAt` | Every part that could not be read; collection time. |

Partial evidence is normal. A part that fails becomes a warning, its properties stay `$null`,
and the result status is `SucceededWithWarnings`. The result fails only when neither CIM nor the
session list answered. The time budget is shared: the session read and the directory lookup
each get at most one sixth of `TimeoutSeconds` (at most 30 and 20 seconds), a small reserve is
kept, and the CIM queries get the rest.

## Invoke-KNATEndpointAction

```powershell
Invoke-KNATEndpointAction [-ComputerName] <string> [-Action] <string> [-Name <string>]
    [-SessionId <int>] [-ProcessId <int>] [-Force] [-Configuration <object>]
    [-TimeoutSeconds <int>] [-OperationRoot <string>] [-WhatIf] [-Confirm]
```

### Actions

Every action runs a CIM method over the transport of the inventory commands: local CIM for the
local computer, WS-Management (WinRM) for a remote one. KNAT does not use PowerShell remoting or
the computer, process, and service cmdlets for them.

| Action | Group | What runs on the endpoint | Disruptive |
| --- | --- | --- | --- |
| `RestartComputer` | Power | `Win32_OperatingSystem.Win32Shutdown(6)`: forced restart. | Yes |
| `ShutDownComputer` | Power | `Win32_OperatingSystem.Win32Shutdown(12)`: forced power off. | Yes |
| `LogOffSession` | Session | `Win32_Process.Create` of `logoff.exe <SessionId>`. Needs `-SessionId`. | Yes |
| `StartService` | Service | `Win32_Service.StartService`. Needs `-Name`. | No |
| `StopService` | Service | `Win32_Service.StopService`, then a wait until the service reports `Stopped`. Needs `-Name`. | No |
| `RestartService` | Service | `StopService`, wait until `Stopped` (bounded by `-TimeoutSeconds`), `StartService`. Needs `-Name`. | No |
| `StopProcess` | Process | `Win32_Process.Terminate`, for `-ProcessId`, or for every process whose image name is `-Name`. | Yes |
| `ClearPrintQueue` | Print | Stop `Spooler`; `Win32_Process.Create` of `cmd.exe /c del /q /f "%SystemRoot%\System32\spool\PRINTERS\*.*"`; start `Spooler`. With `-Name`: `Win32_Printer.CancelAllJobs` on that printer only. | No |
| `ClearDnsCache` | Network | `Win32_Process.Create` of `ipconfig.exe /flushdns`. | No |
| `UpdateGroupPolicy` | Policy | `Win32_Process.Create` of `gpupdate.exe /target:computer /force`. User policy refreshes at the user's next sign-in or background refresh. | No |
| `ConfigMgrMachinePolicy` | ConfigMgr | `root\ccm` `SMS_Client.TriggerSchedule` `{00000000-0000-0000-0000-000000000021}`. | No |
| `ConfigMgrHardwareInventory` | ConfigMgr | `TriggerSchedule` `{00000000-0000-0000-0000-000000000001}`. | No |
| `ConfigMgrSoftwareInventory` | ConfigMgr | `TriggerSchedule` `{00000000-0000-0000-0000-000000000002}`. | No |
| `ConfigMgrSoftwareUpdateScan` | ConfigMgr | `TriggerSchedule` `{00000000-0000-0000-0000-000000000113}`. | No |
| `ConfigMgrSoftwareUpdateEvaluation` | ConfigMgr | `TriggerSchedule` `{00000000-0000-0000-0000-000000000108}`. | No |
| `ConfigMgrApplicationEvaluation` | ConfigMgr | `TriggerSchedule` `{00000000-0000-0000-0000-000000000121}`. | No |
| `RestartTaniumClient` | Tanium | `RestartService` on the service named `Tanium Client`. | No |

Details:

- A service is found by its name or, when no name matches, by its display name. A service that
  is already in the wanted state is left alone (`Succeeded` true, `Changed` false). After a
  start, KNAT reads the state for up to 15 seconds and reports a service that stopped again as
  failed.
- The documented `Win32_Service` and `Win32_Process` return codes become plain text in
  `Message`, for example 2 "Access was denied.", 3 "The service cannot be stopped because other
  running services depend on it.", 5 "The service cannot accept the request in its current
  state.", 10 "The service is already running.", and 14 "The service is disabled.". The number
  is kept in `ReturnCode`.
- `Win32_Process.Create` returns as soon as the tool has started. For `logoff.exe`,
  `ipconfig.exe`, and `gpupdate.exe`, success therefore means "the endpoint started the tool",
  not "the tool finished without error". The spool-folder delete is awaited (up to 30 seconds)
  before the spooler is started again, and the spooler is started again even when the delete
  command was refused.
- A computer without the `root\ccm` namespace gives the failure "The ConfigMgr client is not
  installed on <computer>" (`KNAT_ENDPOINT_ACTION_CONFIGMGR_NOT_INSTALLED`).
- On a remote computer the ConfigMgr actions do not use the CIM session: `SMS_Client` methods
  called through a remote CIM session fail with WMI error `0x8004101e` (seen on NIPR in 0.23.0).
  `Invoke-KNATEndpointRemoteCommand` runs `Invoke-CimMethod ... TriggerSchedule` on the computer
  itself over PowerShell remoting (`Invoke-Command`, WinRM, the operator's own credentials), with
  the time left in the action's budget as the open and operation timeouts. Its script block is
  fixed; the only argument is the schedule ID from KNAT's table, checked against a GUID pattern.
  The computer KNAT runs on is called through local CIM as before. A computer whose WinRM
  endpoint refuses PowerShell remoting gives that error as the action's failure.
- A service that is not found (`KNAT_ENDPOINT_ACTION_SERVICE_NOT_FOUND`) names up to five
  services whose name or display name contains the text, from one more read-only query.
- The private `Get-KNATEndpointActionDefinition` returns the catalog for the GUI: `Name`,
  `DisplayName`, `Group`, `Disruptive`, `RequiresName`, `RequiresSessionId`,
  `RequiresProcessId`, `AcceptsName`, `AcceptsProcessId`, `NameKind` (`Service`, `Process`,
  `Printer`, or `$null`), and `Description`. `StopProcess` requires neither a name nor a process
  ID on its own; it needs exactly one of them.

### Order of the checks

1. The administrative gate (see above).
2. Checks that need no network, each refused with an error:
   `KNAT_ENDPOINT_INVALID_TARGET`, `KNAT_ENDPOINT_ACTION_PARAMETER_REQUIRED`,
   `KNAT_ENDPOINT_ACTION_PARAMETER_NOT_USED`, `KNAT_ENDPOINT_ACTION_PARAMETER_INVALID`,
   `KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS`, `KNAT_ENDPOINT_ACTION_LOCAL_REFUSED`.
3. `-WhatIf` (and a declined `-Confirm`): a result with the status `WhatIf` (or `Cancelled`).
   No computer is contacted and no operation record is written.
4. The signed-in rule, for disruptive actions without `-Force`.
5. The action, with its operation record.

### The signed-in rule

`RestartComputer`, `ShutDownComputer`, `LogOffSession`, and `StopProcess` are disruptive.
Without `-Force`, the command first calls `Get-KNATSignedInUser`:

- Nobody is signed in: the action runs without a question.
- Somebody is signed in: the command asks with `ShouldContinue`. The question lists each user
  as `username (DisplayName, Title) - State`, for example
  `jdoe (Doe, Jane, Systems Administrator) - Active`. The name and title are left out when
  Active Directory did not supply them.
- The check failed or could not tell: treated as "somebody may be signed in". The question says
  that KNAT could not find out who is signed in, and why.
- `LogOffSession` always asks and names the user of that session. A session without a user is
  refused with `KNAT_ENDPOINT_ACTION_SESSION_NOT_FOUND`.
- Declined: the result has the status `Cancelled`, `Changed` is false, nothing was contacted
  further, and no operation record is written.

`-Force` skips the check and the question. Actions that are not disruptive never check and
never ask. The GUI shows its own confirmation window: it calls `Get-KNATSignedInUser` (or uses
the overview), asks the operator, and then calls the action with `-Force`, because
`ShouldContinue` needs an interactive console.

### Refusals that protect the operator's own computer

- `RestartComputer` and `ShutDownComputer` are refused for the computer that KNAT runs on.
- `LogOffSession` is refused for the session that KNAT runs in.
- `StopProcess` is refused for the KNAT process itself. When processes are ended by name on the
  local computer, the KNAT process is skipped and named in the message.
- These refusals are errors (`KNAT_ENDPOINT_ACTION_LOCAL_REFUSED`) when the name is recognizably
  local (`.`, `localhost`, the computer name, its fully qualified name). Before a restart, a
  shutdown, or a sign-out, KNAT also reads `Win32_OperatingSystem.CSName` from the endpoint; if
  another name (for example a DNS alias) turns out to be the local computer, the action is not
  run and the result fails with the same code.

### Processes that are never ended

Process IDs 0 and 4 and the image names `System`, `System Idle Process`, `csrss.exe`,
`wininit.exe`, `winlogon.exe`, `lsass.exe`, `services.exe`, and `smss.exe` (with or without
`.exe`) are refused with `KNAT_ENDPOINT_ACTION_PROTECTED_PROCESS`. A process ID is looked up
first, so a protected image name is refused whatever its ID.

### Result and record

The command returns one KNAT target result (`Function` `Invoke-KNATEndpointAction`,
`StateChanging` true). `Status` is `Succeeded`, `Failed`, `Cancelled`, or `WhatIf`. A failure on
the endpoint is returned, not thrown; `Error` is then a KNAT error record with a `Category` and
a `Code` such as `KNAT_ENDPOINT_ACTION_UNREACHABLE`, `KNAT_ENDPOINT_ACTION_ACCESS_DENIED`,
`KNAT_ENDPOINT_ACTION_TIMEOUT`, `KNAT_ENDPOINT_ACTION_SERVICE_NOT_FOUND`, or
`KNAT_ENDPOINT_ACTION_SERVICE_STOP_FAILED`.

`Data` is a `KNAT.EndpointActionResult`:

| Property | Meaning |
| --- | --- |
| `Action`, `ComputerName` | What was asked, and where. |
| `Target` | The service, process, printer, or session the action applied to; the computer name for the others. |
| `Succeeded` | The action reached its goal. |
| `Changed` | The endpoint accepted at least one change. A failed restart of a service that was stopped but not started again has `Succeeded` false and `Changed` true. |
| `ReturnCode` | The decisive method return code, or `$null`. |
| `Message` | One or two plain sentences of what happened. |
| `SignedInUsers`, `SignedInCheck` | What the signed-in check found: `NotRequired`, `SkippedByForce`, `NotChecked`, `NobodySignedIn`, `UsersSignedIn`, or `Unknown`. |
| `Disruptive`, `Forced` | From the catalog; whether `-Force` was given. |
| `Steps` | The method calls of a multi-step action, each with its return code. |
| `CompletedAt` | When the result was built. |

The operation record (`operation.json`, `results.jsonl`, and progress under `-OperationRoot`)
has the category `EndpointAction`, `StateChanging` true, one target, and the status
`Completed` or `CompletedWithErrors`. A progress record is written before the first CIM call.
If the command is interrupted, the operation is closed as `Interrupted`.

## Start-KNATRemoteConsole

```powershell
Start-KNATRemoteConsole [-ComputerName] <string> [-Configuration <object>] [-PassThru]
    [-LogPath <string>] [-WhatIf] [-Confirm]
```

Starts a new window of the PowerShell executable that runs KNAT (`powershell.exe` or
`pwsh.exe`) with `-NoExit -NoProfile -Command "Enter-PSSession -ComputerName '<name>'"`. For the
local computer the window is a plain console (`-NoExit -NoProfile`). With `-PassThru` it returns
a `KNAT.RemoteConsole` (`ComputerName`, `ProcessId`, `HostExecutable`, `IsLocal`, `StartedAt`).
One `ToolInvoked` event is written to the application log.

The computer name can never add a command to the new window: it must pass the target rules,
it is checked a second time against letters, digits, hyphens, and dots, and it is placed in
single quotes. `Enter-PSSession` itself needs PowerShell remoting on the endpoint; KNAT only
opens the window.

## 0.24.0 admin commands

These commands are separate from `Invoke-KNATEndpointAction`. Each one needs an elevated
session of an administrative account, supports `-WhatIf` and `-Confirm` where it changes a
computer, never restarts the computer, and writes one `ToolInvoked` event to the application
log.

| Command | What it does | Transport |
|---|---|---|
| `Start-KNATRemoteTool -Tool RemoteDesktop\|ComputerManagement\|EventViewer\|Services\|AdminShare` | Opens the Windows tool pointed at the computer | Local process (`Start-KNATConsoleProcess`) |
| `Export-KNATGroupPolicyReport` | `gpresult /s <computer> /scope computer /h <file>` (or `/scope user /user`) | Local gpresult.exe (`Invoke-KNATGpResult`) |
| `Get-KNATBitLockerRecoveryKey` | Recovery passwords of `Win32_EncryptableVolume`; returned only, never stored or logged | CIM (`Invoke-KNATCimReadMethod`) |
| `Get-KNATUserProfile` | `Win32_UserProfile` inventory | CIM |
| `Uninstall-KNATSoftware` | Exactly one Uninstall-key entry by exact name or product code; msiexec /x or QuietUninstallString | PowerShell remoting |
| `Install-KNATUpdatePackage` | Copies an .msu or .cab and runs wusa or dism | PowerShell remoting |
| `Find-KNATUpdateCatalog`, `Save-KNATUpdateCatalogFile` | Search and download from the Microsoft Update Catalog | HTTPS from this PC (`Invoke-KNATUpdateCatalogRequest`, `Save-KNATDownload`) |
| `Get-KNATScriptCatalog`, `Invoke-KNATScript` | Lists a script folder (parsed, never run); runs a script on the computer or on this PC | PowerShell remoting, or a local process (`Invoke-KNATLocalScript`) |
| `Remove-KNATUserProfile` | Runs the shipped `Tools\Remove-InactiveUserProfiles.ps1` (`-WhatIf` with `-Preview`) and reads its log back | PowerShell remoting |
| `Invoke-KNATPackageDeployment` | Copies a PSAppDeployToolkit folder and runs it as SYSTEM through a temporary scheduled task | PowerShell remoting |
| `Copy-KNATFileToComputer` | Copies a file into a folder on one or more computers and compares SHA-256 | PowerShell remoting |
| `Get-KNATStorageMap` | Adds up file sizes per folder on one drive and returns the largest folders and files as a tree; reads folder listings only | PowerShell remoting |

`Invoke-KNATRemoteSessionOperation` is the only code that opens a remoting session for these
commands. Its operations are fixed script blocks (UninstallSoftware, InstallUpdatePackage,
RunScript, CopyFile, RemoveUserProfiles, DeployPackage, ScanStorage); values arrive as arguments. Staged files go to a new
`Windows\Temp\KNAT-<id>` folder on the target, which is removed afterwards. A script run on the
target cannot reach network shares with your credentials (the second hop).

ScanStorage stages nothing and changes nothing. It compiles one small class on the computer
(`Add-Type`) that lists folders with the Windows calls FindFirstFileExW, FindNextFileW and
FindClose, in steps of 0.4 seconds so that Cancel takes effect quickly; where compiling is not
allowed it walks the folders in PowerShell instead (slower, `Method` says which). It skips
junctions and folder links, counts cloud files that are not downloaded as zero, and returns
only the largest folders and files (`-MaximumNodes`); folder and file names are never logged.
[Unverified - check on NIPR]: whether `Add-Type` is allowed in a remoting session there, and
how long a full drive takes.

## Rules for changing this code

- Every CIM call that changes an endpoint goes through `Invoke-KNATEndpointCimMethod`
  (`Private\Endpoint`), the only function that calls `Invoke-CimMethod` for an action. Unit
  tests mock it. A static test lists every file that calls `Invoke-CimMethod` and fails when a
  new one appears.
- `Start-KNATConsoleProcess` is the only function in the endpoint code that calls
  `Start-Process`. `Request-KNATEndpointActionConfirmation` is the only caller of
  `ShouldContinue`. Tests mock both.
- The endpoint code contains no `Invoke-Command`, `Restart-Computer`, `Stop-Computer`,
  `Stop-Process`, `Restart-Service`, `Stop-Service`, or `Start-Service`; a static test enforces
  this.
- Command lines for `Win32_Process.Create` are constants plus a validated number. Names that
  reach a WQL filter go through `ConvertTo-KNATWqlStringLiteral`.
- Tests never restart, shut down, or sign out anything, never stop a process or a service, and
  never open a window. To get past the gate, a test replaces `Get-KNATIdentityContext`; it does
  not change the gate.

## Not verified against real endpoints

The unit tests run every action against a mocked seam, and the read commands against the
development computer only. The following can be confirmed only on a real remote computer and
were not tested in this release:

- `Win32_OperatingSystem.Win32Shutdown` with flags 6 and 12 over WS-Management: that the remote
  computer restarts or powers off, and which return code it gives when the account lacks the
  remote shutdown privilege.
- Sign-out by session ID through `Win32_Process.Create` of `logoff.exe <id>`: the process runs
  in session 0 under the operator's network logon, and it has not been confirmed that it may
  sign out another user's session on a workstation and on a server.
- ConfigMgr schedule triggers over PowerShell remoting (0.23.1): that `SMS_Client.TriggerSchedule`
  in `root\ccm` accepts the six schedule IDs for the installed client version, and the error text of a computer without the
  client (the tests assume "Invalid namespace").
- The spool-folder delete: that `cmd.exe` started through `Win32_Process.Create` expands
  `%SystemRoot%`, deletes the files while the spooler is stopped, and has finished before the
  spooler is started again.
- `Win32_Service` stop, start, and restart of a real service, including a service with running
  dependents and the Tanium Client service name on the fielded client version.
- `Win32_Process.Terminate` and `Win32_Printer.CancelAllJobs` against a remote computer.
- `ipconfig.exe /flushdns` and `gpupdate.exe /target:computer /force` started without a user
  session: that they complete, since only the start of the tool is reported.
- The session list of a remote computer: the Terminal Services API call needs the remote RPC
  interface to be reachable through the firewall, and `LogonTime` and `IdleTime` were checked
  only for local sessions.
- The Active Directory lookup of signed-in users against a real domain controller.
- `Enter-PSSession` in the new console window against a real endpoint, including the Kerberos
  sign-in with the administrative account.
