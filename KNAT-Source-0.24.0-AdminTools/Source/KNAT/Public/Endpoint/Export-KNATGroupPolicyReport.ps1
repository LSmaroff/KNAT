function Export-KNATGroupPolicyReport {
    <#
    .SYNOPSIS
        Saves a Group Policy results (GPResult) HTML report for one computer.

    .DESCRIPTION
        Runs gpresult.exe on this computer against the target (/s <computer>, or no /s for
        the computer KNAT runs on) and writes the HTML report to a file. -Scope Computer
        reports computer policy only and needs nobody signed in. -Scope User reports the
        policy of one user who has signed in on the computer before (-UserName, for example
        DOMAIN\1234567890).

        The command needs an elevated session of an administrative account. It changes
        nothing on the computer. The default file is
        Documents\KNAT\Reports\GroupPolicy\GPResult-<computer>-<time>.html. gpresult is
        stopped after -TimeoutSeconds. One ToolInvoked event is written to the KNAT
        application log.

    .PARAMETER ComputerName
        One computer. '.' is the local computer.

    .PARAMETER Scope
        Computer (the default) or User.

    .PARAMETER UserName
        The user for -Scope User: DOMAIN\name or name.

    .PARAMETER Path
        The HTML file to write. Its folder is created when it does not exist.

    .OUTPUTS
        KNAT.GroupPolicyReport: ComputerName, Scope, UserName, Path, ExitCode, Succeeded,
        Message, DurationMs, CreatedAt.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [ValidateSet('Computer', 'User')][string]$Scope = 'Computer',
        [string]$UserName,
        [string]$Path,
        [ValidateRange(10, 1800)][int]$TimeoutSeconds = 300,
        [AllowNull()][object]$Configuration,
        [string]$LogPath
    )

    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $null = Assert-KNATAdministrativeSession -Configuration $Configuration

    $target = @(Resolve-KNATTarget -InputObject @($ComputerName) -MaximumTargets 1)[0]
    if ($target.ValidationStatus -ne 'Valid' -or -not $target.EligibleForExecution) {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name. {1}" -f $ComputerName, [string]$target.ValidationMessage).Trim())
    }
    $isLocal = Test-KNATEndpointIsLocalComputer -Target $target
    $resolvedName = if ($isLocal) { [string]$env:COMPUTERNAME } else { [string]$target.ComputerName }
    if ($resolvedName -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,252})$') {
        throw (New-KNATEndpointTerminatingError -ErrorId 'KNAT_ENDPOINT_INVALID_TARGET' `
                -Category InvalidArgument -TargetObject $ComputerName `
                -Message ("'{0}' is not a valid computer name." -f $ComputerName))
    }

    $user = $null
    if ($Scope -eq 'User') {
        if ([string]::IsNullOrWhiteSpace($UserName)) { throw 'Enter the user name for a user Group Policy report.' }
        $user = $UserName.Trim()
        if ($user -notmatch '^(?:[A-Za-z0-9][A-Za-z0-9.-]{0,62}\\)?[A-Za-z0-9._-]{1,64}$') {
            throw "'$UserName' is not a valid user name. Use DOMAIN\name or name."
        }
    }

    if ([string]::IsNullOrWhiteSpace($Path)) {
        $folder = Join-Path -Path (Get-KNATDataRoot) -ChildPath 'Reports\GroupPolicy'
        $Path = Join-Path -Path $folder -ChildPath ('GPResult-{0}-{1}.html' -f $resolvedName, [datetime]::Now.ToString('yyyyMMdd-HHmmss'))
    }
    $fullPath = [IO.Path]::GetFullPath($Path)
    if ([IO.Path]::GetExtension($fullPath) -notin @('.htm', '.html')) { throw 'The Group Policy report must be an .html file.' }
    if ($fullPath.Contains('"')) { throw 'The report path cannot contain quotation marks.' }
    $folderPath = Split-Path -Path $fullPath -Parent
    if (-not (Test-Path -LiteralPath $folderPath -PathType Container)) {
        $null = New-Item -Path $folderPath -ItemType Directory -Force -ErrorAction Stop
    }

    $arguments = New-Object System.Collections.Generic.List[string]
    if (-not $isLocal) { $arguments.Add('/s'); $arguments.Add($resolvedName) }
    if ($Scope -eq 'Computer') { $arguments.Add('/scope'); $arguments.Add('computer') }
    else { $arguments.Add('/scope'); $arguments.Add('user'); $arguments.Add('/user'); $arguments.Add($user) }
    $arguments.Add('/h'); $arguments.Add(('"{0}"' -f $fullPath)); $arguments.Add('/f')

    $clock = [Diagnostics.Stopwatch]::StartNew()
    $run = Invoke-KNATGpResult -ArgumentList ($arguments -join ' ') -TimeoutSeconds $TimeoutSeconds
    $clock.Stop()
    $succeeded = ($run.ExitCode -eq 0 -and (Test-Path -LiteralPath $fullPath -PathType Leaf))
    $message = if ($succeeded) {
        'The Group Policy report was saved.'
    }
    elseif ($run.TimedOut) {
        "gpresult did not finish within $TimeoutSeconds seconds and was stopped."
    }
    else {
        $detail = ([string]$run.Output).Trim()
        if ($detail.Length -gt 500) { $detail = $detail.Substring(0, 500) }
        ('gpresult ended with exit code {0}. {1}' -f $run.ExitCode, $detail).Trim()
    }

    try {
        $logEvent = New-KNATLogEvent -EventType 'ToolInvoked' -FunctionName 'Export-KNATGroupPolicyReport' `
            -Status $(if ($succeeded) { 'Succeeded' } else { 'Failed' }) -TargetCount 1 `
            -SucceededCount $(if ($succeeded) { 1 } else { 0 }) -FailedCount $(if ($succeeded) { 0 } else { 1 }) `
            -Message ('Group Policy report for {0}: {1}' -f $resolvedName, $message) `
            -Data @{ ComputerName = $resolvedName; Scope = $Scope; ExitCode = $run.ExitCode }
        $null = Write-KNATLogEvent -Event $logEvent -Path $LogPath
    }
    catch {
        Write-Warning ("The application log event could not be written. {0}" -f $_.Exception.Message)
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        ComputerName  = $resolvedName
        Scope         = $Scope
        UserName      = $user
        Path          = $fullPath
        ExitCode      = $run.ExitCode
        Succeeded     = $succeeded
        Message       = $message
        DurationMs    = [int64]$clock.Elapsed.TotalMilliseconds
        CreatedAt     = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.GroupPolicyReport')
    return $result
}
