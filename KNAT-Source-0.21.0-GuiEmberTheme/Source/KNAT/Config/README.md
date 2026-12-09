# KNAT configuration

`default.settings.json` contains shipped defaults and the supported property shape.
User overrides are partial JSON objects stored outside the installed application.
Unknown properties are rejected so spelling mistakes do not silently create unused
settings. Site-specific values remain empty until supplied through user configuration.


`DRA` settings control optional provider enablement, installer prompting, the separate
state-changing group-move gate, default domain, server hints, ports, and timeout. Empty server values preserve vendor defaults. KNAT never
uses configuration to bypass certificate validation or store credentials.


## Version 0.16.0 DRA parking

The shipped `DRA.enabled`, `DRA.allowInstallPrompt`, and `DRA.allowGroupMove` values are false. DRA source remains
available for later development, but the default application performs no DRA discovery,
installation prompt, query, or handoff action.
