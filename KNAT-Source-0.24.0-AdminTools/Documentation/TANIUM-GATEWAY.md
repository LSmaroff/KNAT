# KNAT 0.22.0 Tanium Gateway integration - design of record

Status: design of record for KNAT 0.22.0 ("Tanium Gateway"). It replaces the draft
`Tanium-API-Design-DRAFT.md` and applies the owner decisions and every reviewer correction
listed in that draft (see section 17 for the item-by-item record). Sections 13 and 14 are the
operator and Tanium-administrator guide and ship with the package.

Baseline: KNAT 0.21.1 (60 exported commands, 8 workspace tabs, no HTTP client, no credential
handling). 0.22.0 adds 9 exported commands (69 in total), a 9th workspace tab, and the first
network API client in KNAT.

## 0. Evidence labels

- `[GW p.N]` Tanium Gateway User Guide 2026H2, version 1.43 (19 November 2026), page N, read
  from the official PDF. Section titles are given where they help to find the text.
- `[MS]` Microsoft documentation (Invoke-WebRequest, ConvertTo-Json, .NET TLS guidance).
- `[KNAT]` read from the KNAT 0.21.1 / 0.22.0 source tree.
- `[Inferred]` a conclusion from documented facts or from general GraphQL or .NET behavior. Not
  stated by Tanium.
- `[Unverified - check on NIPR]` cannot be confirmed without the real Tanium Server. Each such
  item is repeated in section 15.

Nothing in this document comes from developer.tanium.com pages that need a sign-in.

---

## 1. Owner decisions (final)

1. **Tanium Gateway (GraphQL) only.** `POST https://<TaniumServer>/plugin/products/gateway/graphql`
   with the header `session: token-...`. No Platform REST (`/api/v2`) fallback, no SOAP, no
   username/password sign-in.
2. **One release, 0.22.0, with all four features:**
   - connection test, and endpoint lookup by computer name (cached TDS data);
   - installed applications for one computer (cached TDS data);
   - computer groups: list them, and find which groups one computer is in;
   - live questions (endpoints run a sensor), behind their own gate
     `Tanium.api.allowLiveQuestions` (shipped false), a sensor allow-list (shipped empty), a target
     cap of 25, ConfirmImpact High, recorded as a distinct operation category, and not cancellable
     once issued (only the waiting is).
3. **API token.** Entered per session as a SecureString. Never in configuration JSON, never
   logged. Optional "remember" with Windows DPAPI (CurrentUser) behind
   `Tanium.api.allowTokenPersistence` (shipped false), stored under
   `%LOCALAPPDATA%\KNAT\Secrets`, excluded from support bundles, with a command and a GUI button
   to forget it.
4. **CAC/PIV environment.** On-premises Tanium with smart-card enforcement. KNAT can present the
   operator's smart-card client certificate (`Tanium.api.clientCertificateMode` = `SmartCard`).
   Windows shows the PIN prompt itself. This cannot be tested on the development PC and is stated
   as unverified (section 15).
5. The API gate needs **both** `Tanium.enabled` and `Tanium.api.enabled` to be the Boolean value
   true. `Tanium.api.enabled` ships false.
6. No `.adw` / `PrivilegedOperationsAllowed` requirement. Tanium RBAC on the token's persona and
   KNAT's own gates are the controls.
7. Primary user and last logged-in user are opt-in (like "Include Tanium server names"). IP and
   MAC addresses are shown by default. KNAT never requests `silentUninstallString` or computer
   group `expression`.
8. GUI: a 9th workspace tab "Tanium", shown as "Tanium (Parked)" and disabled while the gate is
   closed (the DRA pattern).
9. No server-side mutation, ever. KNAT sends only its own constant `query` documents.

---

## 2. Tanium Gateway facts this design relies on

| Fact | Source |
|---|---|
| Root endpoint `https://<server>/plugin/products/gateway/graphql`, `POST`, JSON body `{"query": ..., "variables": ...}` | [GW p.22 "Root endpoint", "Example cURL syntax"] |
| Header `session: token-<hex>` (the `token-` prefix is part of the value) and `Content-Type: application/json` | [GW p.22] |
| The Insomnia setup tells the user to set the URL to "the Tanium Server URL" | [GW p.656] |
| The requirements table writes the URL as `<taniumModuleServerURL>/plugin/products/gateway/graphql`; maximum payload size for requests and responses is 10 MB | [GW p.39 "API access"] |
| API tokens are the recommended credential; session IDs time out after five minutes of inactivity | [GW p.21 "Authentication"] |
| "Gateway has no specific rate limits." | [GW p.21] |
| By default Gateway relays queries to TDS, which continuously collects results for all registered sensors, so results exist for online and offline endpoints. Queries can optionally go to the Tanium Server for live results from online endpoints. | [GW p.15-16 "Gateway topology"] |
| Relay paging: `first`/`after`, `pageInfo { hasNextPage endCursor }`, `totalRecords` on some connections | [GW p.22-24 "Pagination"] |
| Cursors are valid only for the query that returned them, generally for five minutes after their most recent use | [GW p.23 "Cursors"] |
| Start with 100 records per page | [GW p.60 note under "ResourceExhausted"] |
| Variable type names `Cursor` (`$cursor: Cursor`) and `EndpointFieldFilter` (`$filter: EndpointFieldFilter`) | [GW p.22-24 examples; GW p.628 `exampleFilterDelimitedValues`] |
| Enum values are passed unquoted in query text, or as JSON strings in variables (`"op": "MATCHES"`, `"fieldfilterop": "GTE"`) | [GW p.58-59 "Issue: error message for enumerated value"; GW p.28; GW p.628] |
| Filter operators: CONTAINS, ENDS_WITH, EQ (default), GT, GTE, LT, LTE, MATCHES (Perl regex), READ_AFTER, STARTS_WITH, UPDATED_AFTER; `negated`; `any` (OR when true) | [GW p.562-563 "Reference: Filter syntax"] |
| The prose on compound filters says "If the `or` argument is given with a true value"; the reference and the example variables use `any` | [GW p.28] vs [GW p.562-563, p.628] - see section 15 |
| `memberOf: {name: ...}` filters endpoints by computer-group membership | [GW p.53, p.94-96, p.562] |
| Field filter on `installedApplications(filter: {path, value})` | [GW p.29-30 "Field filters"] |
| Installed applications fields `name version uninstallable silentUninstallString` | [GW p.107] |
| Endpoint fields used here: `id computerID name domainName serialNumber manufacturer model ipAddress macAddresses isVirtual isEncrypted chassisType eidFirstSeen eidLastSeen os { name platform generation } primaryUser { email } lastLoggedInUser` | [GW p.59-60, p.77-78, p.106-107, p.27] |
| Fields that use the `eid` element need Interact 2.9 or later | [GW p.49] |
| `now` and `currentUserContext { user { id username displayName } persona { id name } }`; a null persona id means the default persona | [GW p.64] |
| `computerGroup(ref: {name: $name})` with `$name: String!`; `computerGroups(first:)`; fields `id name type filterEnabled managementRightsEnabled contentSet { name }` | [GW p.337-340] |
| The `computerGroups` name filter (`nameOp`) is "1.2 - experimental (release candidate)" | [GW p.341] |
| Live data: `endpoints(source: {ts: {expectedCount: ..., stableWaitTime: ...}})` | [GW p.64-65, p.70, p.25-26] |
| `refresh: <collectionInfo.startCursor>` re-reads the same ongoing collection; a new query without refresh "does not take advantage of the ongoing effort" | [GW p.25-26 "Refreshing collections"; GW p.663-665] |
| `collectionInfo { active contributedTotal expectedTotal respondedPercentage respondedTotal startCursor success }` | [GW p.664-665] |
| `collectionInfo.question.id` exists but is "1.2 - Experimental (Release Candidate)" | [GW p.131] |
| `source: {ts: {maxWaitTime: $maxWaitTime}}` with `$maxWaitTime: Int!` appears in one example; its meaning is not described | [GW p.628] |
| `maxAge` re-evaluates sensors whose cached data is older than the value; very small values cause excessive endpoint load | [GW p.70] |
| `sensorReadings(sensors: [{name: $sensorName}])` with `$sensorName: String!` | [GW p.110-112; GW p.53-54] |
| Errors follow the GraphQL spec; `extensions.code`, `extensions.fieldPath`, `extensions.argumentErrors[].code`; valid portions of a query are returned with the errors | [GW p.50-55] |
| HTTP 401, 403, 500, 502, 503 and the codes `COMPLEXITY_LIMIT_EXCEEDED`, `incompatible_solution`, `insufficient_permissions`, `GRAPHQL_PARSE_FAILED`, `GRAPHQL_VALIDATION_FAILED`, `INVALID_GRAPHQL`, `validation_*` | [GW p.55-58 "Error codes"] |
| A 502 on every request means the Tanium System User Service or Tanium Gateway service is not running on the Module Server | [GW p.49] |
| Responses that are too large return `DOWNSTREAM_SERVICE_ERROR` with "ResourceExhausted" in the message | [GW p.60] |
| 503 under too many simultaneous requests: wait 60 seconds and try again | [GW p.61] |
| Read-only persona recipe ("Create a persona limited to submitting only query requests") | [GW p.44] - wording in section 14.1 |
| The Gateway User role includes Token - Use; `myAPITokens` and `apiTokenGrant` need Token - Use | [GW p.40; GW p.174, p.177] |

Not in the 2026H2 guide and therefore not relied on: the 5000-record server maximum page size, a
documented HTTP status for a missing Gateway, whether username/password sign-in still works
(KNAT does not use it), token alphabet and length.

---

## 3. Scope

### 3.1 In scope for 0.22.0

| Capability | Gateway mechanism | Endpoint load | Gates |
|---|---|---|---|
| Provider state (local) | none | none | none (reports Disabled) |
| Client-certificate discovery (local) | none | none | none |
| Connection test | `now` + `currentUserContext` | none | API gate |
| Endpoint lookup by computer name | `endpoints(filter:)` from TDS | none (cached) | API gate |
| Installed applications for one computer | `endpoints(filter:) { node { installedApplications } }` from TDS | none (cached) | API gate |
| Computer groups: list, exact name | `computerGroups(first, after)`, `computerGroup(ref: {name})` | none | API gate |
| Groups one computer is in | one `endpoints(filter: {filters: [{path: "name"}, {memberOf}]})` per group | none (cached) [Inferred] | API gate |
| Live question | `endpoints(filter:, source: {ts:})` + `refresh` polling | **yes**: the Tanium Server issues a question and endpoints run the sensor [GW p.15-16, p.131] | API gate **and** `allowLiveQuestions` |
| Save / forget the API token (local) | none | none | Save: API gate and `allowTokenPersistence`; Forget: none |

A TDS query does not trigger a new collection; TDS keeps collecting registered sensors on its own
schedule [GW p.16]. KNAT's cached reads therefore add no endpoint load beyond what TDS already
does [Inferred].

### 3.2 Out of scope (no code path)

- Every mutation: actions, scheduled actions, packages, Deploy, Patch, computer-group create or
  delete, `sensorHarvest` (registers a sensor with TDS), API token grant/rotate/revoke, Direct
  Connect, Asset upserts, Threat Response.
- Platform REST `/api/v2`, SOAP, username/password sign-in, session IDs.
- Cached sensor readings (`Get-KNATTaniumSensorReading` in the draft): not one of the four owner
  features.
- `maxAge` on live questions (section 9.5). (`maxWaitTime` is sent since the 0.22.0 feature
  stage, with a fallback; section 9.5.)
- Token expiry lookup through `myAPITokens` (needs Token - Use, and a token row cannot be matched
  to the token in use [GW p.177]).
- Requesting `silentUninstallString`, computer-group `expression`, `collectionInfo.question.id`
  (experimental [GW p.131]).
- Any certificate-validation bypass, CA bundle or thumbprint pin for the **server** certificate.
- Proxy settings. KNAT uses the host's default proxy behavior (section 8.6).

---

## 4. Configuration

### 4.1 Keys added to `Source\KNAT\Config\default.settings.json`

The existing `Tanium.enabled` (shipped true) and `Tanium.displayServerNames` (shipped false) keep
their place. `Tanium.enabled` becomes the first half of the API gate (section 4.3).

```json
"Tanium": {
  "enabled": true,
  "displayServerNames": false,
  "api": {
    "enabled": false,
    "serverUrl": "",
    "requestTimeoutSeconds": 60,
    "pageSize": 100,
    "maximumResults": 500,
    "maximumLookupNames": 25,
    "maximumMembershipGroups": 100,
    "busyRetryCount": 1,
    "busyRetryDelaySeconds": 60,
    "clientCertificateMode": "None",
    "clientCertificateThumbprint": "",
    "allowTokenPersistence": false,
    "allowLiveQuestions": false,
    "liveQuestion": {
      "maximumTargets": 25,
      "sensorAllowList": [],
      "stableWaitSeconds": 10,
      "maximumWaitSeconds": 120,
      "pollIntervalSeconds": 5
    }
  }
}
```

There is no token key, no username/password key, no certificate-bypass key, no proxy key, no
GraphQL path key (the path is the documented constant `/plugin/products/gateway/graphql`
[GW p.22]), no `maxAge` key, no REST fallback key.

`Merge-KNATConfigurationData` already merges nested objects, rejects unknown keys and rejects a
non-object where the default is an object [KNAT Merge-KNATConfigurationData.ps1]. Older user
files without `Tanium.api` stay valid.

### 4.2 Validation (`Private\Configuration\Test-KNATConfigurationData.ps1`)

First, structure: `Tanium.api` and `Tanium.api.liveQuestion` must be dictionaries
(`-is [System.Collections.IDictionary]`); otherwise add `Configuration section 'Tanium.api' must
be an object.` (or `'Tanium.api.liveQuestion'`) and skip every other `Tanium.api` check, so dot
access never touches a missing or non-dictionary value under strict mode.

Boolean table (`-isnot [bool]` is an error, message `<key> must be a Boolean value.`):

- `Tanium.api.enabled`, `Tanium.api.allowTokenPersistence`, `Tanium.api.allowLiveQuestions`

Range table (same TryParse loop as the existing range checks):

| Key | Min | Max | Note |
|---|---|---|---|
| `Tanium.api.requestTimeoutSeconds` | 5 | 300 | same ceiling as `DRA.timeoutSeconds` |
| `Tanium.api.pageSize` | 1 | 500 | Tanium suggests starting at 100 [GW p.60]; KNAT caps at 500 (KNAT choice) |
| `Tanium.api.maximumResults` | 1 | 5000 | |
| `Tanium.api.maximumLookupNames` | 1 | 100 | |
| `Tanium.api.maximumMembershipGroups` | 1 | 500 | one request per group (section 9.4) |
| `Tanium.api.busyRetryCount` | 0 | 2 | |
| `Tanium.api.busyRetryDelaySeconds` | 10 | 120 | Tanium says wait 60 seconds [GW p.61] |
| `Tanium.api.liveQuestion.maximumTargets` | 1 | 25 | the owner's cap; it cannot be raised |
| `Tanium.api.liveQuestion.stableWaitSeconds` | 1 | 120 | |
| `Tanium.api.liveQuestion.maximumWaitSeconds` | 10 | 600 | |
| `Tanium.api.liveQuestion.pollIntervalSeconds` | 2 | 60 | |

Comparison table (existing loop):

- `Tanium.api.pageSize` cannot exceed `Tanium.api.maximumResults`.
- `Tanium.api.liveQuestion.stableWaitSeconds` must be lower than `...maximumWaitSeconds`.
- `Tanium.api.liveQuestion.pollIntervalSeconds` must be lower than `...maximumWaitSeconds`.

Enum table: `Tanium.api.clientCertificateMode` is `None` or `SmartCard`.

Text checks (next to the DRA host checks):

- `Tanium.api.serverUrl` must be a text value; empty is allowed. A non-empty value must be at most
  255 characters and match
  `^https://[A-Za-z0-9](?:[A-Za-z0-9.-]{0,251}[A-Za-z0-9])?(?::(\d{1,5}))?/?$` with a port, when
  given, of 1-65535. Separate messages: `must start with https://` (also for `http://`),
  `must not contain a user name, path, query or fragment`, `must not contain whitespace`,
  `port must be 1 through 65535`. IPv6 literals are not supported (documented).
