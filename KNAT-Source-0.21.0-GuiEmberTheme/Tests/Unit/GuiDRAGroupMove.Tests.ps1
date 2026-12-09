#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
$corePath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'

Describe 'KNAT GUI DRA group-move safeguards' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $script:GuiDraModule = Import-Module -Name $moduleManifest -Force -PassThru
    }
    AfterAll { Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue }

    It 'ships the DRA workspace parked with all group-move controls present' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $manager = New-Object System.Xml.XmlNamespaceManager $xaml.NameTable
        $manager.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
        foreach ($name in @(
            'DRAWorkspaceTabItem','DRAGroupMoveStatusText','DRAGroupMovePathTextBox',
            'DRAGroupMoveBrowseButton','DRAGroupMoveImportButton','DRAGroupMoveOfflineValidateButton',
            'DRAGroupMoveOnlineValidateButton','DRAGroupMoveTicketTextBox','DRAGroupMoveReasonTextBox',
            'DRAGroupMoveConfirmationTextBox','DRAGroupMoveWhatIfButton','DRAGroupMoveExecuteButton',
            'DRAGroupMoveOperationIdTextBox','DRAGroupMoveRefreshOperationButton'
        )) {
            ($null -ne $xaml.SelectSingleNode("//*[@x:Name='$name']", $manager)) | Should Be $true
        }
        $tab = $xaml.SelectSingleNode("//*[@x:Name='DRAWorkspaceTabItem']", $manager)
        [string]$tab.IsEnabled | Should Be 'False'
    }

    It 'creates plan-specific case-sensitive execution confirmation text' {
        $state = & $script:GuiDraModule {
            $plan = [pscustomobject]@{
                PlanId=[guid]'12345678-1234-1234-1234-1234567890ab'
                Items=@(
                    [pscustomobject]@{EligibleForExecution=$true},
                    [pscustomobject]@{EligibleForExecution=$true}
                )
            }
            [pscustomobject]@{
                Phrase=Get-KNATGuiDRAGroupMoveConfirmationText -Plan $plan
                Exact=Test-KNATGuiDRAGroupMoveConfirmation -Plan $plan -ConfirmationText 'MOVE 2 GROUPS 12345678'
                WrongCase=Test-KNATGuiDRAGroupMoveConfirmation -Plan $plan -ConfirmationText 'move 2 groups 12345678'
            }
        }
        $state.Phrase | Should Be 'MOVE 2 GROUPS 12345678'
        $state.Exact | Should Be $true
        $state.WrongCase | Should Be $false
    }

    It 'normalizes imported and validated plans into explicit preview statuses' {
        $rows = @(& $script:GuiDraModule {
            $plan = [pscustomobject]@{
                PlanId=[guid]'12345678-1234-1234-1234-1234567890ab'
                Items=@(
                    [pscustomobject]@{RowNumber=1;IsValid=$true;IsNoOp=$false;OnlineValidated=$false;EligibleForExecution=$true;DistinguishedName='CN=One,OU=A,DC=example,DC=mil';TargetContainer='OU=B,DC=example,DC=mil';Domain='example.mil';ExpectedDistinguishedName='CN=One,OU=B,DC=example,DC=mil';Ticket='T1';Reason='R1';ValidationErrors=@();ValidationWarnings=@()},
                    [pscustomobject]@{RowNumber=2;IsValid=$false;IsNoOp=$false;OnlineValidated=$false;EligibleForExecution=$false;DistinguishedName='bad';TargetContainer='bad';Domain='';ExpectedDistinguishedName='';Ticket='';Reason='';ValidationErrors=@('Invalid DN');ValidationWarnings=@()},
                    [pscustomobject]@{RowNumber=3;IsValid=$true;IsNoOp=$true;OnlineValidated=$false;EligibleForExecution=$false;DistinguishedName='CN=Three,OU=B,DC=example,DC=mil';TargetContainer='OU=B,DC=example,DC=mil';Domain='example.mil';ExpectedDistinguishedName='CN=Three,OU=B,DC=example,DC=mil';Ticket='T3';Reason='R3';ValidationErrors=@();ValidationWarnings=@('No move required')}
                )
            }
            ConvertTo-KNATGuiDRAGroupMovePlanRow -Plan $plan
        })
        $rows.Count | Should Be 3
        $rows[0].Status | Should Be 'OfflineValid'
        $rows[1].Status | Should Be 'Invalid'
        $rows[1].ValidationErrors | Should Match 'Invalid DN'
        $rows[2].Status | Should Be 'NoOp'
    }

    It 'wires guarded planning validation execution and operation refresh without weakening controls' {
        $source = [IO.File]::ReadAllText($corePath)
        foreach ($name in @(
            'Import-KNATDRAGroupMovePlan','Test-KNATDRAGroupMovePlan','Invoke-KNATDRAGroupMove',
            'Get-KNATOperation','Get-KNATOperationProgress','Get-KNATOperationResult',
            'Test-KNATGuiDRAGroupMoveConfirmation','DRA.allowGroupMove','DRAGroupMoveInputsDirty',
            'Add_TextChanged','-WhatIf','-Confirm:$false'
        )) { $source.Contains($name) | Should Be $true }
        $source.Contains('IgnoreCertificateErrors') | Should Be $false
        $source.Contains('Move-DRAGroup -') | Should Be $false
        $source.Contains('automatically roll back') | Should Be $true
    }
}
