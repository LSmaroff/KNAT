# DRA group-move foundation

Version 0.17.0 adds a command-line foundation for importing, validating, and executing
approved group moves through installed DRA PowerShell Extensions. The feature remains
parked in the shipped configuration.

## Safety gates

Execution requires all of the following:

1. `DRA.enabled` is `true` in effective configuration.
2. `DRA.allowGroupMove` is separately set to `true`.
3. The installed DRA read commands and `Move-DRAGroup` pass runtime parameter checks.
4. The plan passes `Test-KNATDRAGroupMovePlan -Online`.
5. `Invoke-KNATDRAGroupMove` receives ShouldProcess approval.

KNAT does not pass `IgnoreCertificateErrors`, collect alternate credentials, retry a move,
or attempt automatic rollback. Moves run sequentially. A completed vendor call is followed
by bounded `Get-DRAGroup` verification against the expected distinguished name.

## CSV

Required columns are `distinguishedName` and either `TargetContainer` or `MoveToOU`.
Optional columns are `Domain`, `Ticket`, and `Reason`. Target containers must be full OU
distinguished names in the same DNS domain as the source group. Effective KNAT target-count
limits and warning thresholds are applied during validation.

See `Examples\DRA\MoveToOU_Grps.csv` for a synthetic template.

## Workflow

```powershell
Import-Module '.\Source\KNAT\KNAT.psd1' -Force

$configuration = Get-KNATConfiguration
$plan = Import-KNATDRAGroupMovePlan -Path '.\MoveToOU_Grps.csv'
$offline = Test-KNATDRAGroupMovePlan -Plan $plan -Configuration $configuration
$offline.Items | Select-Object RowNumber, DistinguishedName, TargetContainer, IsValid, IsNoOp, ValidationErrors

# After authorized configuration enables DRA and the separate group-move gate:
$online = Test-KNATDRAGroupMovePlan -Plan $plan -Online -Configuration $configuration
$online | Select-Object ValidationMode, RowCount, InvalidCount, EligibleCount, ReadyForExecution

# Preview ShouldProcess behavior without submitting a move:
Invoke-KNATDRAGroupMove -Plan $online -Configuration $configuration -WhatIf

# Live execution requires explicit confirmation because ConfirmImpact is High:
Invoke-KNATDRAGroupMove -Plan $online -Configuration $configuration -Confirm
```

Review the effective endpoints, installed module version, DRA powers, CSV contents, ticket,
reason, and organizational handling requirements before enabling the state-changing gate.
A `SubmissionFailedOrUnknown` or `MovedVerificationFailed` result requires review in DRA and
Active Directory before any follow-on action; KNAT does not resubmit automatically.


## 0.18.0 GUI workflow

When an authorized effective configuration sets `DRA.enabled` to true, the DRA tab exposes the controlled group-move panel. The operator selects a local CSV file, imports it for structural review, supplies required ticket and reason values, and chooses offline or read-only online validation. Actual execution remains unavailable unless `DRA.allowGroupMove` is also true and the plan is online-ready.

After online validation, KNAT displays a plan-specific phrase in the form `MOVE <count> GROUPS <plan-prefix>`. Actual execution requires an exact case-sensitive match and a final warning prompt. `Preview -WhatIf` produces per-row WhatIf results without submission. After a submitted batch, the operation identifier can be refreshed through KNAT's local operation, progress, and result records. Shared result export writes only to an operator-selected local JSON or CSV file.

Changing the selected path, ticket, or reason after validation invalidates GUI preview and execution readiness; re-import or revalidate before proceeding.
