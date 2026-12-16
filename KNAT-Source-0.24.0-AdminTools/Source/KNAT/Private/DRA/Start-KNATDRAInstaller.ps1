function Start-KNATDRAInstaller {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InstallerPath
    )

    if ($InstallerPath -match '^[A-Za-z]+::') {
        throw 'The DRA installer must be a local file-system path.'
    }
    if (-not [IO.Path]::IsPathRooted($InstallerPath)) {
        throw 'The DRA installer path must be absolute.'
    }
    $fullPath = [IO.Path]::GetFullPath($InstallerPath)
    if ($fullPath.StartsWith('\\', [StringComparison]::Ordinal) -or
        $fullPath.StartsWith('//', [StringComparison]::Ordinal)) {
        throw 'The DRA installer must be on a local drive. UNC paths are not supported.'
    }
    $extension = [IO.Path]::GetExtension($fullPath)
    if ($extension -notin @('.msi', '.exe')) {
        throw 'The DRA installer must be an MSI or EXE file from authorized installation media.'
    }
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        throw "The selected DRA installer was not found: $fullPath"
    }
    $driveRoot = [IO.Path]::GetPathRoot($fullPath)
    $driveInfo = New-Object -TypeName IO.DriveInfo -ArgumentList $driveRoot
    if ($driveInfo.DriveType -eq [IO.DriveType]::Network) {
        throw 'The DRA installer must be on a local drive. Mapped network drives are not supported.'
    }
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'DRA PowerShell Extensions can be installed only on Windows.'
    }

    if (-not $PSCmdlet.ShouldProcess($fullPath, 'Launch the interactive DRA client installer')) {
        return
    }

    if ($extension -ieq '.msi') {
        $msiexecPath = Join-Path -Path $env:SystemRoot -ChildPath 'System32\msiexec.exe'
        $process = Start-Process -FilePath $msiexecPath -ArgumentList @('/i', ('"{0}"' -f $fullPath)) -Verb RunAs -PassThru -ErrorAction Stop
    }
    else {
        $process = Start-Process -FilePath $fullPath -Verb RunAs -PassThru -ErrorAction Stop
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        LaunchState   = 'Started'
        InstallerPath = $fullPath
        ProcessId     = $process.Id
        Message       = 'The authorized interactive installer was launched. Complete installation, then check the DRA provider again.'
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.DRA.InstallerLaunch')
    return $result
}