- `Tanium.api.clientCertificateThumbprint` must be a text value, empty or `^[0-9A-Fa-f]{40}$`
  (spaces are not removed; message says to paste the 40 hexadecimal characters).
- `Tanium.api.liveQuestion.sensorAllowList` must be an array (`IList`) of at most 50 text values,
  each 1-128 characters with no control characters, no duplicates (case-insensitive).

Warnings (not errors, added to the existing `Warnings` list):

- `clientCertificateThumbprint` is set while `clientCertificateMode` is `None`: "is ignored".
- `allowLiveQuestions` is true while `sensorAllowList` is empty: "no live question can be asked".

Usage state that is not a validation error: `api.enabled` true with an empty `serverUrl` is valid
configuration; commands report `KNAT_TANIUM_NOT_CONFIGURED` (as DRA allows an empty restServer).

### 4.3 Gate rule

Every consumer computes the gate with the existing idiom
`($value -is [bool] -and $value)` [KNAT DEVELOPMENT.md, 0.21.1 section]:

- API gate open = `Tanium.enabled` is Boolean true **and** `Tanium.api.enabled` is Boolean true.
- Live questions open = API gate open **and** `Tanium.api.allowLiveQuestions` is Boolean true.
- Token persistence open = API gate open **and** `Tanium.api.allowTokenPersistence` is Boolean
  true.

Configuration is read from the effective configuration (wrapper with `EffectiveConfiguration`, or
the dictionary itself, as `Get-KNATDRAObject` does), through dictionary indexers
(`$effective['Tanium']['api']['enabled']`) in the new Tanium code.

### 4.4 Fail-closed fallback (`Private\Configuration\Import-KNATConfiguration.ps1`)

The reset loop that keeps the DRA gates at their shipped values when the user file is invalid
becomes a list of key paths:

`DRA.enabled`, `DRA.allowInstallPrompt`, `DRA.allowGroupMove`, `Tanium.api.enabled`,
`Tanium.api.allowTokenPersistence`, `Tanium.api.allowLiveQuestions`.

`Tanium.enabled` is not in the list: it ships true, so resetting it could only open half a gate.
The warning text keeps its shape and names the reset keys.

### 4.5 Config README changes (`Source\KNAT\Config\README.md`)

- New section "Tanium Gateway API (0.22.0)" describing every key above, the gate rule, the fail-
  closed fallback, and that a Tanium API token is never a configuration value.
- Replace the credential sentence with: "KNAT never stores credentials in configuration and never
  bypasses certificate validation. A Tanium API token is entered per session; when
  `Tanium.api.allowTokenPersistence` is enabled, the operator may save it encrypted with Windows
  DPAPI for the current user under `%LOCALAPPDATA%\KNAT\Secrets`."
- "Settings that are checked but not applied" becomes the 0.22.0 list: `Tanium.enabled` is now
  applied only as the first half of the Tanium API gate (client health evidence is still collected
  whenever a health check asks for it); `Tanium.displayServerNames` is unchanged (not applied).
  Every new `Tanium.api` key is applied.

---

## 5. Public commands

Nine new exported commands (60 -> 69), files under `Source\KNAT\Public\Tanium\`.

Shared rules for every command:

- `[CmdletBinding()]`, `[OutputType([pscustomobject])]`, comment-based help.
- `-Configuration [object]` (wrapper or dictionary; `Get-KNATConfiguration` when omitted).
- Output objects are `[pscustomobject]` with `SchemaVersion = '1.0'` and a `KNAT.Tanium.*` type
  name inserted at index 0. Dates are `[datetimeoffset]` in UTC.
- Network commands check, in this order and before any network activity or operation record:
  API gate (`KNAT_TANIUM_DISABLED`), live-question gate where relevant, `serverUrl`
  (`KNAT_TANIUM_NOT_CONFIGURED`), parameter validation, token resolution and format, client
  certificate resolution. All of these throw.
- Network commands take `-ApiToken [SecureString]` (optional), `-ClientCertificate
  [System.Security.Cryptography.X509Certificates.X509Certificate2]` (optional), `-TimeoutSeconds
  [ValidateRange(5, 300)][int]` (default `requestTimeoutSeconds`, detected with
  `$PSBoundParameters`), and `-SecretRoot [string]` (absolute local path; default
  `%LOCALAPPDATA%\KNAT\Secrets`; for tests). Commands that record operations also take
  `-OperationRoot [string]`.
- No command has a `[string]` parameter whose name matches `*token*` or `*session*`.
- No hidden module-scope session: there is no Connect/Disconnect pair and no `$script:` token.

### 5.1 Get-KNATTaniumProvider (local, never throws for a closed gate)

Parameters: `-Configuration`, `-SecretRoot`.

Output `KNAT.Tanium.Provider`:

| Property | Meaning |
|---|---|
| `State` | `Disabled`, `NotConfigured` or `Ready` |
| `Reason` | plain text, for example `Tanium.api.enabled is not the Boolean value true.` |
| `TaniumEnabled`, `ApiEnabled`, `GateOpen` | booleans by the gate rule |
| `LiveQuestionsAllowed`, `TokenPersistenceAllowed` | booleans by the gate rule |
| `ServerUrl`, `ServerHost`, `GraphqlUri` | empty when not configured |
| `ClientCertificateMode`, `ClientCertificateThumbprint` | the configured pin or empty |
| `SensorAllowList` | array copy |
| `SavedTokenState` | `None`, `Available`, `IgnoredPersistenceDisabled`, `OtherServer`, `Unreadable` (envelope metadata only, never decrypted) |
| `NetworkActivityPerformed` | always `$false` |

### 5.2 Get-KNATTaniumClientCertificate (local, no gate)

Lists certificates from `Cert:\CurrentUser\My` that KNAT can present. Parameters:
`-Configuration`, `-IncludeIneligible` (switch: also list certificates that fail a check, with the
reasons). Never reads `.PrivateKey` and never calls `GetRSAPrivateKey()`, so no PIN prompt.

Eligible means: `HasPrivateKey` is true; `NotBefore <= now <= NotAfter`; an Enhanced Key Usage
extension that contains `1.3.6.1.5.5.7.3.2` (Client Authentication). A certificate with no EKU
extension is not eligible (KNAT choice).

Output `KNAT.Tanium.ClientCertificate`: `Subject`, `Issuer`, `Thumbprint`, `FriendlyName`,
`NotBefore`, `NotAfter`, `HasPrivateKey`, `HasClientAuthentication`, `Eligible`,
`IneligibleReasons` (string array), `Pinned` (thumbprint equals the configured pin), and
`Certificate` (the `X509Certificate2`, for `-ClientCertificate`). Sorted by `Pinned` then
`NotAfter` descending.

### 5.3 Test-KNATTaniumConnection

Parameters: the shared network parameters, and `-Diagnose`. No operation record (like the DRA
provider check).

Query `KnatConnectionTest` (section 7). Server-side failures do not throw: they return a result
with `Succeeded = $false`. Local precondition failures throw (section 5 shared rules).

Output `KNAT.Tanium.ConnectionTest`:

| Property | Meaning |
|---|---|
| `Succeeded` | bool |
| `State` | `Connected`, `TokenRejected`, `Forbidden`, `GatewayNotFound`, `GatewayUnavailable`, `Busy`, `TlsTrustFailure`, `TlsHandshakeFailure`, `RedirectRefused`, `Unreachable`, `ConnectionClosed`, `ProxyBlocked`, `Timeout`, `InvalidResponse`, `SchemaMismatch`, `Failed` |
| `Server` | host name only |
| `ServerTime` | from `now` |
| `LatencyMs` | seam duration of the successful attempt |
| `UserId`, `UserName`, `DisplayName` | from `currentUserContext.user` |
| `PersonaId`, `PersonaName`, `DefaultPersona` | `DefaultPersona` is true when `persona` or `persona.id` is null [GW p.64] |
| `TokenSource` | `Parameter` or `Saved` |
| `ClientCertificateThumbprint` | null when none was presented |
| `ErrorCode`, `ErrorMessage` | null on success; scrubbed |
| `ErrorDetail` | what Windows or the server reported (the technical message); null on success; scrubbed |
| `NetworkChecks` | empty unless `-Diagnose` was given and no HTTP answer came back; see below |
| `Warnings` | string array |
| `RetrievedAt` | UTC |

Warning when `DefaultPersona`: "The token uses the default persona. Tanium recommends a persona
limited to submitting only query requests for integrations such as KNAT (Tanium Gateway User
Guide, 'Create a persona limited to submitting only query requests')." KNAT cannot prove a persona
is read-only without sending a mutation, and it never sends one.

`-Diagnose` (0.24.0): after `KNAT_TANIUM_UNREACHABLE`, `KNAT_TANIUM_CONNECTION_CLOSED`,
`KNAT_TANIUM_PROXY`, `KNAT_TANIUM_TIMEOUT`, `KNAT_TANIUM_TLS_TRUST` or `KNAT_TANIUM_TLS_HANDSHAKE`
the private `Test-KNATTaniumNetworkPath` checks the path to the server and returns one
`KNAT.Tanium.NetworkCheck` per step (`Step`, `Check`, `Outcome` = Passed, Failed, Warning or
Skipped, `Detail`):

1. Address: the host and port KNAT calls.
2. Find the server name: a DNS lookup (skipped for an IP address).
3. Web proxy: whether Windows sends this address through a proxy for this account
   (`[System.Net.WebRequest]::GetSystemWebProxy()`); a proxy is a Warning.
4. Connect to port N: a plain TCP connection made directly, to at most four addresses.
5. Secure connection (TLS): a handshake on that connection with the normal Windows certificate
   validation (TLS 1.2 in Windows PowerShell 5.1, the Windows default in PowerShell 7). No client
   certificate is presented, so no PIN prompt appears. The step says when the server asked for a
   client certificate (Windows asks KNAT a second time which certificate to present).
6. Answer without an API key: one test request on that connection, `POST` to the Gateway path
   with the body `{}`, no `session` header and no query. Only the first line of the answer is
   read. Any HTTP answer, even 401 or 403, passes: requests from this PC get through. A closed
   connection or no answer fails. Skipped when step 5 did not pass.
7. KNAT's request: what the real request reported (the KNAT code and the scrubbed text from
   Windows).
8. What this means: one sentence about the first thing that went wrong. When steps 1 to 5 pass,
   it separates four cases: the server asked for a client certificate and
   `clientCertificateMode` is `None` (the sentence names the switch on the Tanium tab and
   `Set-KNATTaniumClientCertificateMode -Mode SmartCard`); the server drops even the test request; the server
   answers the test request but KNAT's request timed out; the server answers the test request
   and KNAT's request failed in another way (the text from Windows is repeated here).

Each step waits at most 8 seconds. The check never uses the token and sends no query. It does not
change or skip certificate validation, and sends nothing to a server whose certificate Windows
does not trust. It is the only Tanium code besides the seam that opens a connection.
[Unverified - check on NIPR]: the proxy answer for an account whose proxy comes from a PAC file;
whether a Tanium Server that enforces CAC/PIV asks for the certificate during the handshake
(detected in step 5) or only after the request arrives (seen in step 6).

### 5.4 Get-KNATTaniumEndpoint

Parameters:

- `-ComputerName [string[]]`, mandatory, `ValueFromPipeline`, `ValueFromPipelineByPropertyName`,
  alias `Name`. Names are trimmed; blanks and case-insensitive duplicates are removed. Each must
  match `^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$` (`KNAT_TANIUM_INVALID_NAME`). At most
  `maximumLookupNames` (`KNAT_TANIUM_TOO_MANY_NAMES`). Names are collected in `process` and run in
  `end`.
- `-IncludePrimaryUser` (switch): adds `PrimaryUserEmail` and `LastLoggedInUser`.
- `-MaximumResults [ValidateRange(1, 5000)]`, default `maximumResults`: a cap on matched records
  for the whole call.
- Shared network parameters, `-OperationRoot`.

Matching for each name, sequentially (one name at a time, never in parallel):

1. `KnatEndpointByName` with `filter = {path: "name", op: "EQ", value: <name>}`, paged.
2. If nothing matched and the name contains no dot: the same query with
   `{path: "name", op: "STARTS_WITH", value: "<name>."}`. Tanium endpoint names are often FQDNs
   [Inferred]. STARTS_WITH is not a regex, so no escaping is needed.
3. Case sensitivity of EQ and STARTS_WITH is unknown [Unverified - check on NIPR]; KNAT sends the
   name as typed.

Field availability fallback: if the server answers a `KnatEndpointByName` (or `...WithUser`)
request with `validation_exists` errors whose `fieldPath` names endpoint node fields (a sensor not
registered in TDS on that server [GW p.51-52]), KNAT repeats that request once with
`KnatEndpointByNameMinimal` and lists the unavailable fields in `UnavailableFields` and a warning.
The fallback decision is made once per call and reused for later names.

Output: one `KNAT.Tanium.Endpoint` per matched record, plus one per input name that matched
nothing or failed.

| Property | Source / meaning |
|---|---|
| `OperationId` | the call's operation |
| `InputName` | as typed (trimmed) |
| `Status` | `Found`, `NotFound`, `Failed`, `NotQueried`, `Cancelled` |
| `MatchType` | `Exact`, `ShortName`, or null |
| `TaniumId` | `id` |
| `ComputerId` | `computerID` |
| `Name`, `DomainName` | `name`, `domainName` |
| `OperatingSystem`, `OsPlatform`, `OsGeneration` | `os.name`, `os.platform`, `os.generation` |
| `SerialNumber`, `Manufacturer`, `Model`, `ChassisType` | same names |
| `IsVirtual`, `IsEncrypted` | booleans when the server returns booleans, otherwise the text value |
| `IPAddress` | `ipAddress` |
| `MacAddresses` | `macAddresses`, always an array |
| `FirstSeen`, `LastSeen` | `eidFirstSeen`, `eidLastSeen` as UTC `[datetimeoffset]` or null |
| `PrimaryUserEmail`, `LastLoggedInUser` | present **only** with `-IncludePrimaryUser` |
| `UnavailableFields` | string array, empty normally |
| `DataSource` | `TDS` |
| `Server` | host name |
| `RetrievedAt` | UTC |
| `ErrorCode`, `ErrorMessage` | code and scrubbed message for `Failed`; `NotQueried` and `Cancelled` rows carry the reason in `ErrorMessage`; else null |

Error handling: any Tanium error for a name (transport, HTTP, GraphQL) records that name as
`Failed` and every later name as `NotQueried` (`Skipped` in the operation counts), then stops. The
command does not throw for these; it writes one warning with the code and message. A server that
rejects the token or the TLS handshake for one name would reject the rest, and repeating would only
add load. Cancellation through `Stop-KNATOperation` is checked between requests (later names become
`Cancelled`).

`-MaximumResults` bounds the whole call: each name asks only for the records still allowed. When a
name used up the budget with more pages left, its target result is `SucceededWithWarnings` with
`Truncated = $true`, a `KNAT_TANIUM_TRUNCATED` warning says so, and every later name is
`NotQueried` (Skipped) with the reason in `ErrorMessage`. A name that matched nothing has target
status `NotFound` (counted Failed) with `KNAT_TANIUM_ENDPOINT_NOT_FOUND`.

### 5.5 Get-KNATTaniumInstalledApplication

Parameters: `-ComputerName [string]` (mandatory, single, same validation), `-NameFilter [string]`
(optional, 1-128 characters, no control characters; non-ASCII allowed), `-MaximumResults`,
shared network parameters, `-OperationRoot`.

Flow:

1. Without `-NameFilter`: `KnatInstalledApplications` with `first = 2` and an EQ name filter; if
   nothing matched and the name has no dot, repeat with STARTS_WITH `<name>.`.
   With `-NameFilter`: the endpoint is resolved first, the same way, with
   `KnatEndpointByNameMinimal`; then `KnatInstalledApplicationsFiltered` with `first = 2`, an EQ
   filter on the resolved Tanium name and `$applicationName = NameFilter` (trimmed). The guide says
   a field filter on `installedApplications` also removes endpoints with no matching application
   [GW p.29-30], so resolving first is what tells "no such computer" apart from "no such
   application": a filtered answer with no endpoint means zero matching applications, not an
   error.
2. No endpoint: `KNAT_TANIUM_ENDPOINT_NOT_FOUND` (category NotFound). Two endpoints:
   `KNAT_TANIUM_AMBIGUOUS_NAME` (Conflict) naming both returned names and "and possibly more".
   Both are thrown after the operation and its target result are recorded.
3. If the filtered query is rejected with `KNAT_TANIUM_SCHEMA_MISMATCH` (GraphQL parse or
   validation failure), `validation_invalid_field_filter` or `validation_invalid_use` (CONTAINS not
   allowed on this field filter [Unverified - check on NIPR]), KNAT sends `KnatInstalledApplications`
   for the resolved name, filters by name on the client (case-insensitive ordinal contains), and
   adds a `KNAT_TANIUM_CLIENT_FILTER` warning (target status `SucceededWithWarnings`,
   `ServerSideFilter = $false` in the target data).
4. `installedApplications` is a list, not a paged connection [GW p.107]. KNAT sorts by `Name` then
   `Version` and returns at most `MaximumResults` rows; when it cuts the list it writes a warning and
   records `Truncated = $true` in the target result data.

Output `KNAT.Tanium.InstalledApplication`: `OperationId`, `ComputerName` (the Tanium endpoint
name), `TaniumId`, `Name`, `Version`, `Uninstallable`, `DataSource = 'TDS'`, `Server`,
`RetrievedAt`.

### 5.6 Get-KNATTaniumComputerGroup

Two parameter sets.

**`List` (default):** `-Name [string]` (optional, 1-256 characters, no control characters),
`-NameMatch [ValidateSet('Exact', 'Contains')]` (default `Exact`), `-MaximumResults`.

- No `-Name`: `KnatComputerGroups`, paged up to `MaximumResults`.
- `-Name` with `Exact`: `KnatComputerGroupByName` [GW p.337-338]. A null `computerGroup` or a
  `validation_exists` error means "no such group": no output, a `KNAT_TANIUM_GROUP_NOT_FOUND`
  warning, and target status `NotFound` with that code
  [Unverified - check on NIPR which of the two the server returns].
- `-Name` with `Contains`: `KnatComputerGroups`, paged up to `MaximumResults`, filtered on the
  client (case-insensitive). KNAT does not use the experimental `nameOp` filter [GW p.341]. If the
  scan stopped at `MaximumResults` with more pages left, a warning says the search was incomplete.

Output `KNAT.Tanium.ComputerGroup`: `OperationId`, `Id`, `Name`, `Type`, `FilterEnabled`,
`ManagementRightsEnabled`, `ContentSet` (name or null), `Server`, `RetrievedAt`.

**`Membership`:** `-ComputerName [string]` (mandatory), `-GroupName [string[]]` (optional,
1..`maximumMembershipGroups` names, each 1-256 characters).

1. Resolve the endpoint with the matching rules of section 5.5 step 1 (EQ, then STARTS_WITH for a
   dot-less name), using `KnatEndpointByNameMinimal` with `first = 2`; not found and ambiguous are
   handled as in section 5.5 step 2.
2. Groups to check: the `-GroupName` values, or else `KnatComputerGroups` paged up to
   `maximumMembershipGroups + 1`; if more exist, only the first `maximumMembershipGroups` are
   checked and a warning says how many were not.
3. For each group, sequentially: `KnatComputerGroupMembership` with the resolved Tanium name and
   the group name. A returned edge means member. `Stop-KNATOperation` is checked between requests.
   Whether `memberOf` evaluation on TDS matches the Console's group membership for every group type
   is [Unverified - check on NIPR].

Output `KNAT.Tanium.ComputerGroupMembership`, one per checked group: `OperationId`,
`ComputerName` (Tanium name), `GroupName`, `GroupId` and `GroupType` (null when the group came
from `-GroupName`), `IsMember`, `Server`, `RetrievedAt`. On an error, the remaining groups are not
checked; rows already produced are returned, the target is `Failed`, and a warning names the error
and how many groups were tested. An error before the computer is resolved is thrown. A
`Stop-KNATOperation` between groups records the target and the operation `Cancelled` and warns how
many groups were not tested.

Version caveat: `memberOf` in an endpoint filter is documented in the 2026 guide [GW p.53,
p.94-96]. An older Gateway without it answers with a GraphQL validation error, which KNAT reports
as `KNAT_TANIUM_SCHEMA_MISMATCH` (the computer's target `Failed`); KNAT has no other membership
path. Which Gateway version introduced `memberOf` is not stated in the guide
[Unverified - check on NIPR].

### 5.7 Invoke-KNATTaniumQuestion (live question)

`[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]`. With the default
`$ConfirmPreference` (High) the prompt appears unless the caller passes `-Confirm:$false`.

Parameters:

- `-ComputerName [string[]]`, mandatory, 1..`liveQuestion.maximumTargets` names after trimming and
  de-duplication, same name validation.
- `-Sensor [string]`, mandatory, must equal (case-insensitive) an entry of
  `liveQuestion.sensorAllowList`; KNAT sends the allow-list spelling. An empty allow-list rejects
  every sensor (`KNAT_TANIUM_SENSOR_NOT_ALLOWED`). Sensors with parameters are not supported in
  0.22.0; a server reply `validation_param_missing` maps to `KNAT_TANIUM_SENSOR_PARAMETERS_REQUIRED`.
- `-StableWaitSeconds [ValidateRange(1, 120)]` and `-MaximumWaitSeconds [ValidateRange(10, 600)]`:
  default to config; an explicit value cannot exceed the configured value
  (`KNAT_TANIUM_WAIT_LIMIT`).
- Shared network parameters, `-OperationRoot`, `-WhatIf`, `-Confirm`.

Gates: API gate and live-question gate, checked first; `-WhatIf` does no network activity and
writes no operation record.

ShouldProcess text: target `"<n> endpoint(s) on <server host>"`, action
`"Ask a live Tanium question with sensor '<sensor>'. Endpoints run the sensor; the question cannot
be cancelled once it is issued."`

