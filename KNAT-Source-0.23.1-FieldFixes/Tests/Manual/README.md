# Manual Tests

The scripts in this folder contact real systems. The Pester suite (`Tests\Unit`) and the
self-tests never run them. Run one only on an authorized workstation, against a server you
are allowed to query.

## Invoke-KNATFieldTest.ps1 (temporary, 0.23.0)

One script that runs the checks only a NIPR workstation can answer for 0.23.0, and writes one
report to send back. It will be removed when the open questions are answered.

Run it from the package root. With no parameters it runs the safe local stages (Environment,
Identity, Endpoint for this computer, and Build, which takes several minutes):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Manual\Invoke-KNATFieldTest.ps1
```

To see what a run would do without doing it, add `-PlanOnly`.

| Stage | What it does | Needs |
|---|---|---|
| `Environment` | PowerShell, language mode, execution policy, fonts, display scaling, local services | nothing |
| `Identity` | How KNAT sees the account: admin suffix, elevation, whether admin features are on | nothing |
| `Endpoint` | Connect overview and signed-in users, with the Active Directory name and title | `-TestComputer` to also read a remote computer |
| `Build` | Pester suite, self-tests, launcher check | nothing; several minutes |
| `Fixes` | On the test computer: each fix that does not interrupt a user, with `-WhatIf` and then for real; two refusals that must hold | `-TestComputer`, an elevated admin account |
| `Disruptive` | On the test computer, only what you name: `-TestProcessName` (end process), `-PickLogOffUser` (log off a user you pick from the signed-in list) or `-LogOffUserName` (the Windows user name, which a smart card sign-in also has), `-IncludeRestart` (restart, after typing a confirmation) | `-TestComputer`, an elevated admin account |
| `Console` | Opens the remote PowerShell window | `-TestComputer`, an elevated admin account |
| `Tanium` | The Tanium smoke test, then the name-filter check and a known group membership (`-TaniumKnownGroup`) | `-TaniumServerUrl`; `-TaniumCertificateThumbprint` when CAC is enforced |
| `Gui` | Opens the window, then lists what to look at | add `-Interactive` to type the answers |

`-All` runs every stage except `Disruptive`. Stages that lack what they need are skipped and say so.

Suggested runs:

```powershell
# 1. On your normal account: the safe stages.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Manual\Invoke-KNATFieldTest.ps1

# 2. On your admin account, in PowerShell started as administrator, against a test computer:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Manual\Invoke-KNATFieldTest.ps1 -Stage Identity,Endpoint,Fixes,Console,Gui -TestComputer WKS-TEST-01 -Interactive

# 3. The disruptive fixes, on a test computer whose user knows:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Manual\Invoke-KNATFieldTest.ps1 -Stage Disruptive -TestComputer WKS-TEST-01 -TestProcessName notepad.exe -PickLogOffUser -IncludeRestart -Interactive

# 4. Tanium (asks for the API token with hidden input; paste it with Ctrl+V or a right-click,
#    or press Enter on the empty prompt to use the token you copied to the clipboard):
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Manual\Invoke-KNATFieldTest.ps1 -Stage Tanium -TaniumServerUrl https://tanium.example.mil -TaniumCertificateThumbprint <thumbprint> -TaniumKnownGroup "<a group this PC is in>" -Interactive
```

Safety:

- Nothing is changed on the computer the script runs on. `Fixes` and `Disruptive` act on
  `-TestComputer` only. The one call that names this computer is a restart with `-WhatIf`, which
  checks that KNAT refuses it.
- The disruptive fixes run without `-Force`, so when someone is signed in KNAT itself names them
  and asks. A restart also needs `RESTART <computer>` typed first. Shut down is not tested.
- The fixes need an elevated admin account. On any other session those stages are skipped, and
  the script checks that KNAT refuses.

Output goes to `-OutputRoot` (default `%TEMP%\KnatFieldTest`), which must be outside
`Documents\KNAT` and outside the package:

- `knat-fieldtest-<time>.txt`: the full report, for you.
- `knat-fieldtest-<time>-share.txt`: the same with computer, user and directory names, DoD IDs,
  serial numbers and certificate thumbprints replaced. Read it, then send this one.
- `knat-fieldtest-<time>.json`: the raw records.

No report contains a Tanium API token.

## Invoke-KNATTaniumSmokeTest.ps1

Checks the 0.22.0 Tanium Gateway commands against a real Tanium Server, read-only, and
confirms the items in `Documentation\TANIUM-GATEWAY.md` section 15 that only a real server
can answer: whether Tanium stores short names or FQDNs, whether name matching is
case-sensitive, which Gateway fields and options the server supports, and how the smart-card
certificate behaves.

Before running it:

- Get a Tanium API token bound to a read-only persona (see `Documentation\TANIUM-GATEWAY.md`
  section 14). The script asks for it with hidden input when `-ApiToken` is omitted, and
  never writes it to disk.
- Choose an empty local folder outside `Documents\KNAT` and outside the KNAT source tree for
  `-OperationRoot`. Operation records and the text report go there.
- If the server enforces CAC/PIV, insert the card and pass `-ClientCertificateMode SmartCard`.
  When more than one certificate qualifies, run `Get-KNATTaniumClientCertificate` and pass
  `-ClientCertificateThumbprint`. Note whether a PIN prompt appears, and how often.

```powershell
.\Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1 -ServerUrl https://tanium.example.mil -OperationRoot C:\Temp\KnatTaniumSmoke -AcknowledgeTaniumContact -ClientCertificateMode SmartCard -ClientCertificateThumbprint <thumbprint>
```

Steps 1 to 7 only read. Step 8 asks one live question of the test computer, and runs only
with `-IncludeLiveQuestion` and a typed `YES`; the endpoint runs the sensor, and the question
appears in the Tanium Console's question history.

The script prints PASS, FAIL or INFO for each step and writes `tanium-smoke-<time>.txt` to
the operation root. The report names the certificate subject, the Tanium user and persona,
and the test computer, so treat it as internal. It never contains the token.
