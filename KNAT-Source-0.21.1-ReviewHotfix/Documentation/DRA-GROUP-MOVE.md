# DRA group-move foundation

Version 0.17.0 adds a command-line foundation for importing, validating, and executing
approved group moves through installed DRA PowerShell Extensions. The feature remains
parked in the shipped configuration.

## Safety gates

Execution requires all of the following:

1. `DRA.enabled` is the Boolean value `true` in effective configuration.
2. `DRA.allowGroupMove` is separately set to the Boolean value `true`.
3. The installed DRA read commands and `Move-DRAGroup` pass runtime parameter checks.
4. The plan passes `Test-KNATDRAGroupMovePlan -Online`.
5. `Invoke-KNATDRAGroupMove` receives ShouldProcess approval.

A gate opens only for the Boolean value `true`. Text such as `"true"` or `"false"`, a number,
or a missing value keeps the gate closed. The same rule applies to `DRA.enabled` for
read-only DRA queries and to the plan's `ReadyForExecution` value. `Safety.confirmOncePerBatch`
replaces the per-row prompts with one batch prompt only when it is the Boolean value `true`.

`Invoke-KNATDRAGroupMove` repeats the online validation immediately before the first move.
When that validation fails, the error names the first three row errors, for example
`DRA group-move preflight failed. Row 2: Source group lookup failed. ...`.

KNAT does not pass `IgnoreCertificateErrors`, collect alternate credentials, retry a move,
or attempt automatic rollback. Moves run sequentially. A completed vendor call is followed
by bounded `Get-DRAGroup` verification against the expected distinguished name.

## CSV

Required columns are `distinguishedName` and either `TargetContainer` or `MoveToOU`.
Optional columns are `Domain`, `Ticket`, and `Reason`. Target containers must be full OU
distinguished names in the same DNS domain as the source group. Effective KNAT target-count
limits and warning thresholds are applied during validation.

`RowNumber` is the file line on which a row starts, so it matches the line an editor shows
even when the file has a `#TYPE` line, blank lines, or quoted values that span several lines.
Duplicate-row messages such as `Source group duplicates CSV row 3.` use the same numbers.

See `Examples\DRA\MoveToOU_Grps.csv` for a synthetic template.

## Online validation

Online validation looks up each source group and target OU through read-only DRA queries.
If both lookups for one row fail, DRA is probably unavailable: KNAT does not query DRA for
the remaining rows and marks each of them
`Online lookup skipped because both DRA lookups failed for row <n>.` Validate again when DRA
is available. A row whose source group alone is not found does not stop the lookups for later
rows.

Since 0.21.1, each plan item carries `ImportValidationErrors`: the CSV structure errors that
`Import-KNATDRAGroupMovePlan` found, such as a duplicate row. `Test-KNATDRAGroupMovePlan`
carries only those errors forward. Running it again on a plan that was already validated
checks every row again, so a row whose online lookup failed can pass once DRA resolves it,
while import errors stay. When `-Ticket` and `-Reason` are not given, the ticket and reason
already on the plan are kept; `Invoke-KNATDRAGroupMove` relies on this when it re-validates
the plan before it submits anything.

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

## Stopping a batch, failures, and interruptions

Before each `Move-DRAGroup` call, KNAT writes a progress record that names the row with the
message `Submitting Move-DRAGroup.`

To stop a running batch, request a stop from a second PowerShell session. Add the same
`-OperationRoot` to both commands when the batch uses a custom operation root.

```powershell
Get-KNATOperation -FunctionName Invoke-KNATDRAGroupMove -Status Running |
    Select-Object OperationId, StartTime, TargetCount, CompletedCount
Stop-KNATOperation -OperationId '<OperationId of the batch to stop>'
```

KNAT reads the stop request only between rows, never during a submission or its verification.
The row in progress finishes and keeps its recorded outcome. Every later row is recorded as
`Cancelled` with `Submitted` set to false and a `NotSubmittedReason`; it is not submitted. The
operation ends as `Cancelled`, and `CancelledCount` counts the cancelled rows.

After the first `SubmissionFailedOrUnknown` row, KNAT submits no further rows in that batch:
the move may or may not have been applied, and DRA may be unavailable. Each remaining row is
recorded as `NotSubmitted` with `Submitted` set to false and a `NotSubmittedReason`, and is
counted in `SkippedCount`. The operation ends as `CompletedWithErrors`. Review the failed row
in DRA and Active Directory, then import and validate a new plan for the rows that were not
submitted. A `MovedVerificationFailed` row does not stop the batch, because DRA accepted that
move.

If the batch is interrupted (Ctrl+C) or ends on an unexpected error, KNAT records the row that
was in progress with error code `KNAT_DRA_MOVE_INTERRUPTED` and `Interrupted` set to true in
its data: as `SubmissionFailedOrUnknown` with `Submitted` set to `Unknown` when the vendor call
had not returned, or as `MovedVerificationFailed` when the call had returned and verification
was in progress. The operation record is closed as `Interrupted` with an end time, and the
progress record ends as `Failed` with the message
`DRA group-move operation was interrupted before completion.` Rows after it were not
submitted and are not recorded. If the PowerShell process itself ends, for example because it
is terminated, KNAT cannot write these records: the operation record keeps its `Running`
status, and the last progress record names the row that was being submitted.

## 0.18.0 GUI workflow

When an authorized effective configuration sets `DRA.enabled` to true, the DRA tab exposes the controlled group-move panel. The operator selects a local CSV file, imports it for structural review, supplies required ticket and reason values, and chooses offline or read-only online validation. Actual execution remains unavailable unless `DRA.allowGroupMove` is also true and the plan is online-ready.

After online validation, KNAT displays a plan-specific phrase in the form `MOVE <count> GROUPS <plan-prefix>`. Actual execution requires an exact case-sensitive match and a final warning prompt. `Preview -WhatIf` produces per-row WhatIf results without submission. After a submitted batch, the operation identifier can be refreshed through KNAT's local operation, progress, and result records. Shared result export writes only to an operator-selected local JSON or CSV file.

Since 0.21.1, once the operator confirms, the GUI counts the plan as submitted and clears the typed phrase before the batch goes to the background worker. Execute, Preview, and Validate stay off for that plan whatever the outcome, including a failed run or a worker that never started; import and validate the plan again before another execution. Execution started from the GUI cannot be cancelled from the GUI. The stop after a `SubmissionFailedOrUnknown` row is part of `Invoke-KNATDRAGroupMove`, so it applies to GUI batches as well.

Changing the selected path, ticket, or reason after validation invalidates GUI preview and execution readiness; re-import or revalidate before proceeding.
