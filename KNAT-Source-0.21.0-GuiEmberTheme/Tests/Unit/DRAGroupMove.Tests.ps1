#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
Describe 'KNAT DRA group-move foundation' {
    BeforeAll { $script:Module = Import-Module $moduleManifest -Force -PassThru }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }

    It 'imports the legacy MoveToOU CSV shape without network activity' {
        $path = Join-Path $TestDrive 'moves.csv'
        @'
distinguishedName,MoveToOU,Ticket,Reason
"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CHG-1,"Approved move"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
        $plan = Import-KNATDRAGroupMovePlan -Path $path
        $plan.PSObject.TypeNames[0] | Should Be 'KNAT.DRA.GroupMovePlan'
        $plan.RowCount | Should Be 1
        $plan.EligibleCount | Should Be 1
        $plan.Items[0].ExpectedDistinguishedName | Should Be 'CN=Group One,OU=New,DC=example,DC=mil'
        $plan.Items[0].Domain | Should Be 'example.mil'
        $plan.ReadyForExecution | Should Be $false
    }

    It 'reports duplicates, no-op rows, and cross-domain rows' {
        $path = Join-Path $TestDrive 'invalid.csv'
        @'
distinguishedName,TargetContainer
"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil"
"CN=Group One,OU=Old,DC=example,DC=mil","OU=Other,DC=example,DC=mil"
"CN=No Op,OU=Same,DC=example,DC=mil","OU=Same,DC=example,DC=mil"
"CN=Cross,OU=Old,DC=example,DC=mil","OU=New,DC=other,DC=mil"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
        $plan = Import-KNATDRAGroupMovePlan -Path $path
        $plan.RowCount | Should Be 4
        $plan.InvalidCount | Should Be 2
        $plan.NoOpCount | Should Be 1
        $plan.Items[1].IsDuplicate | Should Be $true
        ($plan.Items[3].ValidationErrors -join ' ') | Should Match 'Cross-domain'
    }

    It 'keeps shipped group moves separately disabled' {
        $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
        $configuration.EffectiveConfiguration.DRA.enabled | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowGroupMove | Should Be $false
    }

    It 'applies ticket and reason requirements during offline validation' {
        $path = Join-Path $TestDrive 'requirements.csv'
        'distinguishedName,MoveToOU' | Set-Content -LiteralPath $path -Encoding UTF8
        '"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil"' | Add-Content -LiteralPath $path -Encoding UTF8
        $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $TestDrive 'none.json') -LastValidConfigurationPath (Join-Path $TestDrive 'last.json')
        $configuration.EffectiveConfiguration.Safety.requireTicket = $true
        $configuration.EffectiveConfiguration.Safety.requireReason = $true
        $plan = Import-KNATDRAGroupMovePlan -Path $path
        $tested = Test-KNATDRAGroupMovePlan -Plan $plan -Configuration $configuration
        $tested.InvalidCount | Should Be 1
        ($tested.Items[0].ValidationErrors -join ' ') | Should Match 'ticket'
        ($tested.Items[0].ValidationErrors -join ' ') | Should Match 'reason'
    }

    It 'splits escaped distinguished-name components and derives the DNS domain' {
        $result = & $script:Module {
            [pscustomobject]@{
                Parts = @(Split-KNATDistinguishedName -DistinguishedName 'CN=Group\, One,OU=Old,DC=example,DC=mil')
                Domain = Get-KNATDnsDomainFromDistinguishedName -DistinguishedName 'CN=Group\, One,OU=Old,DC=example,DC=mil'
            }
        }
        $result.Parts.Count | Should Be 4
        $result.Parts[0] | Should Be 'CN=Group\, One'
        $result.Domain | Should Be 'example.mil'
    }

    It 'requires online validation before execution' {
        $path = Join-Path $TestDrive 'offline.csv'
        @'
distinguishedName,MoveToOU
"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
        $plan = Import-KNATDRAGroupMovePlan -Path $path
        $threw = $false
        try { $null = Invoke-KNATDRAGroupMove -Plan $plan -Confirm:$false } catch { $threw = $true }
        $threw | Should Be $true
    }

    It 'online-validates and executes one synthetic move with verification' {
        $path = Join-Path $TestDrive 'synthetic-online.csv'
        @'
distinguishedName,MoveToOU,Ticket,Reason
"CN=Group One,OU=Old,DC=example,DC=mil","OU=New,DC=example,DC=mil",CHG-1,"Synthetic test"
'@ | Set-Content -LiteralPath $path -Encoding UTF8
        $operationRoot = Join-Path $TestDrive 'operations'
        $result = & $script:Module {
            param($CsvPath, $OperationsPath)
            $script:CurrentGroupDn = 'CN=Group One,OU=Old,DC=example,DC=mil'
            function Get-DRAGroup {
                [CmdletBinding()]
                param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                    [switch]$VisiblePropertiesOnly,[int]$Timeout)
                [pscustomobject]@{ DistinguishedName=$script:CurrentGroupDn; Domain=$Domain; Identifier=$Identifier }
            }
            function Get-DRAOU {
                [CmdletBinding()]
                param([string]$Domain,[string]$Identifier,[string[]]$Attributes,[string[]]$PowersForOperations,
                    [switch]$VisiblePropertiesOnly,[int]$Timeout)
                [pscustomobject]@{ DistinguishedName=$Identifier; Domain=$Domain }
            }
            function Move-DRAGroup {
                [CmdletBinding()]
                param([string]$Domain,[string]$Identifier,[string]$TargetContainer,[int]$Timeout,[switch]$Force)
                $firstComma = $Identifier.IndexOf(',')
                $script:CurrentGroupDn = $Identifier.Substring(0,$firstComma) + ',' + $TargetContainer
                [pscustomobject]@{ Moved=$true; DistinguishedName=$script:CurrentGroupDn; Force=[bool]$Force }
            }
            $configuration = Get-KNATConfiguration -UserConfigurationPath (Join-Path $OperationsPath 'none.json') -LastValidConfigurationPath (Join-Path $OperationsPath 'last.json')
            $configuration.EffectiveConfiguration.DRA.enabled = $true
            $configuration.EffectiveConfiguration.DRA.allowGroupMove = $true
            $plan = Import-KNATDRAGroupMovePlan -Path $CsvPath
            $online = Test-KNATDRAGroupMovePlan -Plan $plan -Online -Configuration $configuration
            $execution = @(Invoke-KNATDRAGroupMove -Plan $online -Configuration $configuration -OperationRoot $OperationsPath -Confirm:$false -VerificationTimeoutSeconds 2 -VerificationPollSeconds 1)
            [pscustomobject]@{ Plan=$online; Execution=$execution; CurrentDn=$script:CurrentGroupDn }
        } $path $operationRoot
        $result.Plan.ReadyForExecution | Should Be $true
        $result.Plan.Items[0].SourceResolved | Should Be $true
        $result.Plan.Items[0].TargetResolved | Should Be $true
        $result.Execution.Count | Should Be 1
        $result.Execution[0].Status | Should Be 'MovedAndVerified'
        $result.Execution[0].Changed | Should Be $true
        $result.CurrentDn | Should Be 'CN=Group One,OU=New,DC=example,DC=mil'
        (Test-Path -LiteralPath $operationRoot -PathType Container) | Should Be $true
    }

    It 'contains no certificate-bypass or automatic move retry path' {
        $invokeSource = Get-Content -LiteralPath (Join-Path $sourceRoot 'Source\KNAT\Public\DRA\Invoke-KNATDRAGroupMove.ps1') -Raw
        $privateSource = Get-Content -LiteralPath (Join-Path $sourceRoot 'Source\KNAT\Private\DRA\Invoke-KNATDRAGroupMoveCommand.ps1') -Raw
        $privateSource | Should Not Match 'IgnoreCertificateErrors'
        $invokeSource | Should Not Match 'RetryCount|ShouldRetry|Move-DRAGroup.+Move-DRAGroup'
        $invokeSource | Should Match 'SupportsShouldProcess'
        $invokeSource | Should Match "ConfirmImpact = 'High'"
    }
}
