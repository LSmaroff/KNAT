# Optional Pester Tests

These tests use Pester 3-compatible assertion syntax because Windows includes
Pester 3.4.0 in the target environment. They remain optional; KNAT does not depend
on Pester at runtime.

Run:

```powershell
Invoke-Pester -Path .\Tests\Unit
```

- `Health.Tests.ps1` validates synthetic endpoint, ConfigMgr, Tanium, and Windows Update status transformations.

- `Gui.Tests.ps1` validates XAML controls, GUI readiness, bounded read-only command wiring,
  nested directory response normalization, local export restrictions, and absence of
  Active Directory mutation commands.

- `GuiDRAGroupMove.Tests.ps1` validates the parked DRA group-move workspace: its controls,
  plan-specific case-sensitive confirmation text, preview statuses, and guarded wiring.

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


Version 0.16.0 adds local diagnostic/support-bundle coverage and verifies that DRA is parked
in shipped configuration without startup provider discovery or installer prompting.