Flow (sections 9.5 and 9.6 give the details):

1. `Start-KNATTaniumQuestion` (private): writes the operation record (`Running`), sends
   `KnatLiveQuestion` once with no busy retry, returns a `KNAT.Tanium.QuestionState`.
2. `Wait-KNATTaniumQuestion` (private): polls with `KnatLiveQuestionRefresh` until
   `collectionInfo.success` is true, the collection is no longer active, or `MaximumWaitSeconds`
   has passed; then writes target results and the final operation record.

Output: one `KNAT.Tanium.QuestionResult` per responding endpoint matched to an input name, and one
row (`TaniumName` null) per input name that no endpoint answered for. A short input name can match
several endpoints (`pc1.a.mil` and `pc1.b.mil`); each gets its own row.

| Property | Meaning |
|---|---|
| `OperationId` | |
| `ComputerName` | input name |
| `ComputerId` | `computerID` of the responding endpoint, or null |
| `TaniumName` | `name` of the responding endpoint, or null |
| `Status` | `Responded`, `NoResponse`, `Cancelled` |
| `Sensor` | allow-list spelling |
| `Readings` | array of `[pscustomobject]@{ Column; Values }` |
| `ValueText` | `Column: v1; v2` joined with ` / `, for the table view |
| `CollectionComplete` | `collectionInfo.success` at the end |
| `TimedOut` | KNAT's deadline passed before success |
| `ExpectedTotal`, `RespondedTotal`, `RespondedPercentage` | last `collectionInfo` values |
| `Server`, `RetrievedAt` | |

A responding endpoint is matched to an input name when its `name` equals the input
(case-insensitive) or starts with `<input>.`. A response that matches no input is ignored with a
warning. If `pageInfo.hasNextPage` is true at the end (more endpoints matched than fit in one page
of 100), KNAT warns and does not page (paging a live collection is not needed for at most 25
targets).

### 5.8 Save-KNATTaniumApiToken

`[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]`: `-WhatIf` and
`-Confirm` work; with the default `$ConfirmPreference` there is no prompt (intended: the operator
asked for the save explicitly and the persistence gate must be open).

Parameters: `-ApiToken [SecureString]` (mandatory), `-Configuration`, `-SecretRoot`.

Requires the token-persistence gate and a configured `serverUrl`. Checks the token format
(section 6.2). Does not contact the server. Replaces an existing saved token.

Output `KNAT.Tanium.SavedToken`: `Path`, `ServerUrl`, `SavedAt`, `Protection =
'DPAPI-CurrentUser'`, `TokenIncluded = $false`.

### 5.9 Remove-KNATTaniumApiToken

`[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]`. Works whatever the
gates say: forgetting a token must always be possible. Parameters: `-SecretRoot`. Deletes the
envelope file (not the folder). No error when nothing is saved.

Output `KNAT.Tanium.SavedTokenRemoval`: `Path`, `Removed` (bool).

### 5.10 Command-line examples

```powershell
Import-Module '.\Source\KNAT\KNAT.psd1' -Force
Get-KNATTaniumProvider

$token = Read-Host -AsSecureString -Prompt 'Tanium API token'
Test-KNATTaniumConnection -ApiToken $token
Get-KNATTaniumEndpoint -ComputerName 'PC1', 'PC2' -ApiToken $token
Get-KNATTaniumInstalledApplication -ComputerName 'PC1' -NameFilter 'Adobe' -ApiToken $token
Get-KNATTaniumComputerGroup -Name 'All Windows' -ApiToken $token
Get-KNATTaniumComputerGroup -ComputerName 'PC1' -ApiToken $token

# CAC/PIV with several eligible certificates and no pin in configuration:
$certificate = (Get-KNATTaniumClientCertificate | Where-Object Eligible |
    Out-GridView -PassThru -Title 'Client certificate').Certificate
Test-KNATTaniumConnection -ApiToken $token -ClientCertificate $certificate

# Only when allowLiveQuestions is true and 'Computer Name' is on the allow-list:
Invoke-KNATTaniumQuestion -ComputerName 'PC1' -Sensor 'Computer Name' -ApiToken $token

# Only when allowTokenPersistence is true:
Save-KNATTaniumApiToken -ApiToken $token
Get-KNATTaniumEndpoint -ComputerName 'PC1'      # uses the saved token
Remove-KNATTaniumApiToken
```

---

## 6. Token handling

### 6.1 Resolution (private `Resolve-KNATTaniumApiToken`)

1. `-ApiToken` given: use it (`TokenSource = 'Parameter'`).
2. Otherwise, if the token-persistence gate is open and a saved envelope exists: load it
   (`TokenSource = 'Saved'`).
3. Otherwise throw `KNAT_TANIUM_TOKEN_REQUIRED`: "Pass -ApiToken (for example
   `-ApiToken (Read-Host -AsSecureString)`), or save a token with Save-KNATTaniumApiToken when
   Tanium.api.allowTokenPersistence is enabled."

A saved token is ignored, not deleted, while persistence is disabled; `Get-KNATTaniumProvider`
reports `IgnoredPersistenceDisabled`.

### 6.2 Format check without plaintext (private `Test-KNATTaniumApiTokenFormat`)

Runs before any network activity, on the SecureString only:

- `SecureString.Length` between 16 and 512.
- Characters read one at a time from a BSTR (`Marshal.SecureStringToBSTR`, then
  `Marshal.ReadInt16(ptr, 2 * i)`), released with `Marshal.ZeroFreeBSTR` in `finally`. No managed
  string is created.
- The first six characters are `token-`; every character is in `[A-Za-z0-9._~+/=-]`.

