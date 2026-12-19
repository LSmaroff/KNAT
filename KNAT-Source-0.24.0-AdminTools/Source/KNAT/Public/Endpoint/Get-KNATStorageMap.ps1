function Get-KNATStorageMap {
    <#
    .SYNOPSIS
        Measures what is using the space on a drive of a computer.

    .DESCRIPTION
        Adds up the file sizes of every folder on one drive of the computer and returns the
        largest folders and files as a tree, with the drive's total, free and used space. The
        Endpoint page draws the tree as a map of coloured blocks.

        The scan reads folder listings only: no file is opened and nothing on the computer is
        changed. It runs on the computer over PowerShell remoting and needs an elevated
        session of an administrative account. A whole drive can take a few minutes.

        What the numbers mean:
        - Sizes are file sizes. A file stored once under several names (most of
          Windows\WinSxS) is counted under each name, so the measured total can be a little
          more than the space used.
        - Cloud files that are not downloaded (OneDrive Files On-Demand) count as zero and
          are reported in CloudOnlyBytes.
        - Junctions and folder links are not followed.
        - Folders that Windows does not let an administrator list are counted in
          UnreadableFolderCount; their size is part of NotMeasuredBytes.

        One ToolInvoked event with the totals (no folder or file names) is written to the KNAT
        application log.

    .PARAMETER ComputerName
        The computer. Use . for this computer.

    .PARAMETER Drive
        The drive letter, such as C or C:. The default is C.

    .PARAMETER MaximumNodes
        How many folders and files to return, largest first (100 to 50000). Smaller ones are
        added up in their parent folder.

    .PARAMETER TimeoutSeconds
        How long the scan may run. A scan that runs out of time returns what it measured, with
        Truncated set.

    .OUTPUTS
        KNAT.StorageMap: ComputerName, Drive, VolumeLabel, FileSystem, TotalBytes, FreeBytes,
        UsedBytes, MeasuredBytes, NotMeasuredBytes, FileCount, FolderCount,
        UnreadableFolderCount, UnreadableFolders, CloudOnlyBytes, CloudOnlyFileCount,
        SkippedLinkCount, Truncated, Method, DurationSeconds, NodeCount, Nodes, Message,
        CollectedAt. Each node is a KNAT.StorageMapNode: Id, ParentId, Kind (Folder or File),
        Name, Path, SizeBytes, FileCount.

    .EXAMPLE
        $map = Get-KNATStorageMap -ComputerName PC-0142
        $map.Nodes | Where-Object ParentId -eq 0 | Sort-Object SizeBytes -Descending | Select-Object Path, SizeBytes -First 10

        Lists the ten largest folders at the top of the C: drive.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [ValidatePattern('^[A-Za-z]:?\\?$')][string]$Drive = 'C',
        [ValidateRange(100, 50000)][int]$MaximumNodes = 10000,
        [ValidateRange(60, 14400)][int]$TimeoutSeconds = 900,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    $resolved = Resolve-KNATRemoteOperationTarget -ComputerName $ComputerName -Configuration $Configuration
    $letter = $Drive.Substring(0, 1).ToUpperInvariant()
    # The scan stops itself before the session's own time limit, so a slow drive still returns
    # what was measured.
    $scanSeconds = [math]::Max(30, $TimeoutSeconds - 30)
    $outcome = Invoke-KNATRemoteSessionOperation -ComputerName $resolved.ComputerName -IsLocal $resolved.IsLocal `
        -Operation ScanStorage -Arguments @{ Drive = $letter; MaximumNodes = $MaximumNodes; MaximumSeconds = $scanSeconds } `
        -TimeoutSeconds $TimeoutSeconds
    $details = $outcome.Details
    $readNumber = {
        param ($Name)
        if ($null -eq $details -or $null -eq $details.PSObject.Properties[$Name] -or $null -eq $details.PSObject.Properties[$Name].Value) { return [long]0 }
        return [long]$details.PSObject.Properties[$Name].Value
    }
    $readText = {
        param ($Name)
        if ($null -eq $details -or $null -eq $details.PSObject.Properties[$Name]) { return '' }
        return [string]$details.PSObject.Properties[$Name].Value
    }
    $nodes = ConvertFrom-KNATStorageScanText -Text ([string]$outcome.Output)
    $total = & $readNumber 'TotalBytes'
    $free = & $readNumber 'FreeBytes'
    $used = [math]::Max([long]0, $total - $free)
    $measured = & $readNumber 'MeasuredBytes'
    $unreadableCount = & $readNumber 'UnreadableFolderCount'
    $truncated = ((& $readText 'Truncated') -eq 'True')
    $unreadableFolders = @((& $readText 'UnreadableFolders').Split("`n") | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.TrimEnd('\').Trim() })
    $duration = 0.0
    $null = [double]::TryParse((& $readText 'DurationSeconds'), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$duration)

    $culture = [Globalization.CultureInfo]::InvariantCulture
    $toGigabytes = { param ([long]$Bytes) ([math]::Round($Bytes / 1GB, 1)).ToString($culture) + ' GB' }
    $message = 'Drive {0}: on {1} has {2} free of {3} ({4} used). Measured {5} in {6} files.' -f $letter, $resolved.ComputerName,
        (& $toGigabytes $free), (& $toGigabytes $total), (& $toGigabytes $used), (& $toGigabytes $measured), (& $readNumber 'FileCount').ToString('N0', $culture)
    if ($truncated) { $message += ' The scan ran out of time, so the map is not complete.' }
    if ($unreadableCount -eq 1) { $message += ' 1 folder could not be read.' }
    elseif ($unreadableCount -gt 1) { $message += ' {0} folders could not be read.' -f $unreadableCount.ToString('N0', $culture) }

    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Get-KNATStorageMap' `
            -Status $(if ($truncated) { 'SucceededWithWarnings' } else { 'Succeeded' }) -TargetCount 1 -SucceededCount 1 -FailedCount 0 `
            -Message ('Drive {0}: scanned on {1}' -f $letter, $resolved.ComputerName) `
            -Data @{ ComputerName = $resolved.ComputerName; Drive = ($letter + ':'); FileCount = (& $readNumber 'FileCount'); FolderCount = (& $readNumber 'FolderCount'); Truncated = $truncated; DurationSeconds = $duration }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }

    $result = [pscustomobject]@{
        SchemaVersion         = '1.0'
        ComputerName          = $resolved.ComputerName
        Drive                 = $letter + ':'
        VolumeLabel           = & $readText 'VolumeLabel'
        FileSystem            = & $readText 'FileSystem'
        TotalBytes            = $total
        FreeBytes             = $free
        UsedBytes             = $used
        MeasuredBytes         = $measured
        NotMeasuredBytes      = [math]::Max([long]0, $used - $measured)
        FileCount             = & $readNumber 'FileCount'
        FolderCount           = & $readNumber 'FolderCount'
        UnreadableFolderCount = $unreadableCount
        UnreadableFolders     = [string[]]$unreadableFolders
        CloudOnlyBytes        = & $readNumber 'CloudOnlyBytes'
        CloudOnlyFileCount    = & $readNumber 'CloudOnlyFileCount'
        SkippedLinkCount      = & $readNumber 'SkippedLinkCount'
        Truncated             = $truncated
        Method                = & $readText 'Method'
        DurationSeconds       = $duration
        NodeCount             = $nodes.Count
        Nodes                 = $nodes
        Message               = $message
        CollectedAt           = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.StorageMap')
    return $result
}
