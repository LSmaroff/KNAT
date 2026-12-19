# KNAT configuration

`default.settings.json` contains shipped defaults and the supported property shape.
User overrides are partial JSON objects stored outside the installed application.
Unknown properties are rejected so spelling mistakes do not silently create unused
settings. The one exception is a key inside an Active Directory domain profile: an unknown
profile key is ignored and reported as a warning, not rejected (see Active Directory domain
profiles below). Site-specific values remain empty until supplied through user configuration.

`DRA` settings control optional provider enablement, installer prompting, the separate
state-changing group-move gate, default domain, server hints, ports, and timeout. Empty server values preserve vendor defaults.

KNAT never stores credentials in configuration and never bypasses certificate validation. A
Tanium API token is entered per session; when `Tanium.api.allowTokenPersistence` is enabled,
the operator may save it encrypted with Windows DPAPI for the current user under
`%LOCALAPPDATA%\KNAT\Secrets`.

## The user configuration file

- `knat.user.json` must contain exactly one JSON object. A file that holds only `true`, a
  number, a string, or an array is rejected, and KNAT falls back to the last-valid copy
  (`knat.last-valid.json`), or to the shipped defaults when there is no usable last-valid copy.
  A rejected file never replaces the last-valid copy.
- PowerShell 7 accepts `//` comments and trailing commas in JSON, but Windows PowerShell 5.1
  rejects them. Do not use them, so the file loads the same way in both hosts.
- A relative `-UserConfigurationPath` or `-LastValidConfigurationPath` (`Get-KNATConfiguration`),
  or a relative `Test-KNATConfiguration -Path`, is resolved against the current PowerShell
  location (`Get-Location`), not the process directory. A path in a location that is not part
  of the file system, such as `HKCU:`, is rejected.
- A value of the wrong type, such as text for an integer, an array for a text setting, or an
  object for a list, is reported as a field error.
- `Test-KNATConfiguration` writes validation warnings with `Write-Warning`; its result keeps
  the same properties. `Get-KNATConfiguration` returns them in its `Warnings` property.
- Since 0.21.1 the GUI shows configuration warnings once at startup, as a `Configuration`
  row with status `Warning` in Session History and in the status bar. When no window will
  show them (command-line mode, GUI unavailable, or `-NoGuiShow`), `Start-KNAT` writes each
  one to the warning stream; the session output is unchanged.

## Administrative accounts (0.23.0)

`Identity.administrativeAccountSuffixes` lists the endings of administrative account names.
It ships as `[".adw", ".adf"]`: a workstation administrator signs in as the DoD ID followed by
`.adw`, a server administrator as the DoD ID followed by `.adf`.

- The list must hold 1 through 8 entries. Each entry is text of 2 through 32 characters that
  starts with a dot and contains no whitespace. The same suffix may not appear twice; the
  comparison ignores case.
- The older single key `Identity.administrativeAccountSuffix` (shipped `.adw`) still works. An
  account is administrative when its name ends with any entry of the list or with the single
  value. `Find-KNATADAdministrativeAccount` and the `AdministrativeSuffixMatch` and
  `PrivilegedOperationsAllowed` properties of `Get-KNATIdentityContext` keep using the single
  value only.
- `Get-KNATIdentityContext` reports `IsAdministrativeAccount`, `MatchedAdministrativeSuffix`,
  `AdministrativeFeaturesAvailable` (administrative account and elevated), and
  `ElevationRecommended` (administrative account, not elevated).
- `Invoke-KNATEndpointAction` and `Start-KNATRemoteConsole` run only in an elevated session of
  an administrative account. KNAT never asks for other credentials. See
  `Documentation\ENDPOINT-ACTIONS.md`.

## Active Directory domain profiles

With no profile in `ActiveDirectory.domainProfiles` at all (the shipped default), KNAT uses an
"Automatic" profile for the signed-in user's own domain (0.23.1): the domain from
`USERDNSDOMAIN`, the domain as the server, and a search base built from its labels
(`corp.example.mil` gives `DC=corp,DC=example,DC=mil`). Windows sets `USERDNSDOMAIN` only for a
domain sign-in, so a local account gets no lookup. As soon as one profile is configured, the
automatic one is not used; set `defaultDomainProfile` then.

Each entry in `ActiveDirectory.domainProfiles` requires `name`, `domain`, `searchBase`, and
`enabled` (a Boolean). A missing required key is reported as a field error.

- `server` and `preferredProvider` are optional. An empty or missing `server` means the
  profile's `domain`. An empty or missing `preferredProvider` means
  `ActiveDirectory.defaultProvider`. Other `preferredProvider` values must be `Auto`,
  `ActiveDirectoryModule`, or `NativeLdap`.
