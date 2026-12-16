function ConvertFrom-KNATGuiTaniumInput {
    <#
    .SYNOPSIS
        Reads and checks one Tanium tab field on the window thread, before any work starts.

    .DESCRIPTION
        -Kind decides the rule:
        - ComputerList: names separated by commas, semicolons, spaces, tabs or new lines. Blank
          entries and case-insensitive duplicates are removed (the first spelling is kept).
          Each name must match ^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$ (a host name or an FQDN). At
          least one name is required; more than -Maximum is refused, naming -LimitName.
        - Computer: the same rule, for exactly one name.
        - GroupName: the whole trimmed text, 1 to 256 characters without control characters.
          Empty is allowed unless -Required.
        - ApplicationFilter: the whole trimmed text, 1 to 128 characters without control
          characters. Empty is allowed unless -Required.
        The same rules are enforced again by the Tanium commands; checking here lets the window
        mark the field instead of starting a run that would fail.

        Never throws for bad input. Returns a KNAT.GuiTaniumInput object: Succeeded, Values
        (the names, or the one text value, as an array), Value (the first value or $null),
        Field (the -Field given, so the caller can mark it) and Message (why the input was
        refused, or $null). Entered text is repeated in a message only up to 64 characters, with
        control characters replaced.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [ValidateSet('ComputerList', 'Computer', 'GroupName', 'ApplicationFilter')]
        [string]$Kind,

        [ValidateRange(1, 5000)]
        [int]$Maximum = 25,

        [ValidateNotNullOrEmpty()]
        [string]$LimitName = 'Tanium.api.maximumLookupNames',

        [switch]$Required,

        [AllowNull()]
        [object]$Field
    )

    $newResult = {
        # Message stays $null when the input is accepted ([string] would turn $null into '').
        param([bool]$Succeeded, [string[]]$Values, [AllowNull()][object]$Message)
        $valueList = @($Values | Where-Object { $null -ne $_ })
        $first = $null
        if ($valueList.Count -gt 0) {
            $first = $valueList[0]
        }
        $result = [pscustomobject]@{
            Succeeded = $Succeeded
            Values    = [string[]]$valueList
            Value     = $first
            Field     = $Field
            Message   = $Message
        }
        $result.PSObject.TypeNames.Insert(0, 'KNAT.GuiTaniumInput')
        return $result
    }
    $show = {
        param([string]$Value)
        $shown = if ($Value.Length -gt 64) { $Value.Substring(0, 64) + '...' } else { $Value }
        return ($shown -replace '\p{Cc}', '?')
    }

    $source = if ($null -eq $Text) { '' } else { $Text }

    if ($Kind -eq 'GroupName' -or $Kind -eq 'ApplicationFilter') {
        $value = $source.Trim()
        $label = if ($Kind -eq 'GroupName') { 'computer group name' } else { 'application name filter' }
        $limit = if ($Kind -eq 'GroupName') { 256 } else { 128 }
        if ($value.Length -eq 0) {
            if ($Required) {
                return (& $newResult $false @() ("Enter a {0}." -f $label))
            }
            return (& $newResult $true @() $null)
        }
        if ($value.Length -gt $limit -or $value -match '\p{Cc}') {
            return (& $newResult $false @() ("The {0} must be 1 to {1} characters without control characters." -f $label, $limit))
        }
        return (& $newResult $true @($value) $null)
    }

    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $names = New-Object 'System.Collections.Generic.List[string]'
    foreach ($entry in ($source -split '[,;\s]+')) {
        if ($entry.Length -eq 0) {
            continue
        }
        if ($entry -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$') {
            return (& $newResult $false @() ("'{0}' is not a valid computer name. Use a host name or a fully qualified name: letters, digits, dots, hyphens and underscores, starting with a letter or digit, at most 255 characters." -f (& $show $entry)))
        }
        if ($seen.Add($entry)) {
            $names.Add($entry)
        }
    }

    if ($Kind -eq 'Computer') {
        if ($names.Count -eq 0) {
            return (& $newResult $false @() 'Enter one computer name.')
        }
        if ($names.Count -gt 1) {
            return (& $newResult $false @() ("{0} computer names were entered. This action reads one computer at a time; enter one name." -f $names.Count))
        }
        return (& $newResult $true $names.ToArray() $null)
    }

    if ($names.Count -eq 0) {
        return (& $newResult $false @() 'Enter at least one computer name.')
    }
    if ($names.Count -gt $Maximum) {
        return (& $newResult $false @() ("{0} computer names were entered; at most {1} are allowed ({2})." -f $names.Count, $Maximum, $LimitName))
    }
    return (& $newResult $true $names.ToArray() $null)
}
