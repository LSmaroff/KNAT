function Read-KNATJsonFile {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "JSON configuration file was not found: $Path"
    }

    try {
        $content = [IO.File]::ReadAllText($Path)
        if ([string]::IsNullOrWhiteSpace($content)) {
            throw 'The file is empty.'
        }

        $parsed = ConvertFrom-Json -InputObject $content -ErrorAction Stop
        return ConvertTo-KNATDictionary -InputObject $parsed
    }
    catch {
        throw "Failed to parse JSON configuration file '$Path'. $($_.Exception.Message)"
    }
}