The documented examples are `token-` followed by hexadecimal [GW p.22, p.175, p.177]; the wider
alphabet and the length bounds are a KNAT choice [Inferred]. The check also rules out CR/LF header
injection. Failure throws `KNAT_TANIUM_TOKEN_FORMAT` ("The value is not a Tanium API token. It must
start with token-.") and never echoes the value.

### 6.3 Plaintext boundary

- Only `[SecureString]` crosses function boundaries. No function, public or private, has a
  `[string]` parameter whose name matches `*token*` or `*session*` (AST test, section 11).
- The plaintext exists only as the value of the `session` entry of the headers dictionary built
  inside `Invoke-KNATTaniumHttpRequest`:
  `$headers = @{ session = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }`, with the
  BSTR zeroed in `finally`. The dictionary is a local variable, never returned, logged, stored or
  put into an error. The managed string cannot be wiped (a .NET limit, documented).
- PowerShell Module Logging (event 4103) records cmdlet parameter bindings. The token never is a
  string parameter value; the `Invoke-WebRequest -Headers` binding is a hashtable, which module
  logging renders by type name [Inferred]. Script Block Logging records script text, not values.
  Transcription records output; no KNAT output contains the token. These must be confirmed on a
  STIG-configured host [Unverified - check on NIPR].
- GUI: the `PasswordBox.SecurePassword` copy passed to an action is disposed in the action body's
  `finally`.

### 6.4 Redaction (private `Protect-KNATTaniumText`)

Value-pattern scrubbing only (no exact-value comparison, which would need the plaintext): every
match of `token-[A-Za-z0-9._~+/=-]{4,}` becomes `token-[REDACTED]`. It runs on every exception
message, HTTP error body excerpt, GraphQL `errors[].message`, transport message, and every
`TechnicalMessage` the Tanium code puts in a `KNAT.ErrorRecord`. Error bodies are cut to 2000
characters before scrubbing.

Request logging: KNAT writes no application-log events for Tanium calls. Operation records hold
query names, counts, statuses and durations, never request bodies, headers or variables beyond the
computer, group and sensor names that are the targets.

### 6.5 DPAPI persistence

- Location: `%LOCALAPPDATA%\KNAT\Secrets\tanium-api-token.json` (from
  `[Environment]::GetFolderPath('LocalApplicationData')`), overridable with `-SecretRoot` (absolute
  local path; UNC, mapped network, provider-qualified, wildcard and relative paths rejected, using
  the same rules as the GUI operation root). Not under `Documents\KNAT`: on the development PC that
  folder is a git working tree, and the support bundle and operation-history code walk the data
  root [KNAT]. Documents redirection on DoD desktops is a possibility, not a documented fact
  [Inferred].
- Envelope (UTF-8 JSON, no BOM):
  `{ "SchemaVersion": "1.0", "Protection": "DPAPI-CurrentUser", "ServerUrl": "<normalized>",
  "SavedAt": "<ISO 8601 UTC>", "EncryptedToken": "<ConvertFrom-SecureString output>" }`.
  `ConvertFrom-SecureString` without `-Key` uses DPAPI for the current user on 5.1 and 7 [MS].
- Write: create the folder if needed; write `tanium-api-token.json.tmp` in the same folder, then
  `[IO.File]::Replace` / `Move` (the pattern of `Write-KNATJsonFile`); set the file and folder ACL to
  the current user (FullControl) only, with inheritance removed.
- Load: refuse when `ServerUrl` differs (case-insensitive) from the configured `serverUrl`
  (`KNAT_TANIUM_SAVED_TOKEN_SERVER_MISMATCH`), so a configuration change never sends a token to
  another host; decryption failure (another user or computer) gives
  `KNAT_TANIUM_SAVED_TOKEN_UNREADABLE`. Both suggest Remove-KNATTaniumApiToken.
- Limits (documented): DPAPI protects against other users and offline copies, not against code
  running as the same user. On-premises tokens expire (7 days by default unless the Tanium admin
  changes it [Unverified - check on NIPR]); an expired saved token produces
  `KNAT_TANIUM_TOKEN_REJECTED`, and KNAT never removes it by itself.
- Support bundle: never includes `%LOCALAPPDATA%\KNAT\Secrets` or any `-SecretRoot`.
  `Export-KNATSupportBundle` README gains: "No Tanium API token is included. Tanium Gateway was not
  contacted."
- Diagnostic snapshot (`Get-KNATDiagnosticSnapshot`) gains a `Tanium` block:
  `ApiGateOpen`, `LiveQuestionsAllowed`, `TokenPersistenceAllowed`, `ServerConfigured` (bool only),
  `ClientCertificateMode`, `SavedTokenPresent` (file exists, never read), and
  `NetworkActivityPerformed = $false`.

---

## 7. GraphQL query constants

`Private\Tanium\Get-KNATTaniumQueryText.ps1` holds every document KNAT can send, as literal text
in a hashtable keyed by name. `Get-KNATTaniumQueryText -Name` uses
`[ValidateSet(...)]` with exactly these names. `Invoke-KNATTaniumGraphQL` takes a query **name**,
never text. Variables are always sent in the `variables` object, never written into query text.
Optional arguments (`after`, `refresh`) are left out of the variables object when they have no
value, which GraphQL treats as "not provided" [Inferred from the GraphQL specification].

```graphql
query KnatConnectionTest {
  now
  currentUserContext {
    user { id username displayName }
    persona { id name }
  }
}
```
Source: `exampleGetServerTime`, `exampleGetCurrentUser` [GW p.64].

```graphql
query KnatEndpointByName($first: Int, $after: Cursor, $filter: EndpointFieldFilter) {
  endpoints(first: $first, after: $after, filter: $filter) {
    totalRecords
    edges {
      node {
        id
        computerID
        name
        domainName
        serialNumber
        manufacturer
        model
        chassisType
        isVirtual
        isEncrypted
        ipAddress
        macAddresses
        eidFirstSeen
        eidLastSeen
        os { name platform generation }
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
```
Fields: [GW p.59-60, p.77-78]. Paging and `Cursor`: [GW p.22-24]. `EndpointFieldFilter`:
[GW p.628]. Variables: `{"first": <pageSize>, "filter": {"path": "name", "op": "EQ", "value":
"<name>"}}` and `"after"` from the previous `endCursor`.

`KnatEndpointByNameWithUser`: the same document with `primaryUser { email }` and
`lastLoggedInUser` added after `os { ... }` [GW p.27, p.78, p.107].

```graphql
query KnatEndpointByNameMinimal($first: Int, $after: Cursor, $filter: EndpointFieldFilter) {
  endpoints(first: $first, after: $after, filter: $filter) {
    totalRecords
    edges { node { id computerID name eidFirstSeen eidLastSeen } }
    pageInfo { hasNextPage endCursor }
  }
}
```

```graphql
query KnatInstalledApplications($first: Int, $filter: EndpointFieldFilter) {
  endpoints(first: $first, filter: $filter) {
    edges {
      node {
        id
        name
        installedApplications { name version uninstallable }
      }
    }
  }
}
```
Source: `exampleGetInstalledApplications` without `silentUninstallString` [GW p.107].

```graphql
query KnatInstalledApplicationsFiltered($first: Int, $filter: EndpointFieldFilter, $applicationName: String) {
  endpoints(first: $first, filter: $filter) {
    edges {
      node {
        id
        name
        installedApplications(filter: {path: "name", op: CONTAINS, value: $applicationName}) {
          name
          version
          uninstallable
        }
      }
    }
  }
}
```
Source: field filter example `getEndpointsWithTC` [GW p.29-30]; `op: CONTAINS` unquoted [GW p.58].

```graphql
query KnatComputerGroups($first: Int, $after: Cursor) {
  computerGroups(first: $first, after: $after) {
    edges {
      node {
        id
        name
        type
        filterEnabled
        managementRightsEnabled
        contentSet { name }
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
```
Source: `exampleGetTwoComputerGroups` without `expression` and `modifiedTime` [GW p.339];
`pageInfo` on connections [GW p.23].

```graphql
query KnatComputerGroupByName($name: String!) {
  computerGroup(ref: {name: $name}) {
    id
    name
    type
    filterEnabled
    managementRightsEnabled
    contentSet { name }
  }
}
```
Source: `exampleGetComputerGroupByName` [GW p.338].

```graphql
query KnatComputerGroupMembership($name: String, $groupName: String) {
  endpoints(first: 1, filter: {filters: [{path: "name", value: $name}, {memberOf: {name: $groupName}}]}) {
    edges { node { id name } }
  }
}
```
Source: compound filter [GW p.28], `memberOf` [GW p.53, p.94-96].

```graphql
query KnatLiveQuestion($first: Int, $filter: EndpointFieldFilter, $expectedCount: Int, $stableWaitTime: Int, $maxWaitTime: Int!, $sensorName: String!) {
  endpoints(
    first: $first
    filter: $filter
    source: {ts: {expectedCount: $expectedCount, stableWaitTime: $stableWaitTime, maxWaitTime: $maxWaitTime}}
  ) {
    edges {
      node {
        name
        computerID
        sensorReadings(sensors: [{name: $sensorName}]) {
          columns { name values }
        }
      }
    }
    pageInfo { hasNextPage }
    collectionInfo {
      active
      success
      expectedTotal
      respondedTotal
      respondedPercentage
      startCursor
    }
  }
}
```
`KnatLiveQuestionRefresh`: the same document with `$refresh: Cursor` added to the variable list
and `refresh: $refresh` added as the first argument of `endpoints`. Sources: `getSlowEndpoint`,
`getEndpointRefresh` [GW p.25-26], `exampleGetEndpoints` [GW p.64-65], `sensorReadings`
[GW p.110-112], `collectionInfo` fields [GW p.664-665]. `maxWaitTime` and its declaration
`$maxWaitTime: Int!` are copied from `exampleFilterDelimitedValues` [GW p.628], the only place the
guide shows it; the guide does not describe it (section 9.5).

`KnatLiveQuestionNoMaxWait` and `KnatLiveQuestionNoMaxWaitRefresh`: the two documents above without
`$maxWaitTime` and without `maxWaitTime` in `source.ts`. They are used only after a server rejected
`maxWaitTime` (section 9.6), so KNAT still works on a Gateway whose schema lacks it. The module
therefore holds 15 constant documents.

Live filter variable: `{"any": true, "filters": [{"path": "name", "op": "EQ", "value": "pc1"},
{"path": "name", "op": "STARTS_WITH", "value": "pc1."}, ...]}` (the STARTS_WITH entry only for
dot-less names); `expectedCount` = number of input names; `first` = 100; `maxWaitTime` = the
seconds left before KNAT's deadline, at most 75% of `timeoutSeconds` and at least 1.

Smoke-test-only schema checks (read-only introspection, used by section 12.2, never by the public
commands). The `schemaType` alias is required: Windows PowerShell 5.1's `ConvertFrom-Json`
(JavaScriptSerializer) reads a `__type` key as a .NET type hint and fails on the response, so the
response must not contain that key:

```graphql
query KnatSchemaType($typeName: String!) {
  schemaType: __type(name: $typeName) {
    name
    kind
    fields { name }
    inputFields { name type { name kind ofType { name kind } } }
  }
}
```

```graphql
query KnatSchemaQueryArguments {
  schemaType: __type(name: "Query") {
    fields {
      name
      args { name type { name kind ofType { name kind ofType { name kind } } } }
    }
  }
}
```

Query guard in `Invoke-KNATTaniumGraphQL` (defense in depth; every document is a constant):

- the text must match `^\s*query\s+Knat[A-Za-z]+\b`;
- it must not match `\b(mutation|subscription)\b` (case-insensitive) anywhere;
- violation throws `KNAT_TANIUM_QUERY_REFUSED` (InternalError) before the seam is called.

---

## 8. Transport

### 8.1 Invoke-KNATTaniumHttpRequest (the only network seam)

`Private\Tanium\Invoke-KNATTaniumHttpRequest.ps1` is the only code that calls
`Invoke-WebRequest`, reads or sets `[Net.ServicePointManager]::SecurityProtocol`, and turns the
token into plaintext. Unit tests mock it. It never throws for HTTP or transport failures; it
returns one normalized object.

Parameters: `-Uri [uri]`, `-ApiToken [SecureString]`, `-Body [byte[]]`,
`-TimeoutSeconds [int]`, `-ClientCertificate [X509Certificate2]` (optional).

Call (both hosts):

```powershell
Invoke-WebRequest -Uri $Uri -Method Post -UseBasicParsing -Headers $headers `
    -ContentType 'application/json' -Body $Body -TimeoutSec $TimeoutSeconds `
    -MaximumRedirection 0 -ErrorAction Stop [-Certificate $ClientCertificate]
```

- `Invoke-WebRequest` (not `Invoke-RestMethod`): it gives the status code and the raw bytes on both
  hosts. Its `-Certificate` parameter is the same as `Invoke-RestMethod`'s and exists in 5.1 and 7
  [MS].
- The body is UTF-8 bytes without BOM: string bodies default to UTF-8 only from 7.4 [MS].
- `-TimeoutSec` always: the 5.1 default is no timeout [MS].
- `-MaximumRedirection 0`: a redirect is never followed, so the `session` header never goes to
  another host. How a 3xx surfaces (returned or thrown) differs between 5.1 and 7 [Inferred]; the
  seam handles both and reports `StatusCode` 3xx with `RedirectHost` = the host of `Location`
  only.
- Response bytes come from `RawContentStream` and are decoded as UTF-8 explicitly. A body larger
  than 10 MB (the documented payload maximum [GW p.39]) is not parsed (`KNAT_TANIUM_RESULT_TOO_LARGE`).
- Headers: `session` (plaintext, see section 6.3) and `Accept = 'application/json'`.

Normalized result `KNAT.Tanium.HttpResponse`: `StatusCode` (int, 0 when no HTTP response),
`Body` (string, scrubbed), `RedirectHost`, `TransportError` (`None`, `NameResolution`,
`ConnectFailure`, `Timeout`, `TrustFailure`, `SecureChannel`, `Other`), `TransportMessage`
(scrubbed), `ExceptionType`, `DurationMs`.

Exception normalization lives in a pure helper, `ConvertFrom-KNATTaniumWebError`, so it can be
tested with synthetic objects:

- 5.1 `System.Net.WebException`: `Status` NameResolutionFailure -> NameResolution; ConnectFailure
  -> ConnectFailure; Timeout -> Timeout; TrustFailure -> TrustFailure; SecureChannelFailure ->
  SecureChannel; ProtocolError -> read `Response.StatusCode`, `Response.Headers['Location']` and
  the response stream.
- 7 `Microsoft.PowerShell.Commands.HttpResponseException`: `Response.StatusCode`,
  `Response.Headers.Location`, body from `ErrorDetails.Message`.
- 7 `System.Net.Http.HttpRequestException` / `System.Threading.Tasks.TaskCanceledException`: inner
  `System.Security.Authentication.AuthenticationException` -> TrustFailure when the message reports
  a remote certificate validation failure, otherwise SecureChannel; socket errors -> ConnectFailure
  or NameResolution; `TaskCanceledException` -> Timeout.
- Properties are read with `PSObject.Properties[...]` checks so a missing member never throws under
  strict mode.

### 8.2 TLS

- Windows PowerShell 5.1 only (`$PSVersionTable.PSEdition` is `Desktop`), before the first request
  in a process: read `[Net.ServicePointManager]::SecurityProtocol`. If the value is
  `SystemDefault` (0), leave it alone (the OS negotiates TLS 1.2/1.3). If it is not 0 and lacks
  `Tls12`, add `Tls12` with `-bor`. Never remove a protocol, never add `Ssl3`, `Tls`, `Tls11`, never
  set `Tls13` explicitly. The decision is a pure function, `Get-KNATTaniumSecurityProtocolUpdate
  -Current <SecurityProtocolType>` (returns the new value or `$null`), tested with simulated values.
  On .NET Framework 4.7+, SystemDefault is the recommended value [MS TLS best practices].
- PowerShell 7: no change.
- Certificate validation: Windows trust only. No `ServerCertificateValidationCallback`, no
  `-SkipCertificateCheck`, no revocation switch, no server thumbprint pinning. Tanium ships a
  self-signed server certificate that should be replaced by a certificate from a CA the clients
  trust [Unverified - check on NIPR which certificate the site uses]. A trust failure gives
  `KNAT_TANIUM_TLS_TRUST`; KNAT offers no bypass.

### 8.3 Client certificate (CAC/PIV)

Mode `None`: no certificate is presented. `-ClientCertificate` is refused
(`KNAT_TANIUM_CLIENT_CERT_MODE`: "Tanium.api.clientCertificateMode is None. Set it to SmartCard
to present a client certificate.").

Mode `SmartCard` (private `Resolve-KNATTaniumClientCertificate`):

1. `-ClientCertificate` given: must pass the eligibility checks of section 5.2 and, when a pin is
   configured, have that thumbprint (`KNAT_TANIUM_CLIENT_CERT_INVALID` with the failing check).
2. Pin configured: the certificate with that thumbprint in `Cert:\CurrentUser\My`, which must be
   eligible (`KNAT_TANIUM_CLIENT_CERT_NOT_FOUND` / `..._INVALID`).
3. No pin: the eligible candidates. Exactly one: use it. None:
   `KNAT_TANIUM_CLIENT_CERT_NOT_FOUND` ("Insert the smart card ..."). Several:
   `KNAT_TANIUM_CLIENT_CERT_AMBIGUOUS`, listing subject, issuer, expiry and thumbprint of each, and
   saying "Pass -ClientCertificate (see Get-KNATTaniumClientCertificate) or set
   Tanium.api.clientCertificateThumbprint. In the GUI, choose the certificate on the Tanium tab."

The certificate goes to the seam as `-Certificate`. Windows (Schannel and the smart-card
minidriver) shows the PIN prompt when the TLS handshake needs the private key. KNAT never handles
the PIN. Untestable here [Unverified - check on NIPR]: that the prompt appears from the GUI worker
thread and is not hidden behind the KNAT window; how often it appears (once per process, or per
new TLS connection - PowerShell 7 may open a new connection per `Invoke-WebRequest`); that the
Tanium Server accepts the API token header together with the client certificate.

Error guidance: a TLS handshake failure (`SecureChannel`) gives `KNAT_TANIUM_TLS_HANDSHAKE`. With
mode `None` its message adds: "If the Tanium Server requires a CAC/PIV client certificate, set
Tanium.api.clientCertificateMode to SmartCard." With mode `SmartCard`: "The server did not accept
the client certificate, or the PIN prompt was cancelled." An HTTP 403 with mode `None` adds the same
`clientCertificateMode` hint to `KNAT_TANIUM_FORBIDDEN`.

### 8.4 Busy and timeouts

- HTTP 503: retry the same request `busyRetryCount` times after `busyRetryDelaySeconds`
  (`Start-Sleep`, cancellable), then `KNAT_TANIUM_BUSY`. Never for the request that issues a live
  question (`-NoBusyRetry`): a retry could issue a second question.
- Each request has its own `-TimeoutSec`; there is no other retry of any kind.
- Requests are strictly sequential: no runspace pool, no parallel paging. KNAT does not use
  `Invoke-KNATInventoryOperation` for Tanium (it fans out per target) [KNAT].

### 8.5 Redirects

3xx -> `KNAT_TANIUM_REDIRECT_REFUSED` (Configuration): "The Tanium Server answered with a redirect
to <host>. KNAT does not follow redirects. Check Tanium.api.serverUrl." Only the Location host is
shown.

### 8.6 Proxy

No proxy parameter. 5.1 uses the WinINET/system proxy; 7 uses `HTTPS_PROXY`, then the system proxy
[MS]. A TLS-inspecting proxy would break both server trust and client-certificate authentication
[Inferred]. Proxy behavior on NIPR workstations is [Unverified - check on NIPR].

---

## 9. GraphQL layer

### 9.1 Invoke-KNATTaniumGraphQL

Parameters: `-Settings` (from `Get-KNATTaniumApiSettings`), `-QueryName`, `-Variables
[System.Collections.IDictionary]`, `-ApiToken [SecureString]`, `-ClientCertificate`,
`-TimeoutSeconds`, `-NoBusyRetry`.

1. Guard (section 7).
2. Body: `[ordered]@{ query = <text>; variables = <variables> } | ConvertTo-Json -Depth 20
   -Compress` (both hosts default to depth 2 [MS]); arrays in variables are `[object[]]` so a
   one-element filter list stays a JSON array; UTF-8 bytes without BOM.
3. Seam call with busy retry.
4. Map non-200 statuses and transport errors (section 10).
5. Parse with `ConvertFrom-Json`; failure -> `KNAT_TANIUM_INVALID_RESPONSE`.
6. Read `errors` before `data`. If `data` is missing or null, or the requested root field
   (`endpoints`, `computerGroups`, `computerGroup`, `currentUserContext`) is null, and there are
   errors: throw the error mapped from the first error (section 10). If the root field is present
   and there are errors: return them as warnings (`KNAT_TANIUM_PARTIAL`).
7. Return `KNAT.Tanium.GraphQLResponse`: `Data`, `Errors` (array of `Message` (scrubbed),
   `Code`, `FieldPath`, `ArgumentCodes`), `StatusCode`, `DurationMs`, `Attempts`.

Thrown failures are `[System.Management.Automation.ErrorRecord]` objects built by
`New-KNATTaniumFailure`: `FullyQualifiedErrorId` = the KNAT code, `TargetObject` = a
`KNAT.ErrorRecord` from `New-KNATErrorRecord` (Category, Code, Summary, scrubbed
TechnicalMessage, Provider `Tanium`, Transport `TaniumGateway`, Retryable), and
`Exception.Data['UnavailableFields']` for `KNAT_TANIUM_FIELD_UNAVAILABLE`. Public commands catch
these and store the `KNAT.ErrorRecord` in target results.

### 9.2 Strict-mode-safe parsing

- `Get-KNATTaniumJsonValue -InputObject <obj> -Path 'data.endpoints.edges'` walks each segment with
  `$node.PSObject.Properties[$segment]` and returns `$null` as soon as a segment is missing or null.
  No dot access on parsed JSON anywhere in the Tanium code.
- Every list is wrapped in `@()` (5.1 and 7 unroll single elements and turn empty arrays into
  `$null` in places).
- Nodes and node fields may be null; record builders treat null as absent.
- Dates: PowerShell 7 `ConvertFrom-Json` turns ISO strings into `[datetime]`; 5.1 leaves strings.
  `ConvertTo-KNATTaniumDateTime` accepts both and returns a UTC `[datetimeoffset]` or `$null`
  (invariant culture, round-trip parse).
- Booleans: a JSON boolean stays `[bool]`; a sensor text value such as `"[no results]"` is kept as
  text (endpoint fields can carry error strings [GW p.70-72]).

### 9.3 Paging (`Invoke-KNATTaniumPagedQuery`)

Loop: `first = min(pageSize, remaining)`, `after = endCursor` (omitted on the first page), until
`hasNextPage` is false or `MaximumResults` records were collected. Returns `Items`, `Truncated`
(more pages existed), `TotalRecords` (when the connection has it). A cursor error in the middle
ends the loop with `Truncated = $true` and a warning; KNAT does not restart silently (cursors last
about five minutes after their most recent use [GW p.23]). Sequential only.

### 9.4 Membership cost

`Get-KNATTaniumComputerGroup -ComputerName` sends one request per group (plus the endpoint
resolution and the group list). With the default `maximumMembershipGroups` of 100 that is up to
about 103 sequential requests. This is the documented way to test membership (`memberOf`
[GW p.562]); the guide shows no endpoint field that lists an endpoint's groups.

### 9.5 Live question semantics

- `expectedCount` = number of input names; `stableWaitTime` = `StableWaitSeconds`. The guide uses
  both only in examples (`expectedCount: 1` for one endpoint [GW p.25-26]; `stableWaitTime: 10`
  [GW p.64-65, p.80]). The assumed meaning (wait for N answers; return after S quiet seconds) is
  [Inferred].
- `maxWaitTime` appears in one example with no description [GW p.628]. The 0.22.0 feature stage
  adopted it as the server-side bound, as the owner asked, with KNAT's own deadline
  (`MaximumWaitSeconds`) kept as the safety net. KNAT sends the seconds left before its deadline,
  capped at 75% of `timeoutSeconds` (so a server that holds the response open until `maxWaitTime`
  still answers before the HTTP timeout) and at least 1. Its unit (seconds, like
  `stableWaitTime` [Inferred]), whether the server holds the response open, and how it combines
  with `expectedCount`/`stableWaitTime` are [Unverified - check on NIPR]. If the server's schema
  rejects it, KNAT asks once more without it (section 9.6).
- `maxAge` is not sent (Tanium warns that small values cause excessive endpoint load and gives no
  threshold [GW p.70]).
- `collectionInfo.question.id` is not requested (experimental [GW p.131]).

### 9.6 Live question flow and records

`Start-KNATTaniumQuestion` (private; called by `Invoke-KNATTaniumQuestion` after ShouldProcess,
and by the GUI after its own confirmation):

1. Re-checks both gates, the allow-list and the target cap itself, so the GUI path cannot skip
   them.
2. `New-KNATOperation -FunctionName 'Invoke-KNATTaniumQuestion' -Category 'TaniumLiveQuestion'
   -StateChanging -TargetCount <n> -Status Running`; `Save-KNATOperationRecord`; progress event
   "Issuing the live Tanium question."
3. `KnatLiveQuestion` once, with `-NoBusyRetry`. If that fails with `KNAT_TANIUM_SCHEMA_MISMATCH`
   (`GRAPHQL_PARSE_FAILED`, `GRAPHQL_VALIDATION_FAILED` or `INVALID_GRAPHQL`) and the message names
   `maxWaitTime`, KNAT sends `KnatLiveQuestionNoMaxWait` once and warns
   `KNAT_TANIUM_MAXWAIT_UNSUPPORTED`; later polls use the NoMaxWait refresh. GraphQL validates a
   document before it runs anything, so the rejected request issued no question [Inferred]. Any
   other failure is never repeated.
4. Returns `KNAT.Tanium.QuestionState`: `OperationId`, `OperationRoot`, `Operation` (the mutable
   record context), `StartedAt`, `Deadline`, `Targets`, `Sensor`, `StableWaitSeconds`,
   `MaximumWaitSeconds`, `PollIntervalSeconds`, `UseMaxWaitTime`, `StartCursor`,
   `LastCollectionInfo`, `LastNodes`, `HasNextPage`, `Polls`, `ServerHost`, `Warnings`. It holds no
   token.
5. If the request fails, the operation is closed `Failed` with the error; the question may or may
   not have been issued [Inferred], and the record says so.

`Wait-KNATTaniumQuestion` (private) with the state:

1. While `success` is not true and `active` is true, now is before `Deadline`, and fewer than
   ceil(`MaximumWaitSeconds` / `PollIntervalSeconds`) polls were sent: check
   `Stop-KNATOperation`, sleep `PollIntervalSeconds` (never past the deadline), send
   `KnatLiveQuestionRefresh` with `refresh = StartCursor` (busy retry allowed), keep the newest
   non-empty `startCursor`, and write a progress event "Waiting for answers: X responded of Y
   expected (Z%)." The poll count bound keeps the loop finite even if the clock misbehaves, and
   makes the unit tests deterministic with `Start-Sleep` mocked. No `startCursor` ends the wait
   with a `KNAT_TANIUM_NO_CURSOR` warning. A failed poll ends the wait with a warning; the answers
   already received are kept and the unanswered targets carry that error.
2. Builds the results (section 5.7). `TimedOut` = KNAT stopped waiting while the collection was
   still active and unfinished (`KNAT_TANIUM_QUESTION_TIMEOUT` warning). `hasNextPage` at the end
   warns `KNAT_TANIUM_TRUNCATED`; an answer matching no input warns `KNAT_TANIUM_UNMATCHED_ANSWER`.
3. One target result per input name, `-StateChanging`, `Changed = $false`, Provider `Tanium`,
   Transport `TaniumGateway`, Status `Responded` (Succeeded), `NoResponse` (TimedOut when KNAT's
   deadline ended the wait, otherwise Failed; the poll error when there was one), or `Cancelled`,
   `Data` = the result records.
4. Final operation: `Completed` when every target responded, `CompletedWithErrors` when any target
   is Failed or TimedOut, `Cancelled` after `Stop-KNATOperation`.
5. `finally`: if the wait was stopped (Ctrl+C, GUI Cancel, `PipelineStoppedException`), remaining
   targets are recorded `Cancelled` and the operation `Cancelled` with the message "Waiting stopped.
   The question was issued and continues on the Tanium Server until it expires." An unexpected
   (non-KNAT) error closes it `Interrupted` instead. If `Start-KNATTaniumQuestion` was interrupted
   after the request began, every target is recorded `Interrupted` with error code
   `KNAT_TANIUM_INTERRUPTED` ("may or may not have been issued") and the operation is closed
   `Interrupted`. All of these writes are best effort.

`KNAT.Tanium.QuestionState`, the target results and the operation records never contain the
token, headers, request body or cursors other than the opaque `startCursor` (kept in memory only,
not written to records).

### 9.7 Operation records for cached reads

`Get-KNATTaniumEndpoint`, `Get-KNATTaniumInstalledApplication` and `Get-KNATTaniumComputerGroup`
each record one read-only operation, built directly as `Invoke-KNATDRAGroupMove` does [KNAT]:

1. `Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists`.
2. `New-KNATOperation -FunctionName <command> -Category 'Tanium' -ReadOnly -TargetCount <n>
   -Status Running`; `Save-KNATOperationRecord`; a progress event.
3. Per target, `New-KNATTargetResult -ReadOnly` with Provider `Tanium`, Transport
   `TaniumGateway`, Status `Succeeded` / `SucceededWithWarnings` / `NotFound` / `Failed` /
   `NotQueried` / `Cancelled`, `Data` = the output records (or a summary for group listing), and the
   `KNAT.ErrorRecord` for failures; `Save-KNATTargetResult`; a progress event.
4. Final operation `Completed`, `CompletedWithErrors` or `Cancelled`.
5. `finally`: an unfinished operation is closed `Interrupted` (Ctrl+C or an unexpected error).

Targets: endpoint lookup = one per input name; installed applications = the computer name;
group listing = `ComputerGroups`; membership = the computer name. These appear in the existing
Operations tab with no new UI. Operation records live under `Documents\KNAT\Operations` (or
`-OperationRoot`) and are never removed automatically [KNAT Config README]; they contain IP, MAC and
serial numbers, and the primary user only when the operator opted in. Site handling rules apply.

---

## 10. Error codes

All codes are the `FullyQualifiedErrorId` of the thrown ErrorRecord and the `Code` of the
`KNAT.ErrorRecord`. GraphQL `extensions.code` values are compared case-insensitively.

Local, before any network activity (thrown):

| Code | Category | When |
|---|---|---|
| `KNAT_TANIUM_DISABLED` | Configuration | API gate closed; the message names the key that is not Boolean true |
| `KNAT_TANIUM_LIVE_QUESTIONS_DISABLED` | Configuration | live-question gate closed |
| `KNAT_TANIUM_TOKEN_PERSISTENCE_DISABLED` | Configuration | Save with persistence gate closed |
| `KNAT_TANIUM_NOT_CONFIGURED` | Configuration | `serverUrl` empty |
| `KNAT_TANIUM_TOKEN_REQUIRED` | Authentication | no `-ApiToken` and no usable saved token |
| `KNAT_TANIUM_TOKEN_FORMAT` | Validation | section 6.2 |
| `KNAT_TANIUM_SAVED_TOKEN_SERVER_MISMATCH` | Configuration | section 6.5 |
| `KNAT_TANIUM_SAVED_TOKEN_UNREADABLE` | Authentication | DPAPI or envelope failure |
| `KNAT_TANIUM_CLIENT_CERT_MODE` | Configuration | `-ClientCertificate` with mode None |
| `KNAT_TANIUM_CLIENT_CERT_NOT_FOUND` | Authentication | section 8.3 |
| `KNAT_TANIUM_CLIENT_CERT_AMBIGUOUS` | Authentication | section 8.3 |
| `KNAT_TANIUM_CLIENT_CERT_INVALID` | Validation | section 8.3 |
| `KNAT_TANIUM_INVALID_NAME` | Validation | computer, group or application name rule |
| `KNAT_TANIUM_TOO_MANY_NAMES` | Validation | over `maximumLookupNames`, `maximumMembershipGroups` or `maximumTargets` |
| `KNAT_TANIUM_SENSOR_NOT_ALLOWED` | Validation | sensor not on the allow-list (or list empty) |
| `KNAT_TANIUM_WAIT_LIMIT` | Validation | explicit wait above the configured value |
| `KNAT_TANIUM_QUERY_REFUSED` | InternalError | query guard |

Transport and HTTP:

| Condition | Code | Category | Retry |
|---|---|---|---|
| DNS failure | `KNAT_TANIUM_UNREACHABLE` | NameResolution | no |
| Connection refused / unreachable | `KNAT_TANIUM_UNREACHABLE` | Connectivity | no |
| Connected, then closed before any answer (reset, send or receive failure) | `KNAT_TANIUM_CONNECTION_CLOSED` | Connectivity | no |
| Web proxy not found, or the proxy refused the request | `KNAT_TANIUM_PROXY` | Connectivity | no |
| Any other failure before an HTTP answer | `KNAT_TANIUM_UNREACHABLE` (message ends with what Windows reported) | Connectivity | no |
| Timeout | `KNAT_TANIUM_TIMEOUT` | Timeout | no |
| Server certificate not trusted | `KNAT_TANIUM_TLS_TRUST` | Connectivity | no |
| Other TLS handshake failure | `KNAT_TANIUM_TLS_HANDSHAKE` | Connectivity | no (hint, section 8.3) |
| 3xx | `KNAT_TANIUM_REDIRECT_REFUSED` | Configuration | no |
| 401 | `KNAT_TANIUM_TOKEN_REJECTED` | Authentication | no |
| 403, or `insufficient_permissions` | `KNAT_TANIUM_FORBIDDEN` | Authorization | no |
| 404 | `KNAT_TANIUM_GATEWAY_NOT_FOUND` | ProviderUnavailable | no |
| 502 | `KNAT_TANIUM_GATEWAY_UNAVAILABLE` | ProviderUnavailable | no |
| 503 | `KNAT_TANIUM_BUSY` | ProviderUnavailable | yes, section 8.4 |
| 500 and any other status | `KNAT_TANIUM_SERVER_ERROR` | OperationFailed | no |
| non-JSON, or neither `data` nor `errors` | `KNAT_TANIUM_INVALID_RESPONSE` | InvalidResponse | no |
| body over 10 MB | `KNAT_TANIUM_RESULT_TOO_LARGE` | PreconditionFailed | no |

Messages:

- 401: "Tanium rejected the API token. It may be expired or revoked, the account may be disabled
  or locked, or this computer's address may not be in the token's trusted IP list. Create or rotate
  the token in the Tanium Console and try again." (When the saved token was used: "... then save
  the new token, or forget the saved one with Remove-KNATTaniumApiToken.")
- 403: "The token's persona does not allow this request." plus the clientCertificateMode hint when
  mode is None (section 8.3).
- 404: "Tanium Gateway was not found at <host>/plugin/products/gateway/graphql. Check
  Tanium.api.serverUrl and that Gateway is installed." What a server without Gateway returns is not
  documented [Inferred].
- 502: "Tanium Gateway did not get a valid response. If every request fails this way, the Tanium
  System User Service or the Tanium Gateway service may be stopped on the Module Server." [GW p.49]
- 503: "Tanium Gateway is busy. KNAT waited <n> seconds and tried <m> time(s). Try again later."
  [GW p.61]

GraphQL (`extensions.code`, or `argumentErrors[].code`):

| Code | KNAT code | Category |
|---|---|---|
| `GRAPHQL_PARSE_FAILED`, `GRAPHQL_VALIDATION_FAILED`, `INVALID_GRAPHQL` | `KNAT_TANIUM_SCHEMA_MISMATCH` ("KNAT's query does not fit this Gateway version") | InternalError |
| `COMPLEXITY_LIMIT_EXCEEDED`, `validation_data_limit`, `DOWNSTREAM_SERVICE_ERROR` with "ResourceExhausted" in the message | `KNAT_TANIUM_RESULT_TOO_LARGE` ("lower Tanium.api.pageSize") | PreconditionFailed |
| `validation_exists` with `fieldPath` on endpoint node fields | `KNAT_TANIUM_FIELD_UNAVAILABLE` (fallback, section 5.4) | CapabilityUnavailable |
| `validation_exists` on a sensor argument | `KNAT_TANIUM_SENSOR_UNKNOWN` | NotFound |
| `validation_unregistered` | `KNAT_TANIUM_SENSOR_NOT_REGISTERED` ("KNAT does not register sensors") | CapabilityUnavailable |
| `validation_param_missing`, `validation_param_unexpected` | `KNAT_TANIUM_SENSOR_PARAMETERS_REQUIRED` | Validation |
| `validation_deadline_exceeded` | `KNAT_TANIUM_DEADLINE_EXCEEDED` | Timeout |
| `incompatible_solution` | `KNAT_TANIUM_SOLUTION_MISSING` | CapabilityUnavailable |
| `insufficient_permissions` | `KNAT_TANIUM_FORBIDDEN` | Authorization |
| any other code | `KNAT_TANIUM_GRAPHQL_ERROR` (scrubbed message) | OperationFailed |
| errors with usable data | `KNAT_TANIUM_PARTIAL` (warning; status SucceededWithWarnings) | PartialSuccess |

Result codes: `KNAT_TANIUM_ENDPOINT_NOT_FOUND` (NotFound), `KNAT_TANIUM_AMBIGUOUS_NAME` (Conflict),
`KNAT_TANIUM_GROUP_NOT_FOUND` (NotFound; exact group lookup, written as a warning and a target
result, not thrown), `KNAT_TANIUM_INTERRUPTED` (OperationFailed).

Warning prefixes (written with `Write-Warning`, never thrown): `KNAT_TANIUM_PARTIAL`,
`KNAT_TANIUM_TRUNCATED` (a bound cut the result), `KNAT_TANIUM_FIELD_UNAVAILABLE` (Minimal
fallback), `KNAT_TANIUM_CLIENT_FILTER` (application filter applied on this computer),
`KNAT_TANIUM_GROUP_NOT_FOUND`, `KNAT_TANIUM_MAXWAIT_UNSUPPORTED` (question asked again without
`maxWaitTime`), `KNAT_TANIUM_QUESTION_TIMEOUT`, `KNAT_TANIUM_UNMATCHED_ANSWER`,
`KNAT_TANIUM_NO_CURSOR`.

Error codes and statuses come from [GW p.49, p.55-61]; the list is version-dependent, which is why
unknown codes have a catch-all row.

---

## 11. File layout

New files (ASCII, CRLF, no BOM, `Set-StrictMode`-safe, one function per file):

```
Source\KNAT\Public\Tanium\
  Get-KNATTaniumProvider.ps1
  Get-KNATTaniumClientCertificate.ps1
  Test-KNATTaniumConnection.ps1
  Get-KNATTaniumEndpoint.ps1
  Get-KNATTaniumInstalledApplication.ps1
  Get-KNATTaniumComputerGroup.ps1
  Invoke-KNATTaniumQuestion.ps1
  Save-KNATTaniumApiToken.ps1
  Remove-KNATTaniumApiToken.ps1
Source\KNAT\Private\Tanium\
  Get-KNATTaniumApiSettings.ps1           # effective config -> settings object (indexers, gate idiom, URIs)
  Assert-KNATTaniumApiGate.ps1            # gate / serverUrl checks -> KNAT failures
  New-KNATTaniumFailure.ps1               # ErrorRecord with code + KNAT.ErrorRecord
  Protect-KNATTaniumText.ps1              # token-pattern scrubber
  Test-KNATTaniumApiTokenFormat.ps1       # SecureString check without plaintext
  Resolve-KNATTaniumApiToken.ps1          # parameter, else saved token
  Get-KNATTaniumSecretPath.ps1            # default or -SecretRoot, path rules
  Get-KNATTaniumSavedTokenState.ps1       # envelope metadata only, never decrypts
  Read-KNATTaniumSavedApiToken.ps1        # DPAPI load + server binding
  Write-KNATTaniumSavedApiToken.ps1       # DPAPI save, ACL, atomic replace
  Get-KNATTaniumClientCertificateCandidate.ps1  # Cert:\CurrentUser\My + eligibility
  Test-KNATTaniumClientCertificate.ps1    # eligibility reasons for one certificate
  Resolve-KNATTaniumClientCertificate.ps1 # mode / pin / parameter / candidates
  Get-KNATTaniumSecurityProtocolUpdate.ps1  # pure TLS decision
  Invoke-KNATTaniumHttpRequest.ps1        # THE network seam
  ConvertFrom-KNATTaniumWebError.ps1      # pure exception normalizer
  Test-KNATTaniumNetworkPath.ps1          # 0.24.0: DNS, proxy, port, TLS and a test request without a key
  Get-KNATTaniumQueryText.ps1             # constant documents
  Invoke-KNATTaniumGraphQL.ps1            # guard, body, seam, retry, parse, map
  ConvertTo-KNATTaniumError.ps1           # HTTP/transport/GraphQL -> KNAT code table
  Get-KNATTaniumJsonValue.ps1             # strict-safe accessor
  ConvertTo-KNATTaniumDateTime.ps1
  Invoke-KNATTaniumPagedQuery.ps1
  ConvertTo-KNATTaniumNameList.ps1        # trim, de-duplicate, validate, cap
  New-KNATTaniumRequestContext.ps1        # token + certificate resolved once per call
  Find-KNATTaniumEndpointByName.ps1       # EQ then short-name STARTS_WITH
  New-KNATTaniumOperationContext.ps1      # operation record + first progress event
  Add-KNATTaniumTargetResult.ps1          # target result, counts, progress
  Complete-KNATTaniumOperation.ps1        # final operation record and progress
  ConvertTo-KNATTaniumEndpointRecord.ps1
  ConvertTo-KNATTaniumInstalledApplicationRecord.ps1
  ConvertTo-KNATTaniumComputerGroupRecord.ps1
  ConvertTo-KNATTaniumQuestionResult.ps1
  Resolve-KNATTaniumQuestionRequest.ps1   # live gate, allow-list, target cap, wait limits
  New-KNATTaniumQuestionVariableSet.ps1   # live filter and source.ts variables
  Update-KNATTaniumQuestionState.ps1      # newest cursor, nodes, collectionInfo
  Start-KNATTaniumQuestion.ps1
  Wait-KNATTaniumQuestion.ps1
Source\KNAT\Private\UI\
  ConvertFrom-KNATGuiTaniumInput.ps1      # name lists and fields, validated on the UI thread
  Get-KNATGuiTaniumQuestionConfirmationText.ps1
Documentation\TANIUM-GATEWAY.md           # this document
Tests\Unit\TaniumConfiguration.Tests.ps1
Tests\Unit\TaniumGateway.Tests.ps1        # seam, TLS, GraphQL, errors, parsing, paging, redaction
Tests\Unit\TaniumCommands.Tests.ps1       # connection test, tokens, certificates, provider
Tests\Unit\TaniumReadCommands.Tests.ps1   # endpoint, installed applications, computer groups
Tests\Unit\TaniumLiveQuestion.Tests.ps1   # live question: gates, allow-list, cap, wait, records
Tests\Unit\GuiTanium.Tests.ps1
Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1   # operator-run; never run by run-pester or self-tests
Tests\Manual\README.md
```

The loader dot-sources every `*.ps1` under `Private` and `Public` [KNAT KNAT.psm1].

Changed files: `default.settings.json`, `Config\README.md`, `Test-KNATConfigurationData.ps1`,
`Import-KNATConfiguration.ps1`, `Get-KNATDiagnosticSnapshot.ps1`, `Export-KNATSupportBundle.ps1`
(README text and a guard), `MainWindow.xaml`, `Show-KNATMainWindowCore.ps1`, `KNAT.psd1`
(ModuleVersion 0.22.0, ReleaseNotes, FunctionsToExport, FileList), `KNAT.psm1`
(`$script:KNATPublicFunctions`), `Tests\Invoke-KNATFoundationSelfTest.ps1`, the existing tests in
section 12.1, `README.md` (command count 69, feature list, Ctrl+1..9), `CHANGELOG.md`,
`Documentation\DEVELOPMENT.md` (0.22.0 section: seam rule, token rule, constant-query rule, gate
rule, credential sentence), `Documentation\UI-DESIGN-GUIDE.md` (9 tabs, Ctrl+9),
`foundation-file-inventory.json` (regenerated last, LF).

---

## 12. Tests

### 12.1 Pester 3.4.0 unit tests (no network, ever)

Conventions: `#Requires -Version 5.1`; `Import-Module -Force -PassThru`; private calls through
`& $script:Module { }`; one `Context` per mocked test (Pester 3.4.0 mocks leak within a Context);
`Should Be` / `Should Throw` syntax; `$TestDrive` for every path; `Mock -ModuleName KNAT
Get-KNATDataRoot { $TestDrive }`, explicit `-OperationRoot` and `-SecretRoot` under `$TestDrive`;
nothing under `Documents\KNAT` or the real `%LOCALAPPDATA%\KNAT`.

Network: `Mock -ModuleName KNAT Invoke-KNATTaniumHttpRequest { <synthetic KNAT.Tanium.HttpResponse> }`.
Tripwire in every Tanium test file: `Mock -ModuleName KNAT Invoke-WebRequest { throw 'network
tripwire' }` and the same for `Invoke-RestMethod`. The only tests that reach the real seam body are
the seam-argument tests below, which replace `Invoke-WebRequest` with a recording mock.

Thrown KNAT failures are asserted with `try { ... } catch { $_.FullyQualifiedErrorId | Should Be
'KNAT_TANIUM_...' }` plus a `$caught | Should Be $true` guard.

**TaniumConfiguration.Tests.ps1**
- Shipped `Tanium.api.enabled`, `allowLiveQuestions`, `allowTokenPersistence` are Boolean false;
  shipped configuration is valid; `sensorAllowList` is empty; `maximumTargets` is 25.
- Each range, comparison, enum and text rule rejects bad input, including `http://`, user info,
  path, query, fragment, whitespace, port 0 and 65536, a 39-character thumbprint, a string
  `"false"` gate, `maximumTargets` 26, `pageSize` above `maximumResults`, a duplicate sensor and a
  control character in a sensor name.
- `Tanium.api` given as a string fails with the object message and no strict-mode exception.
- Unknown `Tanium.api.*` and `Tanium.api.liveQuestion.*` keys are rejected; a user file without
  `api` stays valid.
- Warnings for thumbprint-with-None and live-questions-with-empty-list.
- Last-valid fallback resets the three Tanium API gates and leaves `Tanium.enabled` alone.

**TaniumGateway.Tests.ps1**
- TLS decision: `SystemDefault` -> `$null`; `Tls12` present -> `$null`; `Ssl3, Tls` -> adds
  `Tls12` and keeps the rest; on PowerShell 7 the seam does not touch `SecurityProtocol`.
- Seam arguments (recording `Invoke-WebRequest` mock): `-Method Post`, `-UseBasicParsing`,
  `-MaximumRedirection 0`, `-TimeoutSec`, `-ContentType 'application/json'`, `-Body` is `[byte[]]`,
  header names exactly `session` and `Accept`, `-Certificate` only when given, the `session` value
  equals the test token (the only place a test sees it).
- Exception normalization (pure helper, both host shapes): 5.1 `WebException` statuses; fake
  `ProtocolError` responses for 302 (with Location), 401, 403, 404, 500, 502, 503; PowerShell 7
  `HttpResponseException` built from `[System.Net.Http.HttpResponseMessage]::new(<status>)` where
  the type exists; `AuthenticationException` inner exceptions; `TaskCanceledException`.
- Error mapping: one case per row of section 10, through synthetic seam responses.
- Busy retry: 503 then 200 succeeds after one retry (`Start-Sleep` mocked, called with
  `busyRetryDelaySeconds`); 503 three times with `busyRetryCount` 1 gives `KNAT_TANIUM_BUSY`;
  `-NoBusyRetry` gives `KNAT_TANIUM_BUSY` after one call.
- Query guard: every constant passes; injected text containing `mutation`, `subscription`, or not
  starting with `query Knat` is refused before the seam (`Assert-MockCalled -Times 0 -Exactly`).
- Static scans of `Get-KNATTaniumQueryText.ps1`: no `mutation`, `subscription`,
  `silentUninstallString`, `expression`, `maxAge`, `question {`.
- Body: valid JSON, variables preserved, one-element filter list stays an array, an application
  name with non-ASCII characters (built with `[char]` codes, since sources are ASCII) round-trips
  as UTF-8 bytes.
- Parsing: `data: null` with errors throws the mapped error (not a strict-mode error); missing
  `edges`; null `node`; null `os`; `errors` with usable data returns warnings; dates as strings and
  as `[datetime]` both become UTC `[datetimeoffset]`; single-element arrays stay arrays.
- Paging: follows `endCursor`; stops at `MaximumResults` with `Truncated`; `hasNextPage` false on the
  first page; omits `after` on the first page; a cursor error mid-loop ends with `Truncated` and a
  warning.
- Redaction canary `token-CANARY0123456789abcdef`: echoed by the mocked seam in a 500 body, a
  GraphQL error message and a transport message; it never appears in returned objects
  (`ConvertTo-Json -Depth 20`), `operation.json`, `results.jsonl`, progress files, warnings, or
  error records.
- Token format: missing prefix, CR/LF, a space, too short, too long are rejected before the seam;
  the check creates no managed string (static scan: no `PtrToStringBSTR`, `PtrToStringUni`,
  `NetworkCredential` or `-AsPlainText` outside the seam file).
- Static scans of `Source\KNAT`: no `SkipCertificateCheck`, `ServerCertificateValidationCallback`,
  `CheckCertificateRevocationList`, `TrustAllCertsPolicy`; `Invoke-WebRequest`,
  `Invoke-RestMethod`, `SecurityProtocol` assignment and `PtrToStringBSTR` only in
  `Invoke-KNATTaniumHttpRequest.ps1`; AST scan: no `[string]` parameter named `*token*` or
  `*session*` in `Public\Tanium` or `Private\Tanium`; no `$script:` variable in the Tanium folders.

**TaniumCommands.Tests.ps1**
- Gate closed (each of: `Tanium.enabled` false, `api.enabled` false, `api.enabled` the string
  `"true"`): every network command and Save throw `KNAT_TANIUM_DISABLED` and the seam is never called;
  `Get-KNATTaniumProvider` returns `State = 'Disabled'`; `Remove-KNATTaniumApiToken` and
  `Get-KNATTaniumClientCertificate` still work.
- `Invoke-KNATTaniumQuestion` throws `KNAT_TANIUM_LIVE_QUESTIONS_DISABLED` with `api.enabled` true
  and `allowLiveQuestions` false; empty allow-list rejects every sensor; 26 targets rejected even
  with a config override (validation caps at 25); `-WhatIf` makes no seam call and writes no record;
  the ShouldProcess impact is High (`(Get-Command Invoke-KNATTaniumQuestion).ScriptBlock.Attributes`).
- `Get-KNATTaniumProvider` and `Get-KNATDiagnosticSnapshot` make no seam call and report
  `NetworkActivityPerformed = $false`.
- Token resolution: parameter wins; saved token used only with persistence open; persistence closed
  with a saved file gives `KNAT_TANIUM_TOKEN_REQUIRED` and provider state
  `IgnoredPersistenceDisabled`; server mismatch refuses.
- DPAPI (Windows only, both hosts): save/load round trip under `$TestDrive`; envelope has no
  plaintext (canary scan of the file bytes); ACL is the current user only, without inherited
  entries; Remove deletes; Remove with nothing saved returns `Removed = $false`; `-SecretRoot` must
  be absolute and local.
- Client certificates: in-memory certificates made with
  `System.Security.Cryptography.X509Certificates.CertificateRequest` (.NET Framework 4.7.2+ and
  .NET), with and without the Client Authentication EKU, expired, not yet valid; candidate function
  mocked. Cases: mode None refuses `-ClientCertificate`; zero, one and two candidates; pin found,
  pin missing, pin mismatch with `-ClientCertificate`; the seam receives `-ClientCertificate` only
  in SmartCard mode; the 403 and handshake messages carry the `clientCertificateMode` hint in mode
  None.
- Connection test: success fields; `DefaultPersona` when persona is null or persona.id is null, with
  the warning; 401 returns `State = 'TokenRejected'` without throwing.
- Endpoint lookup: EQ then STARTS_WITH for a dot-less name only; NotFound row; invalid names; more
  than `maximumLookupNames`; field fallback to Minimal with `UnavailableFields`; `-IncludePrimaryUser`
  adds both properties and uses the WithUser query, its absence omits them; a 401 on the second of
  three names gives Found / Failed / NotQueried and one warning; `Stop-KNATOperation` between names
  gives Cancelled.
- Installed applications: not found and ambiguous throw after the records are written; filtered
  query rejected -> unfiltered query and client-side filter with a warning; truncation warning.
- Computer groups: list paging; exact name null result; Contains client filter and incomplete-scan
  warning; membership with `-GroupName` and with the listed groups; the membership cap warning.
- Live question: poll loop sends `refresh` with the newest `startCursor`; success stops polling;
  deadline gives `TimedOut` with partial rows; responders matched by exact and `<input>.` names;
  initial 503 is not retried; records use Category `TaniumLiveQuestion`, `StateChanging = $true`,
  `Changed = $false`; a stopped wait records `Cancelled` with the "continues on the Tanium Server"
  note (stop simulated by throwing `PipelineStoppedException` from the mocked `Start-Sleep`).
- Operation records for cached reads: `operation.json` and `results.jsonl` under `$TestDrive`,
  Category `Tanium`, `ReadOnly = $true`, no `Changed = $true`; interrupted run closes `Interrupted`.

**TaniumReadCommands.Tests.ps1 and TaniumLiveQuestion.Tests.ps1** (0.22.0 feature stage) hold the
endpoint, installed-application, computer-group and live-question cases listed above, against a
queue-based seam mock that records each request body. Additions: paging with `after`;
`MaximumResults` truncation with later names `NotQueried`; partial GraphQL errors; the token-shaped
canary never reaching output, warnings or records; the filtered application query resolving the
endpoint first; the `maxWaitTime` fallback (and no retry for other schema errors); a poll failure;
a cooperative `Stop-KNATOperation`; and a real pipeline stop: the command runs in a child
`[powershell]` with a replaced seam and is stopped with `PowerShell.Stop()` during the wait, as
the GUI Cancel does (a thrown `PipelineStoppedException` from a mock is not equivalent).
`TaniumGateway.Tests.ps1` pins 15 query documents.

**GuiTanium.Tests.ps1** (static checks of `MainWindow.xaml` and `Show-KNATMainWindowCore.ps1`, plus
the two private UI helpers)
- The 9th tab exists with `x:Name="TaniumWorkspaceTabItem"`, `Header="Tanium (Parked)"`,
  `IsEnabled="False"` in XAML; the controller sets the header and enablement from the gate idiom.
- `TaniumApiTokenBox` is a `PasswordBox`; no `TextBox` named `*Token*`; the controller reads
  `.SecurePassword`, never `.Password`.
- Live-question controls are enabled only by the live-question gate; the sensor list is filled from
  `sensorAllowList`.
- `Ask Tanium Live Question`, `Save Tanium API Token` and `Forget Saved Tanium API Token` pass
  `-NotCancellable`; `Wait For Tanium Question Answers` does not.
- `TaniumQuestionButton`, `TaniumSaveTokenButton`, `TaniumForgetTokenButton` are not in
  `$enterActions` or `$paletteActions`; the Tanium read buttons are in `$actionButtons`.
- `ConvertFrom-KNATGuiTaniumInput` splits names on commas, semicolons, spaces and new lines, and
  rejects invalid names and over-limit lists with the field to mark.
- `Get-KNATGuiTaniumQuestionConfirmationText` states the count, the sensor, the maximum wait, that
  endpoints run the sensor, and that the question cannot be cancelled once issued.

**Existing tests to update**
- Export count 60 -> 69: `GuiOperationHistory.Tests.ps1` (line 238) and
  `GuiResponsiveWorkspace.Tests.ps1` (line 935).
- Tab count 8 -> 9: `GuiResponsiveWorkspace.Tests.ps1` (line 636).
- Not-cancellable list: add `Ask Tanium Live Question`, `Save Tanium API Token`,
  `Forget Saved Tanium API Token` (`GuiResponsiveWorkspace.Tests.ps1` lines 707-727).
- Enter allow-list: add `TaniumEndpointButton`, `TaniumInstalledApplicationsButton`,
  `TaniumGroupsButton` (lines 730-740).
- `Gui.Tests.ps1` required controls; the existing "controller contains no `Invoke-WebRequest`" test
  stays as it is.
- Configuration tests that pin the fail-closed warning text, if any.

Both hosts must pass the full suite: Windows PowerShell 5.1 and PowerShell 7.

### 12.2 Live smoke test (operator-run, manual)

`Tests\Manual\Invoke-KNATTaniumSmokeTest.ps1`. Outside `Tests\Unit`, so
`dev-tools\run-pester.ps1` never runs it, and the self-tests do not call it.

Parameters: `-ServerUrl` (mandatory), `-OperationRoot` (mandatory, absolute, local, must not be
inside `<Documents>\KNAT` - resolved with `[Environment]::GetFolderPath('MyDocuments')` - nor inside
the source tree), `-AcknowledgeTaniumContact` (mandatory switch), `-ClientCertificateMode None |
SmartCard` (default None), `-ClientCertificateThumbprint`, `-TestComputerName` (default
`$env:COMPUTERNAME`), `-IncludeLiveQuestion` (switch), `-LiveQuestionSensor` (default
`'Computer Name'`), `-ApiToken [SecureString]` (prompted with `Read-Host -AsSecureString` when
omitted). It builds an in-memory configuration from the shipped defaults with the Tanium keys set
from its parameters; it never reads or writes `knat.user.json`. It writes a text report to
`<OperationRoot>\tanium-smoke-<yyyyMMdd-HHmmss>.txt` and to the console; the report contains no
token (canary-style scan of the report before it is written).

Steps (each reports PASS, FAIL or INFO with details):

1. Environment: PowerShell edition and version, `SecurityProtocol` before and after the first
   request (5.1), proxy for the server URL (`[Net.WebRequest]::GetSystemWebProxy().GetProxy()`).
2. Client certificate (SmartCard mode): eligible candidates and the one chosen. Then the operator is
   asked to note whether a PIN prompt appeared, where, and how many times during the run (this
   cannot be automated).
3. `Test-KNATTaniumConnection`: state, server time, user, persona, default-persona flag, latency.
4. Schema checks with `KnatSchemaType` / `KnatSchemaQueryArguments`: `Endpoint` has every field
   KNAT requests; `EndpointFieldFilter` input fields (reports whether `any` or `or` exists);
   `Cursor` exists; the `endpoints` argument types; the `ts` source input type and whether it has
   `expectedCount`, `stableWaitTime`, `maxWaitTime`, `maxAge`; `ComputerGroup` fields. If
   introspection is refused, it says to check the Documentation Explorer.
5. `Get-KNATTaniumEndpoint` for the short name, the FQDN, and an upper-case and a lower-case form:
   reports the stored name format and whether EQ is case-sensitive; reports `UnavailableFields`.
6. `Get-KNATTaniumInstalledApplication` limited to 10, then with `-NameFilter 'Tanium'`: reports
   whether the server-side CONTAINS filter was accepted.
7. `Get-KNATTaniumComputerGroup` limited to 10; an exact lookup of the first name and of a name that
   does not exist (reports null versus error); membership of the test computer against those
   groups (`-GroupName`), compared by the operator with the Console.
8. Only with `-IncludeLiveQuestion`, after a `Read-Host` "type YES": one live question for the test
   computer only, with the given sensor (added to the in-memory allow-list); prints every
   `collectionInfo` poll, the elapsed time and whether it completed; then reminds the operator that
   the question appears in the Console's question history.

Not testable by the script (listed in its output): 3xx handling, 503 handling, token expiry,
module logging content.

### 12.3 Self-test and packaging

- Export lists changed together: `KNAT.psd1` `FunctionsToExport`, `KNAT.psm1`
  `$script:KNATPublicFunctions`, `Tests\Invoke-KNATFoundationSelfTest.ps1` `$expectedFunctions`.
- Foundation self-test additions: the new required files; "Tanium API gates ship closed";
  "No certificate bypass text in source"; "Tanium query constants are query-only"; "Only the
  Tanium seam calls Invoke-WebRequest"; "Diagnostic snapshot reports no Tanium network activity";
  the Tanium parking boundary (mirrors the DRA check: gate idiom text,
  `Header="Tanium (Parked)"`); and a call of `Get-KNATTaniumEndpoint` with the shipped (closed)
  configuration that must fail with `KNAT_TANIUM_DISABLED`. The gate check runs before any network
  code, so this needs no mock. The self-test runs the same check for
  `Get-KNATTaniumInstalledApplication`, `Get-KNATTaniumComputerGroup` and
  `Invoke-KNATTaniumQuestion`, and checks that no operation record was written.
- Packaging: `build-tools.ps1 -Action WriteFileList` then `CheckFileList`; inventory last
  (`WriteInventory`, `CheckInventory`, LF). Every other file ASCII, CRLF, no BOM.

---

## 13. GUI: the Tanium tab

### 13.1 Placement and gates

- 9th workspace tab after "DRA (Parked)": `<TabItem x:Name="TaniumWorkspaceTabItem"
  Header="Tanium (Parked)" Tag="{StaticResource IconPause}" IsEnabled="False"
  AutomationProperties.HelpText="Tanium Gateway: cached endpoint data, groups and live questions">`.
- Gates are computed once at startup next to the DRA gates:
  `$taniumApiEnabled = ($effectiveConfiguration.Tanium.enabled -is [bool] -and
  $effectiveConfiguration.Tanium.enabled -and $effectiveConfiguration.Tanium.api.enabled -is [bool]
  -and $effectiveConfiguration.Tanium.api.enabled)`, then `$taniumLiveQuestionsEnabled` and
  `$taniumTokenPersistenceEnabled` with the same idiom.
  **As built:** the effective configuration is an ordered dictionary, and under strict mode dot
  access to a missing key (`Tanium.api` absent) throws. The window therefore reads the gates
  through `Get-KNATTaniumApiSettings` (dictionary indexers) and keeps the Boolean-only rule:
  `$taniumApiEnabled = ($taniumSettings.GateOpen -is [bool] -and $taniumSettings.GateOpen)`, and
  the same for `LiveQuestionsAllowed` and `TokenPersistenceAllowed`, each also requiring
  `$taniumApiEnabled`. Text such as `"true"` keeps a gate closed (`GuiTanium.Tests.ps1`).
- Enabled: header `Tanium`, Tag = a new geometry `IconNodes`
  (`M6,6 A2,2 0 1 1 6,6.01 Z M18,6 A2,2 0 1 1 18,6.01 Z M12,18 A2,2 0 1 1 12,18.01 Z M7.5,7.5
  L10.8,16.2 M16.5,7.5 L13.2,16.2 M8,6 H16`), as DRA switches to `IconLock`. No new brush keys, so
  the High Contrast map is unchanged.
- `Ctrl+9` selects the tab: the handler range becomes `D1..D9`, the palette shows `Ctrl+9`, and the
  shortcut sheet says `Ctrl+1 ... 9`.
- With nine tabs the tab row needs a window about 1330 DIP wide (1280 with Tanium open), so it
  wraps onto two rows at the 1240 default (UI-DESIGN-GUIDE section 12).

### 13.2 Layout

Same pattern as the other tabs: `ScrollViewer` -> `Grid` bound to `ViewportWidth` with
`MinWidth="700"`, existing styles only (UI-DESIGN-GUIDE).

```
+- Connection -------------------------------------------------------------+
| Server        https://tanium.example.mil   (TaniumServerText, read-only)  |
| API token     [**************]  (TaniumApiTokenBox, PasswordBox)          |
|               TaniumTokenHintText: "Leave empty to use the saved token."  |
|               (shown only when persistence is on and a token is saved)    |
| Certificate   [CN=DOE.JOHN... exp 2027-03-01 v] [Find certificates]       |
|               (TaniumCertificateComboBox, TaniumFindCertificatesButton;   |
|                row shown only in SmartCard mode)                          |
| [Test connection] [Save token] [Forget saved token]                       |
|  TaniumTestConnectionButton, TaniumSaveTokenButton (persistence on),      |
|  TaniumForgetTokenButton (persistence on, or a saved token exists)        |
| TaniumConnectionStatusText: user, persona, latency, last test time        |
+- Endpoints (cached Tanium data) -----------------------------------------+
| Computer names [PC1, PC2 ...........]  (TaniumComputerNameTextBox)        |
| [ ] Include primary user and last logged-in user                          |
|     (TaniumIncludePrimaryUserCheckBox, unchecked by default)              |
| [Look up endpoints] (TaniumEndpointButton)                                |
| Application name contains [........] (TaniumApplicationFilterTextBox)     |
| [Installed applications] (TaniumInstalledApplicationsButton; one name)    |
+- Computer groups --------------------------------------------------------+
| Group name [..........] [Exact v] (TaniumGroupNameTextBox,                |
|                                    TaniumGroupNameMatchComboBox)          |
| [List groups] (TaniumGroupsButton)                                        |
| [Groups for computer] (TaniumGroupMembershipButton; uses the first        |
|                        computer name above)                               |
+- Live question ----------------------------------------------------------+
| TaniumQuestionHintText: "Disabled by configuration                        |
|   (Tanium.api.allowLiveQuestions)." or "Endpoints run the selected sensor.|
|   At most 25 computers. A question cannot be cancelled once issued."      |
| Computers [..........] (TaniumQuestionTargetsTextBox)                     |
| Sensor    [Computer Name v] (TaniumQuestionSensorComboBox, allow-list)    |
| [Ask live question] (TaniumQuestionButton)                                |
+---------------------------------------------------------------------------+
```

Results go to the shared Table / JSON / Session History panes and export, as for every other tab.

**As built (0.22.0), differences from the sketch above:**

- `TaniumConnectionStatusText` sits at the top of the Connection section (above the server row),
  so the parked text and the last test result are the first thing on the tab.
- There is no `TaniumSaveTokenButton`. With `allowTokenPersistence`, a **Remember on this PC**
  check box (`TaniumRememberTokenCheckBox`) appears; when it is checked, a successful Test
  Connection with a typed token starts `Save Tanium API Token` automatically (not cancellable).
  The token is therefore saved only after Tanium has accepted it, and the box is then unchecked.
  **Forget Saved Token** is visible when persistence is on or a saved token exists, and enabled
  only while a saved token exists.
- The certificate row (`TaniumCertificatePanel`) is shown only in `SmartCard` mode without a
  pinned `clientCertificateThumbprint`; with a pin the pinned certificate is used and the picker
  stays hidden. The list starts with "Automatic" (the command chooses), and when exactly one
  certificate is found it is selected.
- **Installed Applications** and **Groups for Computer** take exactly one name from the computer
  names field and refuse a list (instead of silently using the first name).

### 13.3 Controller wiring (`Show-KNATMainWindowCore.ps1`)

- All new controls go into `$requiredControls`; every Tanium button into `$actionButtons`;
  gate-dependent enablement is applied in `$setBusy`.
- Prepare on the UI thread with `ConvertFrom-KNATGuiTaniumInput` (`$failInput` marks the field).
  Work runs in the worker with `-Variables @{ Configuration = $Configuration; ApiToken = <SecureString
  or $null>; ClientCertificate = <selected X509Certificate2 or $null>; ... }`. `ApiToken` is
  `$controls.TaniumApiTokenBox.SecurePassword` when the box is not empty, otherwise `$null` (the
  command then uses the saved token, if allowed). The work body disposes the SecureString in
  `finally`. Work bodies pass `-WarningVariable` and copy warnings into `$ActionPayload.Warnings`.
- On `KNAT_TANIUM_TOKEN_REJECTED` the work sets `$ActionPayload.TaniumTokenRejected = $true` and
  `OnComplete` clears the PasswordBox.
- Follow-up actions use `$state.ChainedAction`: an `OnComplete` callback stores a script block
  there, and `$completeAction` runs it once after the busy state is left (after `setBusy $false`),
  so the follow-up starts as a normal action. Test Connection chains the save; Ask chains the wait.
- Actions:

| Button | Action name | Cancellable |
|---|---|---|
| TaniumFindCertificatesButton | `Find Tanium Client Certificates` (fills the combo in OnComplete) | yes |
| TaniumTestConnectionButton | `Test Tanium Connection` | yes |
| TaniumEndpointButton | `Look Up Tanium Endpoints` | yes |
| TaniumInstalledApplicationsButton | `Get Tanium Installed Applications` | yes |
| TaniumGroupsButton | `List Tanium Computer Groups` | yes |
| TaniumGroupMembershipButton | `Get Tanium Groups For Computer` | yes |
| (after Test Connection, Remember checked) | `Save Tanium API Token` (`Save-KNATTaniumApiToken -Confirm:$false`) | **no** |
| TaniumForgetTokenButton | `Forget Saved Tanium API Token` after a Yes/No dialog (default No) | **no** |
| TaniumQuestionButton | `Ask Tanium Live Question` (`Start-KNATTaniumQuestion`) | **no** |
| (automatic) | `Wait For Tanium Question Answers` (`Wait-KNATTaniumQuestion`) | yes |

- Live question: the click shows a warning `MessageBox` (Yes/No, default No) with the text from
  `Get-KNATGuiTaniumQuestionConfirmationText`. On Yes, `Ask Tanium Live Question` runs with
  `-NotCancellable`; its OnComplete stores the `QuestionState` from `$ActionPayload` and starts
  `Wait For Tanium Question Answers` (cancellable; its own SecureString copy is taken again from the
  box, or the saved token is used). Cancelling the wait records `Cancelled` and the status bar says
  the question continues on the server until it expires. If the token box was cleared between the
  two actions and no saved token is allowed, the wait fails with `KNAT_TANIUM_TOKEN_REQUIRED` and
  the operation is closed `Failed` with the same note.
- Keyboard: `$enterActions` gains `TaniumComputerNameTextBox = 'TaniumEndpointButton'`,
  `TaniumApplicationFilterTextBox = 'TaniumInstalledApplicationsButton'`,
  `TaniumGroupNameTextBox = 'TaniumGroupsButton'`. `$paletteActions` gains
  `TaniumTestConnectionButton`, `TaniumEndpointButton`, `TaniumInstalledApplicationsButton`,
  `TaniumGroupsButton`, `TaniumGroupMembershipButton`. Never the question, save or forget buttons.
- The token box is never part of recent targets, the palette, clipboard helpers or Session History
  text. The controller reads only `SecurePassword` (a new copy each time, disposed), never
  `Password`, and clears the box when the window closes.
- **Unverified in the GUI:** the Test, Save, Ask, Wait (including cancelling it) and Forget flows,
  and the CAC PIN prompt during a GUI action, are covered by unit tests with the network seam
  mocked and by offscreen renders only; they have not been run against a real Tanium Server
  [Unverified - check on NIPR].

---

## 14. Operator guide

### 14.1 What the Tanium administrators must set up

1. **Gateway available.** Tanium Gateway installed with its dependencies (TDS, the System User
   Service), reachable as `https://<TaniumServer>/plugin/products/gateway/graphql` from the
   operator workstations [GW p.22, p.35-39, p.49].
2. **A persona for KNAT, per Tanium's recipe** "Create a persona limited to submitting only query
   requests" [GW p.44]: a custom role with Gateway API EXECUTE; for questions, Interact - Ask
   Dynamic Questions plus Platform Content Filter Group READ and Sensor READ; for actions,
   Platform Content Action, Filter Group, Package and Sensor READ; then a persona with that role and
   the user, user-group and computer-group assignments the site wants. Be precise about what this
   does:
   - It limits **Tanium Core Platform question and action permissions**. Tanium says other
     solutions "might need additional read-only permissions" [GW p.44]. It does not make every
     mutation fail.
   - It includes Ask Dynamic Questions, so a token on this persona **can issue live questions**.
     KNAT's own gate (`Tanium.api.allowLiveQuestions`, shipped false) and allow-list are the primary
     control for live questions. If the site uses only cached reads, ask Tanium whether a variant
     without Ask Dynamic Questions still allows TDS reads [Unverified - check on NIPR].
   - The recipe does not list Token - Use, which the Gateway User role has [GW p.40]. Check whether
     a token bound to this persona can authenticate without it [Unverified - check on NIPR].
   - Computer-group assignments on the persona limit which endpoints KNAT can see.
3. **One API token per operator**, created by the operator's own Tanium account and bound to that
   persona (Administration > Permissions > API Tokens). Server-side audit then names the person.
   Tokens expire; agree the lifetime with the site and rotate in the Console. KNAT never creates,
   rotates or revokes tokens.
4. **Trusted IP addresses.** Each token carries a trusted IP/CIDR list [GW p.175 example
   `trustedIPAddresses`]. Add the operator workstation subnets (DHCP). That a request from another
   address is rejected with 401 is [Unverified - check on NIPR].
5. **CAC/PIV.** If the Tanium Server enforces smart-card authentication, either (a) confirm that the
   server accepts the operator's PIV client certificate together with the API token for Gateway
   requests, and the operators set `clientCertificateMode` to `SmartCard`; or (b) exempt the
   operator workstations according to the Tanium smart-card configuration. Which one works on this
   server is [Unverified - check on NIPR].
6. **Server certificate.** The Tanium Server certificate must chain to a CA that Windows trusts on
   the workstations (DoD PKI via the site's normal root distribution). A self-signed default
   certificate is refused; KNAT has no bypass.
7. **Sensors for live questions.** If live questions are approved, agree the sensor names for
   `liveQuestion.sensorAllowList` (sensors without parameters only in 0.22.0).
8. **Local approval.** KNAT now handles an API credential. The site's security officer should
   approve the use of a Tanium API token on the workstations and, if wanted, DPAPI persistence.

### 14.2 What the KNAT operator does

Since 0.24.0 the operator does this in the Tanium tab, with no file to edit: type the Tanium
Server address and select Save Address; select "How to get an API key" for the Console steps;
paste the key, enter when it expires (a date or the number of days), and select Test
Connection. KNAT saves the key for the Windows account and warns before the expiry date. The
steps below still work and are what the tab does.

1. In `knat.user.json` set `Tanium.api.enabled` to `true` and `Tanium.api.serverUrl` to
   `https://<TaniumServer FQDN>`; leave `Tanium.enabled` true. Optionally set
   `clientCertificateMode` to `SmartCard` (and a thumbprint pin), `allowTokenPersistence`, and -
   only with approval - `allowLiveQuestions` and the allow-list.
2. Restart KNAT. The tab changes from "Tanium (Parked)" to "Tanium".
3. Paste the token into the API token box (or use `Read-Host -AsSecureString` on the command line)
   and run Test connection. Check the user and persona shown.
4. Optional: Save token (DPAPI, this Windows account only). Forget saved token removes it.

### 14.3 What KNAT never does

Send a mutation; follow a redirect; bypass or relax certificate validation; store a token in
configuration, logs, operation records, support bundles or exports; use a username or password;
register sensors; run requests in parallel; retry the request that issues a live question; request
silent uninstall strings or group expressions.

---

## 15. Verify on NIPR (only a real server can confirm)

| # | Item | How | Fallback if wrong |
|---|---|---|---|
| 1 | Gateway answers on the Tanium Server FQDN on 443 (not only the Module Server) | smoke step 3 | set `serverUrl` to the host that answers |
| 2 | HTTP status when Gateway is missing or stopped (404 and 502 assumed) | not tested by the smoke script; note the real error if it happens | message text only |
| 3 | Token authentication works for a persona built from the recipe without Token - Use | smoke step 3 | admins add Token - Use |
| 4 | Cached reads work without Ask Dynamic Questions | Tanium admin test | keep the full recipe |
| 5 | Endpoint `name` is FQDN or short; EQ/STARTS_WITH case sensitivity | smoke step 5 | adjust matching in a hotfix |
| 6 | Every requested endpoint field is registered in TDS | smoke steps 4-5 (`UnavailableFields`) | Minimal fallback already ships |
| 7 | `any: true` (reference) versus `or: true` (p.28 prose) for OR filters | smoke step 4 (`EndpointFieldFilter` input fields) | switch the live filter key |
| 8 | CONTAINS accepted in the installed-applications field filter | smoke step 6 | client-side filter already ships |
| 9 | Exact group lookup of a missing name returns null or an error | smoke step 7 | both handled |
| 10 | `memberOf` on TDS matches Console membership for all group types | smoke step 7, compare with Console | document the limit |
| 11 | Meaning of `expectedCount`, `stableWaitTime`; existence, unit and meaning of `maxWaitTime` (KNAT sends it); whether the server holds the response open until it | smoke steps 4 and 8; Documentation Explorer | NoMaxWait documents already ship; the client deadline stays |
| 12 | `refresh` reuses the issued question (no second question in history) | smoke step 8; Console question history | document |
| 13 | Introspection allowed for token callers | smoke step 4 | use the Documentation Explorer |
| 14 | Smart card: PIN prompt appears from the GUI worker, is not hidden, how often it appears (5.1 vs 7) | smoke step 2 plus GUI use | document; consider a connection-reuse change |
| 15 | Tanium accepts the token header together with the client certificate under CAC enforcement | smoke step 3 in SmartCard mode | workstation exemption (14.1 item 5b) |
| 16 | TLS failures map to TLS_TRUST / TLS_HANDSHAKE / 403 as designed | observe real failures | adjust mapping |
| 17 | Proxy behavior on NIPR workstations | smoke step 1 | site proxy bypass for the Tanium host |
| 18 | Module Logging (4103) and Transcription never contain the token | run KNAT on a STIG host, read the event log | none needed if confirmed |
| 19 | Token lifetime and trusted-IP behavior on this server (401 from an untrusted address) | admin check | message text only |
| 20 | Windows PowerShell 5.1 `ConvertFrom-Json` handles the largest page (pageSize 100) | smoke steps 5-7 | lower `pageSize` |
| 21 | A schema rejection of `maxWaitTime` issues no question, so asking again without it is safe | smoke step 8 against a server without `maxWaitTime`, Console question history | remove the fallback and report the error |
| 22 | `memberOf` exists on this Gateway version (otherwise `KNAT_TANIUM_SCHEMA_MISMATCH`) | smoke step 7 | document the minimum Gateway version |
| 23 | A field filter on `installedApplications` drops endpoints without a match, as the guide says | smoke step 6 | resolution-first flow already ships |

| 24 | 0.24.0: `EndpointFieldFilter` accepts `{sensor: {name}, op, value}` on stored (TDS) data, and which error an unregistered sensor gives (`validation_unregistered` assumed) | Tanium tab > Find computers > Any sensor, with a registered and an unregistered sensor | adjust the filter or the error mapping in a hotfix |
| 25 | 0.24.0: field paths `serialNumber`, `ipAddress`, `macAddresses`, `lastLoggedInUser`, `manufacturer`, `model`, `os.name`, `domainName` are filterable, and with which operators (CONTAINS on each) | Find computers with each field and match | remove the field or match that Tanium refuses |
| 26 | 0.24.0: the `sensors` query pages with `first`/`after`, and its nodes have `category`, `harvested`, `hidden` | Load Sensor List (a warning says when KNAT fell back to names only) | the names-only fallback already ships; the sensor name can always be typed |

The `[Inferred]` items in sections 6-10 that are not in this table are behaviors of PowerShell or
.NET that the unit tests cover on both hosts.

---

## 16. Implementation sequence

1. Configuration keys, validation, fail-closed reset, Config README; configuration tests.
2. Private transport: settings, gates, failure builder, scrubber, token format, TLS decision, seam,
   web-error normalizer, query constants, GraphQL invoker, error mapping, JSON accessor, dates,
   paging; gateway tests.
3. Token persistence and client certificates (private and the three local public commands);
   tests.
4. Connection test, endpoint lookup, installed applications, computer groups, operation records;
   command tests.
5. Live question (Start/Wait, public command); tests.
6. Diagnostics snapshot block and support-bundle guard; tests.
7. GUI tab, controller wiring, private UI helpers; GUI tests and the pinned-test updates; offscreen
   render of both the parked and the enabled tab.
8. Export lists, self-test additions, manual smoke test and its README, docs, CHANGELOG, README,
   version; FileList; inventory last; full Pester and self-tests on 5.1 and 7.

---

## 17. Record of reviewer corrections and unsupported claims

Review corrections:

| Item | Applied in |
|---|---|
| [high] Live question breaks the read-only convention; Medium impact never prompts; cancelling does not stop the question | ConfirmImpact High (5.7); Category `TaniumLiveQuestion` with `-StateChanging`, `Changed = $false` (9.6); GUI issue step `-NotCancellable`, wait step cancellable, pinned test updated (13.3, 12.1) |
| [high] Persona described as stronger than documented; Ask Dynamic Questions; Token - Use | Reworded (14.1 item 2); KNAT gate is the primary control; Token - Use and the no-Ask variant are Verify items 3-4 |
| [medium] Token delivery inconsistent; hidden session | Every network command takes `-ApiToken` or the saved token; no Connect/Disconnect, no `$script:` session; copies disposed (5, 6.1, 13.3) |
| [medium] TLS opt-in narrows protocols from SystemDefault | Rule in 8.2 with a pure, tested decision function |
| [medium] maxWaitTime missing | Documented in 2 and 9.5; checked by smoke step 4 and Verify item 11; client deadline kept as the bound until confirmed |
| [medium] Wrong certainty labels (a)-(e) | (a) 404 is [Inferred] (10); (b) TDS wording (3.1); (c) username/password not used and not claimed unsupported (2); (d) `Cursor`, `EndpointFieldFilter`, enum strings documented (2); (e) persona id null (5.3) |
| [medium] First release too large | Superseded by the owner decision to ship all four features in 0.22.0. Applied where it still fits: only keys that ship are added; no myAPITokens matching, no reserved enum, no REST fallback gate, no graphqlPath, no maxAge, no cached sensor reads |
| [medium] Token leaks through string parameters and logging; exact-value scrubbing | SecureString-only rule and AST scan (6.3, 12.1); pattern-only scrubbing (6.4); logging caveat and Verify item 18 |
| [medium] Parsing not strict-mode safe | Accessor and rules (9.2); tests for data:null, missing edges, null node (12.1) |
| [low] Redirects and host differences | `-MaximumRedirection 0`, 3xx row, Location host only, both host shapes tested (8.1, 8.5, 10, 12.1) |
| [low] Smoke test vs data root and query guard; impossible UTF-8 test | `-OperationRoot` required outside `Documents\KNAT` (12.2); introspection as named constants (7); UTF-8 test through the application NameFilter (12.1) |
| [low] Pinned tests not named; closed-gate rule contradictions | Listed in 12.1 and 12.3; Provider, Remove and client-certificate listing exempt from the closed-gate throw (5.1, 5.2, 5.9) |
| [low] maxAgeSeconds threshold presented as Tanium's | maxAge removed from 0.22.0 (3.2, 9.5) |

Claims the reviewer found unsupported:

| Claim | Resolution |
|---|---|
| "If Gateway is missing, the path returns 404 or 502" | 404 meaning is [Inferred]; 502 is tied to the System User / Gateway services as documented (10) |
| Under the read-only persona "mutations fail on the server" | Reworded to Tanium's scope (14.1) |
| TDS "does not ask endpoints anything" | Reworded: TDS collects registered sensors continuously; KNAT's query triggers no new collection (3.1) |
| Username/password "no longer supported for API integrations" | Not claimed; KNAT simply does not use it (2, 3.2) |
| TLS opt-in "never removes protocols" | Replaced by the SystemDefault rule (8.2) |
| Medium impact "shows target count and sensors" | ConfirmImpact High (5.7) |
| maxAgeSeconds 0-or-60 "to avoid the load warning" | maxAge not used (9.5) |
| myAPITokens matching by persona and last-used time | Dropped (3.2) |
| `Cursor`, `EndpointFieldFilter`, enum strings in variables marked inferred | Marked documented (2) |
| maxWaitTime left out | Adopted in the feature stage (7, 9.5, 9.6), with a fallback and the client deadline; Verify items 11 and 21 |

Changes made while implementing the four data features (0.22.0 feature stage):

| Change | Why | Where |
|---|---|---|
| `maxWaitTime` sent, bounded by KNAT's deadline and 75% of `timeoutSeconds`; NoMaxWait documents and a one-time re-ask on a schema rejection that names it | the owner asked for the documented `source.ts` options; the guide shows `maxWaitTime` only in one example | 7, 9.5, 9.6 |
| Installed applications with `-NameFilter` resolve the endpoint first | a field filter removes endpoints without a matching application [GW p.29-30], which would turn "no matching application" into "computer not found" | 5.5 |
| New code `KNAT_TANIUM_GROUP_NOT_FOUND` | exact group lookup needs a stable target-result code | 5.6, 10 |
| `NotQueried` and `Cancelled` endpoint rows carry the reason in `ErrorMessage` | the reason is otherwise only in a warning | 5.4 |
| Live question returns one row per matching endpoint | a short name can match several endpoints; collapsing them would hide answers | 5.7 |
| Poll count bound in the wait loop | finite loop and deterministic tests | 9.6 |
| Documents redirection and DoD roots presented as facts | Both labelled [Inferred] / [Unverified] (6.5, 8.2, 14.1) |
