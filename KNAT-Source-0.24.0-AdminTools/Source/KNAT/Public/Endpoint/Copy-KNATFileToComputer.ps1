function Copy-KNATFileToComputer {
    <#
    .SYNOPSIS
        Copies one file from this PC to a folder on one or more computers and checks it.

    .DESCRIPTION
        Copies the file over PowerShell remoting into -Destination (a local folder path on
        each computer, such as C:\Users\Public\Desktop; it is created when missing) and
        compares the SHA-256 of the copy with the original. An existing file of the same name
        is replaced. One record is returned per computer, and a computer that fails does not
        stop the others. The command needs an elevated session of an administrative account.
        One ToolInvoked event per computer is written to the KNAT application log.

    .OUTPUTS
        KNAT.FileCopyResult: ComputerName, FileName, Destination, Sha256, Verified,
        Succeeded, Message, CompletedAt.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string[]]$ComputerName,
        [Parameter(Mandatory, Position = 1)][ValidateNotNullOrEmpty()][string]$Path,
        [Parameter(Mandatory, Position = 2)][ValidateNotNullOrEmpty()][string]$Destination,
        [ValidateRange(30, 14400)][int]$TimeoutSeconds = 1800,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    $fullPath = [IO.Path]::GetFullPath($Path)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) { throw "The file '$Path' was not found." }
    $folder = $Destination.Trim().TrimEnd('\')
    if ($folder -notmatch '^[A-Za-z]:(\\[^\\/:*?"<>|]+)*$' -or $folder -match '\\\.\.?(\\|$)') {
        throw 'The destination must be a folder path on the computer, such as C:\Users\Public\Desktop.'
    }
    if ($folder.Length -eq 2) { $folder = $folder + '\' }
    $fileName = [IO.Path]::GetFileName($fullPath)
    $sha256 = (Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash

    foreach ($name in $ComputerName) {
        $message = $null; $verified = $false; $succeeded = $false; $resolvedName = $name
        try {
            $resolved = Resolve-KNATRemoteOperationTarget -ComputerName $name -Configuration $Configuration
            $resolvedName = $resolved.ComputerName
            if (-not $PSCmdlet.ShouldProcess($resolvedName, ('Copy {0} to {1}' -f $fileName, $folder))) { continue }
            $outcome = Invoke-KNATRemoteSessionOperation -ComputerName $resolvedName -IsLocal $resolved.IsLocal `
                -Operation CopyFile -LocalFile $fullPath -Arguments @{ Destination = $folder } -TimeoutSeconds $TimeoutSeconds
            $remoteHash = if ($null -ne $outcome.Details -and $null -ne $outcome.Details.PSObject.Properties['Sha256']) { [string]$outcome.Details.Sha256 } else { '' }
            $verified = [string]::Equals($remoteHash, $sha256, [StringComparison]::OrdinalIgnoreCase)
            $succeeded = $verified
            $message = if ($verified) { 'Copied and verified.' } else { 'The copy does not match the original (SHA-256 differs).' }
        }
        catch {
            $message = $_.Exception.Message
        }
        try {
            $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Copy-KNATFileToComputer' `
                -Status $(if ($succeeded) { 'Succeeded' } else { 'Failed' }) -TargetCount 1 `
                -SucceededCount $(if ($succeeded) { 1 } else { 0 }) -FailedCount $(if ($succeeded) { 0 } else { 1 }) `
                -Message ('Copy of {0} to {1} on {2}: {3}' -f $fileName, $folder, $resolvedName, $message) `
                -Data @{ ComputerName = $resolvedName; FileName = $fileName; Destination = $folder; Sha256 = $sha256 }
            $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
        }
        catch {
            Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
        }
        $result = [pscustomobject]@{
            SchemaVersion = '1.0'
            ComputerName  = $resolvedName
            FileName      = $fileName
            Destination   = $folder
            Sha256        = $sha256
            Verified      = $verified
            Succeeded     = $succeeded
            Message       = $message
            CompletedAt   = [datetimeoffset]::Now
        }
        $result.PSObject.TypeNames.Insert(0, 'KNAT.FileCopyResult')
        $result
    }
}
