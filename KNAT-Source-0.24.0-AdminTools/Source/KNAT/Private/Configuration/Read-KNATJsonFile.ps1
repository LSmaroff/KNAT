function Read-KNATJsonFile {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        # Configuration files must hold one top-level JSON object. Without this switch any JSON
        # value is returned, as for the operation, checkpoint, and progress records.
        [switch]$RequireObject
    )

    # One absolute path for every check and read below: Test-Path and .NET resolve relative
    # paths against different directories.
    $Path = Resolve-KNATFileSystemPath -Path $Path
    if ([IO.Directory]::Exists($Path)) {
        throw "JSON configuration file was not found: $Path"
    }

    # The shared read never blocks another session's append or File.Replace, and it retries the
    # short window in which File.Replace swaps the file.
    try {
        $content = Read-KNATSharedTextFile -Path $Path
    }
    catch [System.IO.FileNotFoundException], [System.IO.DirectoryNotFoundException] {
        throw "JSON configuration file was not found: $Path"
    }
    catch {
        throw "Failed to read JSON configuration file '$Path'. $($_.Exception.Message)"
    }

    try {
        if ([string]::IsNullOrWhiteSpace($content)) {
            throw 'The file is empty.'
        }

        $convertParameters = @{
            InputObject = $content
            ErrorAction = 'Stop'
        }
        # PowerShell 7 returns the elements of a top-level array one by one, so '[{...}]' would
        # look like an object. Windows PowerShell 5.1 has no NoEnumerate and never enumerates.
        if ($RequireObject -and (Get-Command -Name ConvertFrom-Json).Parameters.ContainsKey('NoEnumerate')) {
            $convertParameters['NoEnumerate'] = $true
        }
        try {
            $parsed = ConvertFrom-Json @convertParameters
        }
        catch {
            # Windows PowerShell 5.1 parser messages repeat the file content.
            throw (ConvertTo-KNATSafeJsonErrorDetail -Message $_.Exception.Message -Content $content)
        }

        $result = ConvertTo-KNATDictionary -InputObject $parsed
        if ($RequireObject -and $result -isnot [System.Collections.IDictionary]) {
            throw 'The file must contain one top-level JSON object.'
        }
        # The comma keeps a top-level array as one value, as before.
        return ,$result
    }
    catch {
        throw "Failed to parse JSON configuration file '$Path'. $($_.Exception.Message)"
    }
}
