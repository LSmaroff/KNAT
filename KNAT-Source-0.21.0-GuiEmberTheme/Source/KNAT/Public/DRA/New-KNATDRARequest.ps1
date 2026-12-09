function New-KNATDRARequest {
    <#
    .SYNOPSIS
        Creates a local JSON handoff artifact for an authorized DRA workflow.
    .DESCRIPTION
        This command does not connect to DRA, submit a request, or modify Active Directory.
        Passwords, credentials, tokens, and other sensitive parameter names are rejected.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$RequestType,
        [Parameter(Mandatory)][ValidateSet('User', 'Computer', 'Group', 'OrganizationalMailbox', 'OrganizationalUnit', 'Other')][string]$TargetObjectType,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$TargetIdentity,
        [string]$DomainProfile,
        [string]$Summary,
        [AllowNull()][System.Collections.IDictionary]$Parameters,
        [string]$RequestRoot,
        [AllowNull()][object]$Configuration
    )

    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration } else { $Configuration }
    $allowedTypes = @($effective.DRA.requestTypes)
    if ($allowedTypes -notcontains $RequestType) {
        throw "RequestType '$RequestType' is not configured. Allowed values: $($allowedTypes -join ', ')."
    }

    if ([string]::IsNullOrWhiteSpace($RequestRoot)) {
        $RequestRoot = Join-Path -Path (Get-KNATDataRoot -EnsureExists) -ChildPath 'DRA\Requests'
    }
    if (-not [IO.Path]::IsPathRooted($RequestRoot)) {
        throw 'RequestRoot must be an absolute local path.'
    }
    $RequestRoot = [IO.Path]::GetFullPath($RequestRoot)
    if ($RequestRoot.StartsWith('\', [StringComparison]::Ordinal)) {
        throw 'RequestRoot must be a local path. UNC and network paths are not supported.'
    }
    $driveRoot = [IO.Path]::GetPathRoot($RequestRoot)
    $driveInfo = New-Object -TypeName IO.DriveInfo -ArgumentList $driveRoot
    if ($driveInfo.DriveType -eq [IO.DriveType]::Network) {
        throw 'RequestRoot must be on a local drive. Mapped network drives are not supported.'
    }

    $identity = Get-KNATIdentityContext -Configuration $Configuration
    $requestId = [guid]::NewGuid()
    $request = New-KNATDRARequestRecord -RequestId $requestId -RequestType $RequestType -TargetObjectType $TargetObjectType -TargetIdentity $TargetIdentity -DomainProfile $DomainProfile -Summary $Summary -Parameters $Parameters -CreatedBy $identity.ProcessIdentity
    $fileName = '{0:yyyyMMdd-HHmmss}-{1}.json' -f [datetime]::Now, $requestId.ToString('D')
    $path = Join-Path -Path $RequestRoot -ChildPath $fileName

    if (-not $PSCmdlet.ShouldProcess($path, 'Create local DRA handoff request artifact')) { return }
    Write-KNATJsonFile -Path $path -InputObject $request

    $result = [pscustomobject]@{
        SchemaVersion   = '1.0'
        RequestId       = $requestId
        Path            = $path
        SubmissionState = 'NotSubmitted'
        Request         = $request
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.DRA.RequestArtifact')
    return $result
}
