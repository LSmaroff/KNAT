# Optional Pester Tests

These tests use Pester 3-compatible assertion syntax because Windows includes
Pester 3.4.0 in the target environment. They remain optional; KNAT does not depend
on Pester at runtime.

Run:

```powershell
Invoke-Pester -Path .\Tests\Unit
```

Unit tests must not read or write the operator's `Documents\KNAT` folder (configuration,
`knat.last-valid.json`, application logs, or operation records). Pass `$TestDrive`
configuration and log paths, or use `Mock -ModuleName KNAT Get-KNATDataRoot { $TestDrive }`.
With Pester 3.4.0, a mock declared inside an `It` belongs to the enclosing `Context` and
leaks into the later `It` blocks of that `Context`, so give each mocked test its own `Context`.

- `Health.Tests.ps1` validates synthetic endpoint, ConfigMgr, Tanium, and Windows Update status transformations.

- `Application.Tests.ps1` validates command-line and GUI session lifecycle logging, including
  GUI session failures.

- `Launcher.Tests.ps1` validates development and installed resolution, bracketed install
  folders (including refusal when the bracket wildcard matches another module folder), and
  malformed active-version pointers.

- `SharedHelpers.Tests.ps1` validates CSV formula neutralization (`ConvertTo-KNATCsvSafeValue`)
  and shared reads of a file that another handle is still writing (`Read-KNATSharedTextFile`).

- `Directory.Tests.ps1` builds genuine `System.DirectoryServices.Protocols` search results
  offline (see `Documentation\DEVELOPMENT.md`, 0.21.1) and checks the exact enabled and
  disabled polarity of generated LDAP filters. Nothing contacts a domain controller.

- `Gui.Tests.ps1` validates XAML controls, GUI readiness, bounded read-only command wiring,
  nested directory response normalization, local export restrictions, and absence of
  Active Directory mutation commands. Since 0.21.1 it also covers CSV formula neutralization
  and stable nested-value export, collector-warning notices, DRA parameter date text, and
  GUI-mode validation that uses only test-drive paths and loads only shipped defaults.

- `GuiDRAGroupMove.Tests.ps1` validates the parked DRA group-move workspace: its controls,
  plan-specific case-sensitive confirmation text, preview statuses, and guarded wiring.
  Since 0.21.1 it drives the real group-move handlers with real WPF controls that are never
  shown: path binding, import and validation races, required ticket and reason, idle gating,
  preview readiness, and plan-level reasons. DRA cmdlets are mocked; nothing contacts DRA.

- `GuiOperationHistory.Tests.ps1` validates the read-only Operations tab: controls and wiring,
  that row selection reads nothing, row-limit, filter, and operation-ID validation, local-folder
  rejection (including a mocked mapped-network drive), zero, one, many, and malformed history,
  failed-target sampling that ignores cancelled, skipped, and declined rows, partial stored
  errors, progress and result tailing, and shared view and export integration.

- `GuiResponsiveWorkspace.Tests.ps1` validates the 0.20.0 background action worker (start,
  busy rejection, cancel within five seconds, reuse), the work envelope and failure rows,
  Table display rows (arrays, nested objects, byte arrays, long text, column union), the
  splitter, progress, and cancel markup, accessible names, Enter-to-run mapping to read-only
  buttons only, non-cancellable write actions, and the DRA validation generation guard.
  Since 0.21.1 it also covers the `$completeAction` failure and rendering paths (taken out
  with the PowerShell parser and run under strict mode), a real worker with a broken module,
  busy-worker release in-process and in a child process (PowerShell must exit), per-call
  `-NotCancellable` checks through the syntax tree, the Closing and Esc handlers,
  `$requestCancel`, `$fillRecentMenu`, and XAML accessibility checks (one loads the window
  without showing it).


Version 0.16.0 adds local diagnostic/support-bundle coverage and verifies that DRA is parked
in shipped configuration without startup provider discovery or installer prompting.
