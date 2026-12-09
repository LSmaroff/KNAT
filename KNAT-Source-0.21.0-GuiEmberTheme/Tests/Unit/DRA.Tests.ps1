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
    It 'rejects unsupported or network installer paths before launching anything' {
        $unsupported = Join-Path $TestDrive 'setup.txt'
        Set-Content -LiteralPath $unsupported -Value 'not an installer'
        $unsupportedRejected=$false
        $networkRejected=$false
        try { $null=& $script:Module { param($Path) Start-KNATDRAInstaller -InstallerPath $Path -Confirm:$false } $unsupported } catch { $unsupportedRejected=$true }
        try { $null=& $script:Module { Start-KNATDRAInstaller -InstallerPath '\\server\share\dra.msi' -Confirm:$false } } catch { $networkRejected=$true }
        $unsupportedRejected | Should Be $true
        $networkRejected | Should Be $true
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
    It 'writes a local JSON artifact through the public command' {
        $configuration=Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
        $artifact=New-KNATDRARequest -RequestType Other -TargetObjectType Other -TargetIdentity 'Synthetic target' -Summary 'Synthetic test only' -Parameters ([ordered]@{Purpose='UnitTest'}) -RequestRoot $TestDrive -Configuration $configuration
        (Test-Path -LiteralPath $artifact.Path -PathType Leaf) | Should Be $true
        $stored=Get-Content -LiteralPath $artifact.Path -Raw | ConvertFrom-Json
        $stored.RequestId | Should Be ([string]$artifact.RequestId)
        $stored.SubmissionState | Should Be 'NotSubmitted'
    }
}
