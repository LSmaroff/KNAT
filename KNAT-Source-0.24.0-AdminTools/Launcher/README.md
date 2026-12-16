# KNAT Launcher

The launcher resolves an installed active-version pointer or the development module,
validates the selected manifest, imports KNAT, and starts command-line or GUI mode.

Version 0.10.0 passes GUI selection to the module. Use `-Mode Gui` to open the WPF
workspace or add `-NoGuiShow -PassThru` to validate GUI readiness without opening a window.

Since 0.21.1 the launcher also works from folders whose path contains square brackets (for
example `KNAT [Prod]`), unless PowerShell's wildcard reading of that path also matches another
folder (for example `KNAT P` next to it); then it refuses to start and names that folder. A
path with an unmatched `[` (a `[` with no closing `]` after it, an empty `[]` included) is also
refused by name. A lone `]` is read literally and works. After import, the launcher checks
that the module came from the validated folder, also when `-ModulePath` is given in 8.3
short-name form (for example `C:\PROGRA~1\...`).

`Application\Current.json` must be one JSON object with `schemaVersion` set to the text `"1.0"`
and `activeVersion` set to text in the form `n.n.n` or `n.n.n.n`. An empty, partial, or
malformed pointer stops the launcher with a message that names the file.
