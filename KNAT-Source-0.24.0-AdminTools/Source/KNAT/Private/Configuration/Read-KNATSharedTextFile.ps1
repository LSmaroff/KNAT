function Read-KNATSharedTextFile {
    <#
    .SYNOPSIS
        Reads a whole text file that a running KNAT operation may still be writing.
    .DESCRIPTION
        Opens the file for reading with ReadWrite and Delete sharing, so reading never makes
        another session's appends or File.Replace calls fail. A sharing violation, or the short
        window in which File.Replace swaps the file, is retried before the error is returned.
        A UTF-8 or UTF-16 byte-order mark is honoured; otherwise the text is read as UTF-8.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [ValidateRange(1, 20)]
        [int]$MaximumAttempts = 5
    )

    $share = [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
    for ($attempt = 1; ; $attempt++) {
        try {
            $stream = New-Object -TypeName System.IO.FileStream -ArgumentList @(
                $Path,
                [System.IO.FileMode]::Open,
                [System.IO.FileAccess]::Read,
                $share
            )
            try {
                $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
                $reader = New-Object -TypeName System.IO.StreamReader -ArgumentList @($stream, $encoding, $true)
                try {
                    return $reader.ReadToEnd()
                }
                finally {
                    $reader.Dispose()
                }
            }
            finally {
                $stream.Dispose()
            }
        }
        catch [System.IO.IOException] {
            if ($attempt -ge $MaximumAttempts) {
                throw
            }
            Start-Sleep -Milliseconds (50 * $attempt)
        }
    }
}
