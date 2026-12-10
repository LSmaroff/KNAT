function Write-KNATJsonLine {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Json,

        # How long to keep retrying while another writer has the file open.
        [ValidateRange(0, 300000)]
        [int]$TimeoutMilliseconds = 30000
    )

    # One absolute path for every check and write below: PowerShell and .NET resolve relative
    # paths against different directories.
    $Path = Resolve-KNATFileSystemPath -Path $Path
    $parent = [IO.Path]::GetDirectoryName($Path)
    if ([string]::IsNullOrWhiteSpace($parent)) {
        throw "A parent directory is required for JSON Lines path '$Path'."
    }
    if (-not [IO.Directory]::Exists($parent)) {
        $null = [IO.Directory]::CreateDirectory($parent)
    }

    # The file itself keeps writers apart: each append opens it for writing and shares it only
    # for reading, so a second writer in this or any other process, account, or elevation level
    # gets a sharing violation and retries until the deadline. Readers that share ReadWrite and
    # Delete are never blocked. No named kernel object is used.
    $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    $bytes = $encoding.GetBytes($Json + [Environment]::NewLine)
    $lineBreakBytes = $encoding.GetBytes([string][Environment]::NewLine)
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $stream = $null
        try {
            try {
                # ReadWrite rather than Append, so the last byte can be checked below. Writers still
                # exclude each other, because the file is shared only for reading.
                $stream = New-Object -TypeName System.IO.FileStream -ArgumentList @(
                    $Path,
                    [System.IO.FileMode]::OpenOrCreate,
                    [System.IO.FileAccess]::ReadWrite,
                    [System.IO.FileShare]::Read
                )
            }
            catch {
                $exception = $_.Exception
                while ($exception -is [System.Management.Automation.MethodInvocationException] -and
                    $null -ne $exception.InnerException) {
                    $exception = $exception.InnerException
                }
                $win32Code = $exception.HResult -band 0xFFFF
                if (-not ($exception -is [System.IO.IOException] -and ($win32Code -eq 32 -or $win32Code -eq 33))) {
                    throw
                }
                if ($stopwatch.ElapsedMilliseconds -ge $TimeoutMilliseconds) {
                    throw "Timed out after $TimeoutMilliseconds ms waiting to append to JSON Lines file '$Path'. $($exception.Message)"
                }
                Start-Sleep -Milliseconds (Get-Random -Minimum 10 -Maximum 50)
                continue
            }

            # Opening succeeded, so the line is written once; a failure from here on is returned
            # rather than retried, which could duplicate the line.
            try {
                # An earlier append that was cut short (a killed process or a power loss) can leave
                # a final line with no line break. End that line first, so this record starts on a
                # line of its own instead of being joined to the damaged one.
                $length = $stream.Length
                if ($length -gt 0) {
                    $null = $stream.Seek(-1, [System.IO.SeekOrigin]::End)
                    if ($stream.ReadByte() -ne 10) {
                        $null = $stream.Seek(0, [System.IO.SeekOrigin]::End)
                        $stream.Write($lineBreakBytes, 0, $lineBreakBytes.Length)
                    }
                }
                $null = $stream.Seek(0, [System.IO.SeekOrigin]::End)
                $stream.Write($bytes, 0, $bytes.Length)
                $stream.Flush()
            }
            catch {
                throw "Failed to append to JSON Lines file '$Path'. $($_.Exception.Message)"
            }
            return
        }
        finally {
            if ($null -ne $stream) {
                $stream.Dispose()
            }
        }
    }
}
