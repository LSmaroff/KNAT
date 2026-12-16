# Build

Release automation is not implemented yet. This source snapshot was packaged after
static checks, file-inventory generation, and ZIP CRC validation.


Version 0.3.1 is a corrective release for the Win32_OperatingSystem property selection used by local and remote operating-system inventory.

Version 0.6.0 adds Blocks 41 through 44. Validate with the cumulative self-test and optional Pester 3.4.0 suite before operational use.

Version 0.6.1 corrects Native LDAP report hangs with explicit bind and request timeouts. Validate with the cumulative self-test and optional Pester 3.4.0 suite before operational use.

Version 0.7.1 retains Blocks 45 through 48 and corrects empty Windows Update hotfix handling under strict mode. These commands are read-only; update applicability and compliance are not evaluated. Validate with the cumulative self-test and optional Pester 3.4.0 suite before operational use.

Version 0.8.0 adds Blocks 49 through 52 for read-only endpoint-security health, Windows baseline evidence, consolidated assessment, and local CSV or JSON reporting. Validate with the cumulative self-test and optional Pester 3.4.0 suite before operational use.

Version 0.8.1 corrects health-report UNC and mapped-network path enforcement and
avoids the obsolete CSV `NoTypeInformation` warning on PowerShell 7. Validate with
the cumulative self-test and optional Pester 3.4.0 suite before operational use.

Version 0.8.2 corrects cumulative self-test version derivation, isolates tests
from previously loaded KNAT versions, and hardens network-path prefix checks. Validate
with the cumulative self-test and optional Pester 3.4.0 suite before operational use.

Version 0.8.3 corrects the Pester UNC-path regression fixture by using the same
explicit inline UNC literal already exercised by the cumulative self-test and by
asserting its two leading backslash characters. Production path validation is
unchanged. Validate with the cumulative self-test and optional Pester 3.4.0 suite
before operational use.

Version 0.8.4 replaces Pester 3.4.0 `Should Throw` checks for prohibited health-report
paths with explicit exception capture inside the imported module session state.
Production report export and path validation are unchanged. Validate with the
cumulative self-test and optional Pester 3.4.0 suite before operational use.


Version 0.9.0 adds Blocks 53 through 56 for the WPF GUI foundation. Validate the
full cumulative self-test, Pester 3.4.0 suite, and `Start-KNAT -Mode Gui -NoGuiShow`
before opening the interface on an authorized Windows workstation. The isolated
build environment cannot execute PowerShell or render WPF.

Version 0.9.1 corrects the health Pester suite's stale imported-module version
assertion by deriving the expected version from the module manifest. Production
behavior is unchanged. Validate with the cumulative self-test, Pester 3.4.0 suite,
and `Start-KNAT -Mode Gui -NoGuiShow` before operational use.

Version 0.10.0 adds Blocks 57 through 60 for GUI workspace navigation, bounded directory
search, structured result views, session history, and local JSON or CSV export. Validate
with the cumulative self-test, optional Pester suite, GUI readiness check, and an
interactive Windows GUI smoke test.

Version 0.11.0 adds Blocks 61 through 64 for GUI directory response normalization,
object detail lookup, membership/member enumeration, and user/computer membership
comparison. Validate with the cumulative self-test, optional Pester suite, GUI readiness
check, and an interactive Windows GUI smoke test. These workflows remain bounded and
read-only.


Version 0.12.0 adds Blocks 65 through 68 for bounded GUI organizational-unit and
account reporting, administrative-account and organizational-mailbox discovery, and
confirmed local-only DRA handoff artifacts. Validate the cumulative self-test, optional
Pester suite, GUI readiness check, and an interactive Windows GUI smoke test. The DRA
workspace does not submit requests or modify Active Directory.


Version 0.13.0 adds Blocks 69 through 72 for one-target GUI endpoint inventory across
core, operational, network, device, and event evidence. Validate the cumulative self-test,
optional Pester suite, GUI readiness check, and an interactive Windows GUI smoke test.

Version 0.14.0 adds Blocks 73 through 76 for selectable GUI health evidence, validated
thresholds and hot-fix bounds, opt-in management-server details, and local CSV or JSON
health reporting. Validate the cumulative self-test, optional Pester suite, GUI readiness
check, and an interactive Windows GUI smoke test. Health actions remain read-only.


Version 0.16.0 adds Blocks 81 through 84. DRA is parked in shipped configuration,
startup performs no DRA discovery or installation prompt, and the source remains available
for later controlled reactivation. The release adds local diagnostics, manifest-file
integrity inspection, local support-bundle ZIP export, and a GUI Diagnostics workspace.
Validate minimal and opt-in support bundles only with non-sensitive test data.

Version 0.15.0 adds Blocks 77 through 80 for optional DRA PowerShell Extension discovery,
read-only DRA object queries, and a user-confirmed local installer launch. Build and test
systems do not require DRA: provider tests use synthetic commands and make no server call.
For an authorized integration smoke test, install the matching vendor DRA client extensions,
run `Get-KNATDRAProvider -Import`, and perform a read-only query against a synthetic or
approved test object before operational use.


