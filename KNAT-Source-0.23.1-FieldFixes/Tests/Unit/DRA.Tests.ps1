#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
Describe 'KNAT DRA integration and request handoff' {
    BeforeAll { $script:Module = Import-Module $moduleManifest -Force -PassThru }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    It 'reports a typed local DRA provider state without contacting a server' {
        $provider = Get-KNATDRAProvider
        $provider.PSObject.TypeNames[0] | Should Be 'KNAT.DRA.Provider'
        (@('Ready','Installed','ImportFailed','Missing') -contains $provider.State) | Should Be $true
        @($provider.Commands).Count | Should Be 4
    }
    It 'maps supported DRA object types only to read commands' {
        $map = & $script:Module {
            [pscustomobject]@{
                User = Get-KNATDRACommandName User
                Computer = Get-KNATDRACommandName Computer
                Group = Get-KNATDRACommandName Group
                OrganizationalUnit = Get-KNATDRACommandName OrganizationalUnit
            }
        }
        $map.User | Should Be 'Get-DRAUser'
        $map.Computer | Should Be 'Get-DRAComputer'
        $map.Group | Should Be 'Get-DRAGroup'
        $map.OrganizationalUnit | Should Be 'Get-DRAOU'
    }
    It 'normalizes a synthetic vendor Get-DRAUser response without mutation' {
        $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
        $result = @(& $script:Module {
            param($TestConfiguration)
            function Get-DRAUser {
                [CmdletBinding()]
                param(
                    [string]$Domain, [string]$Identifier, [string[]]$Attributes,
                    [string[]]$PowersForOperations, [switch]$VisiblePropertiesOnly,
                    [string]$DRARestServer, [int]$DRARestPort,
                    [string]$DRAHostServer, [int]$DRAHostPort, [int]$Timeout
                )
                [pscustomobject]@{
                    DistinguishedName='CN=Synthetic User,DC=example,DC=test'
                    DisplayName='Synthetic User'
                    RequestedDomain=$Domain
                    RequestedIdentifier=$Identifier
                    WasVisibleOnly=[bool]$VisiblePropertiesOnly
                    Timeout=$Timeout
                }
            }
            $previousDraEnabled = [bool]$TestConfiguration.EffectiveConfiguration.DRA.enabled
            try {
                $TestConfiguration.EffectiveConfiguration.DRA.enabled = $true
                Get-KNATDRAObject -ObjectType User -Identity synthetic.user -Domain example.test -Attribute DisplayName -TimeoutSeconds 30 -Configuration $TestConfiguration
            }
            finally {
                $TestConfiguration.EffectiveConfiguration.DRA.enabled = $previousDraEnabled
                Remove-Item -LiteralPath Function:\Get-DRAUser -Force -ErrorAction SilentlyContinue
            }
        } $configuration)
        $result.Count | Should Be 1
        $result[0].PSObject.TypeNames[0] | Should Be 'KNAT.DRA.ReadResult'
        $result[0].Command | Should Be 'Get-DRAUser'
        $result[0].Data.DisplayName | Should Be 'Synthetic User'
        $result[0].Data.WasVisibleOnly | Should Be $true
        $result[0].Data.Timeout | Should Be 30
    }
    Context 'installer path checks' {
        # Start-Process is a tripwire and a UNC Test-Path answers locally, so a broken check can
        # neither launch an installer nor reach a network share.
        It 'rejects unsupported or network installer paths before launching anything' {
            Mock -ModuleName KNAT Start-Process { throw 'Start-Process tripwire: launch attempted' }
            Mock -ModuleName KNAT Test-Path -ParameterFilter { ([string]$LiteralPath).StartsWith('\\') } -MockWith { $false }
            $unsupported = Join-Path $TestDrive 'setup.txt'
            Set-Content -LiteralPath $unsupported -Value 'not an installer'
            $unsupportedMessage = ''
            $networkMessage = ''
            $forwardSlashMessage = ''
            try { $null=& $script:Module { param($Path) Start-KNATDRAInstaller -InstallerPath $Path -Confirm:$false } $unsupported } catch { $unsupportedMessage = $_.Exception.Message }
            try { $null=& $script:Module { Start-KNATDRAInstaller -InstallerPath '\\server\share\dra.msi' -Confirm:$false } } catch { $networkMessage = $_.Exception.Message }
            try { $null=& $script:Module { Start-KNATDRAInstaller -InstallerPath '//server/share/dra.msi' -Confirm:$false } } catch { $forwardSlashMessage = $_.Exception.Message }
            $unsupportedMessage | Should Match 'must be an MSI or EXE'
            $networkMessage | Should Match 'UNC paths are not supported'
            $forwardSlashMessage | Should Match 'UNC paths are not supported'
            Assert-MockCalled -ModuleName KNAT Start-Process -Times 0 -Exactly -Scope It
            Assert-MockCalled -ModuleName KNAT Test-Path -Times 0 -Exactly -Scope It -ParameterFilter { ([string]$LiteralPath).StartsWith('\\') }
        }

        It 'accepts a local MSI path and launches nothing under WhatIf' {
            Mock -ModuleName KNAT Start-Process { throw 'Start-Process tripwire: launch attempted' }
            $installer = Join-Path $TestDrive 'dra-client.msi'
            Set-Content -LiteralPath $installer -Value 'synthetic installer placeholder'
            $message = ''
            $launch = $null
            try { $launch = & $script:Module { param($Path) Start-KNATDRAInstaller -InstallerPath $Path -WhatIf } $installer } catch { $message = $_.Exception.Message }
            $message | Should Be ''
            $launch | Should Be $null
            Assert-MockCalled -ModuleName KNAT Start-Process -Times 0 -Exactly -Scope It
        }
    }
    It 'creates a typed local request record without submission' {
        $record=& $script:Module {
            New-KNATDRARequestRecord -RequestId ([guid]::NewGuid()) -RequestType Other -TargetObjectType User -TargetIdentity 'test.user' -Summary 'Review request' -Parameters ([ordered]@{Attribute='title';Value='Manager'}) -CreatedBy 'EXAMPLE\operator'
        }
        $record.PSObject.TypeNames[0] | Should Be 'KNAT.DRA.Request'
        $record.SubmissionState | Should Be 'NotSubmitted'
        $record.Parameters.Attribute | Should Be 'title'
    }
    It 'rejects sensitive request parameter names' {
        $rejected=$false
        try {
            $null=& $script:Module {
                New-KNATDRARequestRecord -RequestId ([guid]::NewGuid()) -RequestType ResetPassword -TargetObjectType User -TargetIdentity 'test.user' -Parameters ([ordered]@{NewPassword='NotAllowed'}) -CreatedBy 'EXAMPLE\operator'
            }
        }
        catch { $rejected=$true }
        $rejected | Should Be $true
    }
    It 'rejects plural and all-caps PIN request parameter names' {
        foreach ($name in @('PINs','UserPINs','DevicePINs','userpins','Pins')) {
            $message=& $script:Module {
                param($ParameterName)
                try {
                    $null=New-KNATDRARequestRecord -RequestId ([guid]::NewGuid()) -RequestType Other -TargetObjectType User -TargetIdentity 'test.user' -Parameters ([ordered]@{$ParameterName='1234'}) -CreatedBy 'EXAMPLE\operator'
                    'accepted'
                }
                catch { $_.Exception.Message }
            } $name
            "$name=$message" | Should Match ([regex]::Escape("$name=DRA parameter '$name' is sensitive"))
        }
    }
    It 'writes a local JSON artifact through the public command' {
        $configuration=Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
        $artifact=New-KNATDRARequest -RequestType Other -TargetObjectType Other -TargetIdentity 'Synthetic target' -Summary 'Synthetic test only' -Parameters ([ordered]@{Purpose='UnitTest'}) -RequestRoot $TestDrive -Configuration $configuration
        (Test-Path -LiteralPath $artifact.Path -PathType Leaf) | Should Be $true
        $stored=Get-Content -LiteralPath $artifact.Path -Raw | ConvertFrom-Json
        $stored.RequestId | Should Be ([string]$artifact.RequestId)
        $stored.SubmissionState | Should Be 'NotSubmitted'
    }
    Context 'request folder paths' {
        $getFreeDriveLetter = {
            foreach ($candidate in @('Q','R','S','T','U','V','W','X','Y','Z','P','O','N','M','L','K','J')) {
                $driveInfo = New-Object -TypeName IO.DriveInfo -ArgumentList ('{0}:\' -f $candidate)
                if ($driveInfo.DriveType -eq [IO.DriveType]::NoRootDirectory -and
                    $null -eq (Get-PSDrive -Name $candidate -ErrorAction SilentlyContinue)) {
                    return $candidate
                }
            }
            return $null
        }
        It 'writes through a session-only drive to the local folder it maps to' {
            $letter = & $getFreeDriveLetter
            $letter | Should Not BeNullOrEmpty
            $mappedRoot = Join-Path $TestDrive 'request-mapped-root'
            $null = New-Item -Path $mappedRoot -ItemType Directory -Force
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json') -DoNotUpdateLastValid
            $null = New-PSDrive -Name $letter -PSProvider FileSystem -Root $mappedRoot -Scope Global
            try {
                $artifact = New-KNATDRARequest -RequestType Other -TargetObjectType Other -TargetIdentity 'Synthetic target' -RequestRoot ('{0}:\Requests' -f $letter) -Configuration $configuration
            }
            finally {
                Remove-PSDrive -Name $letter -Scope Global -Force -ErrorAction SilentlyContinue
            }
            $expectedFolder = Join-Path $mappedRoot 'Requests'
            [IO.Path]::GetDirectoryName($artifact.Path) | Should Be $expectedFolder
            (Test-Path -LiteralPath $artifact.Path -PathType Leaf) | Should Be $true
        }
        It 'rejects a drive letter that neither Windows nor PowerShell knows' {
            $letter = & $getFreeDriveLetter
            $letter | Should Not BeNullOrEmpty
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json') -DoNotUpdateLastValid
            $message = $null
            try { $null = New-KNATDRARequest -RequestType Other -TargetObjectType Other -TargetIdentity 'Synthetic target' -RequestRoot ('{0}:\Requests' -f $letter) -Configuration $configuration }
            catch { $message = $_.Exception.Message }
            $message | Should Match 'could not be validated as local'
        }
        It 'still rejects a relative or UNC request folder' {
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json') -DoNotUpdateLastValid
            { New-KNATDRARequest -RequestType Other -TargetObjectType Other -TargetIdentity 'Synthetic target' -RequestRoot 'Requests' -Configuration $configuration } | Should Throw 'absolute local path'
            { New-KNATDRARequest -RequestType Other -TargetObjectType Other -TargetIdentity 'Synthetic target' -RequestRoot '\\server\share\Requests' -Configuration $configuration } | Should Throw 'UNC and network paths are not supported'
        }
    }
}
