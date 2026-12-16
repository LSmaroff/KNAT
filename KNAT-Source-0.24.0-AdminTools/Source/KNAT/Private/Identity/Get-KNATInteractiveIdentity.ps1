function Get-KNATInteractiveIdentity {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [int]$SessionId = [Diagnostics.Process]::GetCurrentProcess().SessionId
    )

    $identityName = $null
    $source = 'Unavailable'
    $errors = New-Object System.Collections.Generic.List[string]

    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        return [pscustomobject]@{
            IdentityName = $null
            SessionId    = $SessionId
            Source       = 'UnsupportedPlatform'
            Errors       = @('Interactive identity detection is supported only on Windows.')
        }
    }

    try {
        $processes = @(
            Get-CimInstance -ClassName Win32_Process `
                -Filter "Name = 'explorer.exe' AND SessionId = $SessionId" `
                -ErrorAction Stop
        )
        foreach ($process in $processes) {
            $owner = Invoke-CimMethod -InputObject $process -MethodName GetOwner -ErrorAction Stop
            if ([int]$owner.ReturnValue -eq 0 -and
                -not [string]::IsNullOrWhiteSpace([string]$owner.User)) {
                $identityName = if ([string]::IsNullOrWhiteSpace([string]$owner.Domain)) {
                    [string]$owner.User
                }
                else {
                    '{0}\{1}' -f $owner.Domain, $owner.User
                }
                $source = 'ExplorerProcessOwner'
                break
            }
        }
    }
    catch {
        $errors.Add($_.Exception.Message)
    }

    if ([string]::IsNullOrWhiteSpace($identityName)) {
        try {
            $computerSystem = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
            if (-not [string]::IsNullOrWhiteSpace([string]$computerSystem.UserName)) {
                $identityName = [string]$computerSystem.UserName
                $source = 'Win32ComputerSystem'
            }
        }
        catch {
            $errors.Add($_.Exception.Message)
        }
    }

    return [pscustomobject]@{
        IdentityName = $identityName
        SessionId    = $SessionId
        Source       = $source
        Errors       = $errors.ToArray()
    }
}