- Any other key in a profile is ignored and reported as a warning by `Test-KNATConfiguration`
  and `Get-KNATConfiguration`. Check its spelling.
- A `server` value longer than 255 characters, or one that contains a backslash, a forward
  slash, or whitespace, raises a warning, not an error. Use a host name or an address.

## Version 0.16.0 DRA parking

The shipped `DRA.enabled`, `DRA.allowInstallPrompt`, and `DRA.allowGroupMove` values are false. DRA source remains
available for later development, but the default application performs no DRA discovery,
installation prompt, query, or handoff action.

When the user configuration is invalid and KNAT uses the last-valid copy, `DRA.enabled`,
`DRA.allowInstallPrompt`, and `DRA.allowGroupMove` keep their shipped values (off), even if
the last-valid copy turned them on, and a warning names the gates that were kept. Correct the
user configuration to turn them on again.

## Tanium Gateway API (0.22.0)

`Tanium.api` configures KNAT's read-only client for Tanium Gateway, the GraphQL API at
`https://<server>/plugin/products/gateway/graphql`. KNAT sends only its own constant queries
(no mutations) and never falls back to the Tanium REST API.

The API gate is open only when both `Tanium.enabled` and `Tanium.api.enabled` are the Boolean
value `true`. Text such as `"true"` or the number `1` keeps the gate closed. Since 0.24.0
`Tanium.api.enabled` and `Tanium.api.allowTokenPersistence` ship `true`, so an operator can set
Tanium up in the Tanium tab; `Tanium.api.allowLiveQuestions` ships `false`.
`Tanium.api.serverUrl` ships empty, so the shipped configuration never contacts Tanium: the
operator saves the address in the tab or with `Set-KNATTaniumServerUrl`, which writes this key
to `knat.user.json`. A site that does not want Tanium sets `Tanium.api.enabled` to `false`.
`Get-KNATTaniumProvider` and `Get-KNATDiagnosticSnapshot` report the gates without network
activity.

A Tanium API token is never a configuration value; there is no key for it, and an unknown key
such as `Tanium.api.token` is rejected. Pass the token to a command as a SecureString
(`-ApiToken (Read-Host -AsSecureString)`), or save it with `Save-KNATTaniumApiToken` when
`Tanium.api.allowTokenPersistence` is `true`, and forget it with `Remove-KNATTaniumApiToken`.
A saved token is bound to the `serverUrl` it was saved for and is never included in a support
bundle.

| Key | Default | Allowed values |
| --- | --- | --- |
| `enabled` | `false` | Boolean. Second half of the API gate. |
| `serverUrl` | `""` | `https://` plus a host name and an optional port (1-65535), at most 255 characters; one trailing slash is allowed; no user name, path, query, fragment, or whitespace. Empty means not configured. |
| `requestTimeoutSeconds` | `60` | Integer 5-300. |
| `pageSize` | `100` | Integer 1-500, not above `maximumResults`. |
| `maximumResults` | `500` | Integer 1-5000. Upper bound of records read for one request. |
| `maximumLookupNames` | `25` | Integer 1-100. Computer names in one lookup. |
| `maximumMembershipGroups` | `100` | Integer 1-500. Computer groups checked in one membership request. |
| `busyRetryCount` | `1` | Integer 0-2. Retries after HTTP 503 (Gateway busy). No other error is retried. |
| `busyRetryDelaySeconds` | `60` | Integer 10-120. Wait before each 503 retry. |
| `clientCertificateMode` | `"None"` | `None` or `SmartCard` (present a CAC/PIV certificate from `Cert:\CurrentUser\My`). The Tanium tab's **This server needs my CAC/PIV certificate** and `Set-KNATTaniumClientCertificateMode` write this key to the user's settings. |
| `clientCertificateThumbprint` | `""` | Empty, or 40 hexadecimal characters without spaces. Pins the SmartCard certificate. A value with mode `None` is ignored and reported as a warning. |
| `allowTokenPersistence` | `true` | Boolean. Allows `Save-KNATTaniumApiToken` and the use of a saved token. |
| `tokenExpiryWarningDays` | `2` | 0 through 30. KNAT warns this many days before the recorded expiry of the API token (`Set-KNATTaniumApiTokenExpiration`). |
| `allowLiveQuestions` | `false` | Boolean. Allows live Tanium questions (Interact). |
| `liveQuestion.maximumTargets` | `25` | Integer 1-25. |
| `liveQuestion.sensorAllowList` | `[]` | Array of at most 50 sensor names, each 1-128 characters without control characters, no duplicates (case-insensitive). With `allowLiveQuestions` true and an empty list, a warning says no live question can be asked. |
| `liveQuestion.stableWaitSeconds` | `10` | Integer 1-120, lower than `maximumWaitSeconds`. |
| `liveQuestion.maximumWaitSeconds` | `120` | Integer 10-600. |
| `liveQuestion.pollIntervalSeconds` | `5` | Integer 2-60, lower than `maximumWaitSeconds`. |

