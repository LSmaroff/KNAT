function Write-KNATJsonFile {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [object]$InputObject
    )

    # One absolute path for every check, write, and clean-up below: PowerShell and .NET resolve
    # relative paths against different directories.
    $Path = Resolve-KNATFileSystemPath -Path $Path
    $parent = [IO.Path]::GetDirectoryName($Path)
    if ([string]::IsNullOrWhiteSpace($parent)) {
        throw "A parent directory is required for JSON output path '$Path'."
    }
    if (-not [IO.Directory]::Exists($parent)) {
        $null = [IO.Directory]::CreateDirectory($parent)
    }

    $temporaryPath = [IO.Path]::Combine($parent, ('.{0}.tmp' -f [guid]::NewGuid().ToString('N')))
    $backupPath = [IO.Path]::Combine($parent, ('.{0}.bak' -f [guid]::NewGuid().ToString('N')))
    try {
        $json = ConvertTo-Json -InputObject $InputObject -Depth 32
        $encoding = New-Object Text.UTF8Encoding($false)
        [IO.File]::WriteAllText($temporaryPath, $json + [Environment]::NewLine, $encoding)
        $null = Read-KNATJsonFile -Path $temporaryPath

        # A reader in another session (or an editor, antivirus scanner, or sync client) can hold
        # the file for a moment without delete sharing. A sharing or lock violation (32, 33)
        # changes nothing, so the swap is retried briefly; so is a Move that finds the file was
        # just created by another writer (80, 183), which the next attempt replaces. Any other
        # failure is returned at once.
        $maximumAttempts = 10
        for ($attempt = 1; ; $attempt++) {
            try {
                if ([IO.File]::Exists($Path)) {
                    [IO.File]::Replace($temporaryPath, $Path, $backupPath, $true)
                }
                else {
                    [IO.File]::Move($temporaryPath, $Path)
                }
                break
            }
            catch {
                $exception = $_.Exception
                while ($exception -is [System.Management.Automation.MethodInvocationException] -and
                    $null -ne $exception.InnerException) {
                    $exception = $exception.InnerException
                }
                $win32Code = $exception.HResult -band 0xFFFF
                $isRetryable = ($exception -is [System.IO.IOException] -and $win32Code -in @(32, 33, 80, 183))
                if (-not $isRetryable -or $attempt -ge $maximumAttempts) {
                    throw
                }
                Start-Sleep -Milliseconds (50 * $attempt)
            }
        }
    }
    finally {
        if ([IO.File]::Exists($temporaryPath)) {
            try { [IO.File]::Delete($temporaryPath) } catch { }
        }
        if ([IO.File]::Exists($backupPath)) {
            if ([IO.File]::Exists($Path)) {
                try { [IO.File]::Delete($backupPath) } catch { }
            }
            else {
                # File.Replace can fail after it has already renamed the original file to the
                # backup name. Put the original back rather than deleting its only copy.
                try {
                    [IO.File]::Move($backupPath, $Path)
                }
                catch {
                    Write-Warning "The previous content of '$Path' is preserved in '$backupPath'."
                }
            }
        }
    }
}
