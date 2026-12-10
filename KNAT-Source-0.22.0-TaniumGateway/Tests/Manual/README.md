# Manual Tests

The scripts in this folder contact real systems. The Pester suite (`Tests\Unit`) and the
self-tests never run them. Run one only on an authorized workstation, against a server you
are allowed to query.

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