When the user configuration is invalid and KNAT uses the last-valid copy, a gate that ships
closed (`Tanium.api.allowLiveQuestions`, like the DRA gates) keeps its shipped value, and the
warning names it. `Tanium.api.enabled` and `Tanium.api.allowTokenPersistence` ship open, so they
keep the last-valid value: a site that closed them is not reopened. `Tanium.enabled` is not reset.

TLS: KNAT never disables certificate validation. The Tanium server certificate must chain to a
certification authority that Windows trusts. In Windows PowerShell 5.1, KNAT adds TLS 1.2 to
the process only when the current setting is not the operating-system default and lacks TLS 1.2.
KNAT does not follow redirects; a redirect is reported with the host it pointed to.

Smart cards: with `clientCertificateMode` `SmartCard`, Windows asks for the PIN during the TLS
handshake. The PIN prompt and server-side certificate mapping were not tested against a real
Tanium Server in this release.

## Settings that are checked but not applied (0.22.0)

`Test-KNATConfiguration` checks the shape and range of every setting below, and
`Get-KNATConfiguration` reports them, but this release does not act on them, so changing
them has no effect yet. They stay in the schema so existing configuration files remain valid.

- `Paths.dataRootMode` and `Paths.dataFolderName`: the data root is always `<Documents>\KNAT`,
  because `knat.user.json` is itself read from that folder.
- `Logging.format`, `Logging.maximumFileSizeMB`, `Logging.retentionDays`, and
  `Logging.diagnosticLogging`: KNAT writes one JSON Lines log file per day, with no size
  limit, no rollover, and no automatic deletion.
- `Operations.historyRetentionDays` and `Maintenance.removeExpiredDataAtStartup`: operation
  history is never removed automatically.
- `Operations.checkpointBatchSize` and every `Remoting` value: collection commands use their
  own parameter defaults (see Execution bounds below).
- `Targeting.maximumTargets` and `Targeting.warningThreshold`: applied only to DRA group-move
  plans, by `Test-KNATDRAGroupMovePlan`.
- `Health.diskWarningFreePercent`, `Health.diskCriticalFreePercent`, and
  `Health.defaultCollectionLevel`: the health commands use their own disk thresholds
  (warning below 15 percent free, critical below 5 percent).
- `ConfigMgr.enabled` and `Tanium.displayServerNames`: ConfigMgr and Tanium evidence is
  collected whenever a health check asks for it, and management-server names are shown only
  when the operator selects that option.
- `Tanium.enabled` is applied only as the first half of the Tanium API gate (see Tanium Gateway
  API above). Tanium client health evidence is still collected whenever a health check asks
  for it. Every `Tanium.api` key is applied.
- Every value under `Application`, `Runtime`, `Inventory`, `Profiles`, `WindowsUpdate`,
  `Packages`, `Tools`, `RSAT`, and `Reports`, and the other `Maintenance` values.

## Execution bounds

Collection and health commands do not read `Targeting` or `Remoting`. Their bounds come from
their own parameters:

- At most 1000 targets per call (`MaximumTargets`), and a throttle limit of at most 64.
- A default throttle limit of 4 to 15, depending on the command.
- A default timeout of 180 seconds per target; 300 seconds for `Get-KNATHealthAssessment` and
  `Get-KNATInstalledSoftware`; 100 seconds for DRA calls.
- Inventory collection does not retry a failed target.

The checkpoint (`checkpoint.json`) is written when the run starts, every 25 completed targets,
and when the run ends. Checkpoint and per-target progress writes are advisory: a failure warns
once and the run continues, and `results.jsonl` remains the authoritative record. Progress
records report `CurrentBatch`, the batch of the target that just completed.

## Script folders (0.24.0)

`Tools.repositories` is a list of folders with your PowerShell scripts, for example a folder on
the share drive. The first one fills the script folder box of Remote tools. A folder chosen in
the GUI is remembered in `Documents\KNAT\Config\script-folder.txt` and wins over the setting.
Scripts larger than `Tools.maximumScriptSizeMB` or with parse errors are listed but not offered
to run.