Version 0.18.0 adds Blocks 89 through 92 for a disabled-by-default guarded GUI adapter over the DRA group-move foundation. Validate cumulative self-tests, the 134-test Pester suite, `Start-KNAT -Mode Gui -NoGuiShow`, and an interactive Windows WPF smoke test. Vendor DRA integration must be tested only in an authorized environment; the isolated build workspace cannot render WPF or execute PowerShell.

Version 0.19.0 adds Blocks 93 through 96 for the read-only GUI Operations workspace. Validate cumulative self-tests (170 PASS messages), the 156-test Pester suite, `Start-KNAT -Mode Gui -NoGuiShow` in Windows PowerShell 5.1 and PowerShell 7, and an interactive smoke test that lists and inspects synthetic local operation records. Regenerate the manifest `FileList` from the files below `Source\KNAT` in ordinal order, keep CRLF line endings without a byte-order mark for every package file except `foundation-file-inventory.json` (LF), and regenerate the inventory last.

Version 0.20.0 moves GUI actions to a background runspace and reworks the window layout without changing any public command, configuration key, or DRA default. Validate cumulative self-tests (170 PASS messages), the 177-test Pester suite, `Start-KNAT -Mode Gui -NoGuiShow` in Windows PowerShell 5.1 and PowerShell 7, and an interactive smoke test that runs, cancels, and rejects actions while the window stays responsive. Packaging conventions are unchanged.

Version 0.21.0 restyles the WPF window and adds keyboard, copy, and recent-target conveniences without changing any public command, configuration key, action, or DRA default. Validate cumulative self-tests (170 PASS messages), the 177-test Pester suite, `Start-KNAT -Mode Gui -NoGuiShow` in Windows PowerShell 5.1 and PowerShell 7, and the window states listed in `Documentation\UI-DESIGN-GUIDE.md` at the display scales in use. Packaging conventions are unchanged.

Version 0.21.1 is a code-review hotfix for 0.21.0. It changes no public command name, configuration key, or DRA default, and the module still exports 60 commands. Validate cumulative self-tests (170 PASS messages), the 468-test Pester suite, `Start-KNAT -Mode Gui -NoGuiShow` in Windows PowerShell 5.1 and PowerShell 7, and an interactive smoke test of each tab. The manifest `FileList` gained the new private helper files, so regenerate it from the files below `Source\KNAT` in ordinal order, update `PSData.ReleaseNotes`, keep CRLF line endings without a byte-order mark for every package file except `foundation-file-inventory.json` (LF), and regenerate the inventory last.

Version 0.22.0 adds the disabled-by-default Tanium Gateway client: 9 new commands (69 exported), the `Tanium.api` configuration section, and the parked Tanium tab. Validate cumulative self-tests (171 PASS messages), the 746-test Pester suite, `Start-KNAT -Mode Gui -NoGuiShow` in Windows PowerShell 5.1 and PowerShell 7, and the Tanium tab parked and open. Tanium itself can only be validated with `Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1` on an authorized workstation against a real Tanium Server; no automated test contacts one. The manifest `FileList` gained the files under `Source\KNAT\Private\Tanium`, `Source\KNAT\Public\Tanium`, and the two Tanium GUI helpers.

Version 0.23.0 adds the endpoint workspace: 4 new commands (73 exported), the `Identity.administrativeAccountSuffixes` setting, remote fixes for admin accounts, and the "Indigo Beacon" window with the command bar, action tiles, gauges and grouped results. Validate cumulative self-tests (171 PASS messages), the 911-test Pester suite, `Start-KNAT -Mode Gui -NoGuiShow` in Windows PowerShell 5.1 and PowerShell 7, and the window against `Documentation\UI-DESIGN-GUIDE.md`. The fixes can only be validated on authorized computers; no automated test restarts, shuts down, logs off or changes a computer. The manifest `FileList` gained the files under `Source\KNAT\Private\Endpoint`, `Source\KNAT\Public\Endpoint`, the new identity helpers, and `Private\UI\Start-KNATElevatedRelaunch.ps1`.

Version 0.23.1 fixes what the first NIPR field test found (ConfigMgr over PowerShell remoting, the Tanium token on a normal account, automatic Active Directory domain) and adds the Quick fixes tile. It exports the same 73 commands. Validate cumulative self-tests (171 PASS messages), the 925-test Pester suite elevated and once more from a normal (not elevated) token, `Start-KNAT -Mode Gui -NoGuiShow` in both hosts, and the field test on NIPR. The manifest `FileList` gained `Private\Directory\Get-KNATAutomaticADDomain.ps1` and `Private\Endpoint\Invoke-KNATEndpointRemoteCommand.ps1`.

Version 0.24.0 (in progress) adds the admin tools from the original feature plan and exports 88
commands. Validate the self-tests, the Pester suite in both hosts (elevated and with a normal
token), `Start-KNAT -Mode Gui -NoGuiShow`, and on NIPR: uninstall, update install from the
catalog, a script run on the target and locally, file copy, GPResult, and recovery keys.
