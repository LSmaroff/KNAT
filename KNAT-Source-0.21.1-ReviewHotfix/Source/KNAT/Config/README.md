# KNAT configuration

`default.settings.json` contains shipped defaults and the supported property shape.
User overrides are partial JSON objects stored outside the installed application.
Unknown properties are rejected so spelling mistakes do not silently create unused
settings. The one exception is a key inside an Active Directory domain profile: an unknown
profile key is ignored and reported as a warning, not rejected (see Active Directory domain
profiles below). Site-specific values remain empty until supplied through user configuration.

`DRA` settings control optional provider enablement, installer prompting, the separate
state-changing group-move gate, default domain, server hints, ports, and timeout. Empty server values preserve vendor defaults. KNAT never
uses configuration to bypass certificate validation or store credentials.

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

## Active Directory domain profiles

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

## Settings that are checked but not applied (0.21.1)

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
- `ConfigMgr.enabled`, `Tanium.enabled`, and `Tanium.displayServerNames`: ConfigMgr and Tanium
  evidence is collected whenever a health check asks for it, and management-server names are
  shown only when the operator selects that option.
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
