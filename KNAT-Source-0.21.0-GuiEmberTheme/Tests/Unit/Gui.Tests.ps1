#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'

Describe 'KNAT WPF GUI workspace' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $script:GuiModule = Import-Module -Name $moduleManifest -Force -PassThru
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    It 'ships well-formed XAML with all required controls' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $manager = New-Object System.Xml.XmlNamespaceManager $xaml.NameTable
        $manager.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
        foreach ($name in @(
            'SessionText', 'WorkspaceTabControl', 'TargetTextBox', 'SummaryButton', 'HealthButton',
            'TaniumServerCheckBox', 'SecurityServerCheckBox', 'EndpointInventoryKindComboBox',
            'HealthTargetTextBox', 'HealthAssessmentKindComboBox', 'HealthDiskWarningTextBox',
            'HealthDiskCriticalTextBox', 'HealthMaximumHotFixesTextBox', 'HealthAssessmentButton',
            'HealthIncludeTaniumServerCheckBox', 'HealthIncludeSecurityServerCheckBox',
            'HealthReportPathTextBox', 'HealthReportFormatComboBox', 'HealthCreateDirectoryCheckBox',
            'HealthOverwriteCheckBox', 'HealthReportButton',
            'EndpointFilterTextBox', 'EndpointProtocolComboBox', 'EndpointResultLimitComboBox',
            'EndpointLookbackDaysTextBox', 'EndpointIncludeOwnerCheckBox',
            'EndpointIncludeCommandLineCheckBox', 'EndpointIncludeUpdatesCheckBox',
            'EndpointIncludeSystemComponentsCheckBox', 'EndpointAutomaticNotRunningCheckBox',
            'EndpointInteractiveOnlyCheckBox', 'EndpointInventoryButton', 'DirectoryObjectTypeComboBox',
            'DirectoryQueryTextBox', 'DirectoryMatchModeComboBox', 'DirectoryResultLimitComboBox',
            'DirectorySearchButton', 'DirectoryToolObjectTypeComboBox', 'DirectoryIdentityTextBox',
            'DirectoryDifferenceIdentityTextBox', 'DirectoryDetailLevelComboBox',
            'DirectoryMembershipModeComboBox', 'DirectoryToolResultLimitComboBox',
            'DirectoryDetailButton', 'DirectoryMembershipButton', 'DirectoryCompareButton',
            'DirectoryReportKindComboBox', 'DirectoryReportObjectTypeComboBox',
            'DirectoryReportQueryTextBox', 'DirectoryReportMatchModeComboBox',
            'DirectoryReportResultLimitComboBox', 'DirectoryInactiveDaysTextBox',
            'DirectoryIncludeNeverLoggedOnCheckBox', 'DirectoryIncludeDisabledCheckBox',
            'DirectoryReportButton', 'DiagnosticStatusText', 'DiagnosticSnapshotButton',
            'SupportBundlePathTextBox', 'SupportIncludeLogsCheckBox',
            'SupportIncludeConfigurationCheckBox', 'SupportCreateDirectoryCheckBox',
            'SupportOverwriteCheckBox', 'SupportBundleButton',
            'DRAWorkspaceTabItem', 'DRAModuleStatusText', 'DRACheckModuleButton',
            'DRAInstallModuleButton', 'DRAQueryObjectTypeComboBox', 'DRAQueryDomainTextBox',
            'DRAQueryIdentityTextBox', 'DRARestServerTextBox', 'DRAQueryAttributesTextBox',
            'DRAQueryTimeoutTextBox', 'DRAVisiblePropertiesOnlyCheckBox', 'DRAQueryButton',
            'DRARequestTypeComboBox', 'DRATargetObjectTypeComboBox', 'DRATargetIdentityTextBox',
            'DRASummaryTextBox', 'DRAParametersTextBox', 'DRARequestRootTextBox', 'DRACreateButton',
            'DRAGroupMoveStatusText', 'DRAGroupMovePathTextBox', 'DRAGroupMoveBrowseButton',
            'DRAGroupMoveImportButton', 'DRAGroupMoveOfflineValidateButton',
            'DRAGroupMoveOnlineValidateButton', 'DRAGroupMoveTicketTextBox',
            'DRAGroupMoveReasonTextBox', 'DRAGroupMoveConfirmationTextBox',
            'DRAGroupMoveWhatIfButton', 'DRAGroupMoveExecuteButton',
            'DRAGroupMoveOperationIdTextBox', 'DRAGroupMoveRefreshOperationButton',
            'ResultViewTabControl', 'ResultDataGrid', 'OutputTextBox', 'HistoryDataGrid',
            'ExportButton', 'ClearButton', 'CloseButton', 'StatusText'
        )) {
            ($null -ne $xaml.SelectSingleNode("//*[@x:Name='$name']", $manager)) | Should Be $true
        }
    }

    It 'returns a typed GUI availability contract' {
        $availability = & $script:GuiModule { Get-KNATGuiAvailability }
        $availability.PSObject.TypeNames[0] | Should Be 'KNAT.GuiAvailability'
        (@('Available', 'Unavailable') -contains $availability.State) | Should Be $true
        [string]::IsNullOrWhiteSpace($availability.Message) | Should Be $false
    }

    It 'validates GUI mode without opening a window' {
        $session = Start-KNAT -Mode Gui -NoGuiShow -PassThru
        $session.SelectedMode | Should Be 'Gui'
        (@('Ready', 'Unavailable') -contains $session.ModeState) | Should Be $true
        [string]::IsNullOrWhiteSpace($session.ModeMessage) | Should Be $false
    }

    It 'keeps GUI implementation helpers private and endpoint actions read-only' {
        foreach ($name in @(
            'Get-KNATGuiAvailability', 'Show-KNATMainWindow', 'Show-KNATMainWindowCore',
            'Resolve-KNATLocalGuiExportPath', 'Export-KNATGuiResult',
            'ConvertTo-KNATGuiResultCollection', 'ConvertFrom-KNATGuiDRAParameters', 'Get-KNATGuiResultNotice',
            'ConvertTo-KNATGuiDRAGroupMovePlanRow', 'Get-KNATGuiDRAGroupMoveConfirmationText',
            'Test-KNATGuiDRAGroupMoveConfirmation'
        )) {
            ($null -eq (Get-Command -Name $name -ErrorAction SilentlyContinue)) | Should Be $true
        }
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $coreSource.Contains('Get-KNATComputerSummary') | Should Be $true
        $coreSource.Contains('Get-KNATHealthAssessment') | Should Be $true
        foreach ($prohibitedCommand in @('Restart-Computer', 'Stop-Computer', 'Set-ItemProperty', 'Invoke-Command')) {
            $coreSource.Contains($prohibitedCommand) | Should Be $false
        }
    }

    It 'provides workspace navigation and structured table JSON and history views' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $text = $xaml.OuterXml
        $text.Contains('Header="Endpoint"') | Should Be $true
        $text.Contains('Header="Health"') | Should Be $true
        $text.Contains('Header="Directory Search"') | Should Be $true
        $text.Contains('Header="Directory Tools"') | Should Be $true
        $text.Contains('Header="Directory Reports"') | Should Be $true
        $text.Contains('Header="Diagnostics"') | Should Be $true
        $text.Contains('Header="DRA (Parked)"') | Should Be $true
        $text.Contains('Header="Table"') | Should Be $true
        $text.Contains('Header="JSON"') | Should Be $true
        $text.Contains('Header="Session History"') | Should Be $true
    }

    It 'exposes core operational network device and event inventory choices' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $text = $xaml.OuterXml
        foreach ($tag in @(
            'OperatingSystem', 'Hardware', 'Network', 'Session', 'PendingRestart',
            'InstalledSoftware', 'Process', 'Service', 'NetworkConnection',
            'Printer', 'PrintJob', 'BitLocker', 'LogonEvent', 'WindowsUpdateEvent'
        )) {
            $text.Contains(('Tag="{0}"' -f $tag)) | Should Be $true
        }
        $text.Contains('Tag="500"') | Should Be $true
    }

    It 'normalizes successful target-result data and nested inventory collections' {
        $state = & $script:GuiModule {
            $processes = @([pscustomobject]@{Name='one.exe'}, [pscustomobject]@{Name='two.exe'})
            $targetResult = [pscustomobject]@{
                Succeeded=$true
                Data=[pscustomobject]@{ Processes=$processes }
            }
            $failedResult = [pscustomobject]@{ Succeeded=$false; Status='AccessDenied'; Data=$null }
            [pscustomobject]@{
                Rows=@(ConvertTo-KNATGuiResultCollection -InputObject @($targetResult))
                FailureRows=@(ConvertTo-KNATGuiResultCollection -InputObject @($failedResult))
                Notice=Get-KNATGuiResultNotice -InputObject @([pscustomobject]@{Succeeded=$true;Data=[pscustomobject]@{Truncated=$true}})
            }
        }
        $state.Rows.Count | Should Be 2
        $state.Rows[1].Name | Should Be 'two.exe'
        $state.FailureRows.Count | Should Be 1
        $state.FailureRows[0].Status | Should Be 'AccessDenied'
        $state.Notice | Should Match 'result limit'
    }

    It 'wires the endpoint inventory workspace only to existing read-only commands' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        foreach ($name in @(
            'Get-KNATOperatingSystemInventory', 'Get-KNATHardwareInventory', 'Get-KNATNetworkInventory',
            'Get-KNATSession', 'Test-KNATPendingRestart', 'Get-KNATInstalledSoftware',
            'Get-KNATProcess', 'Get-KNATService', 'Get-KNATNetworkConnection',
            'Get-KNATPrinter', 'Get-KNATPrintJob', 'Get-KNATBitLockerStatus',
            'Get-KNATLogonEvent', 'Get-KNATWindowsUpdateEvent'
        )) {
            $coreSource.Contains($name) | Should Be $true
        }
        $coreSource.Contains('MaximumTargets=1') | Should Be $true
        $coreSource.Contains('MaxEvents = $request.ResultLimit') | Should Be $true
        $coreSource.Contains('MaxRecords = $request.ResultLimit') | Should Be $true
    }

    It 'keeps sensitive endpoint details opt-in and exposes no endpoint mutation actions' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $coreSource.Contains('if ($request.IncludeOwner)') | Should Be $true
        $coreSource.Contains('if ($request.IncludeCommandLine)') | Should Be $true
        foreach ($prohibitedCommand in @(
            'Stop-Process', 'Stop-Service', 'Start-Service', 'Restart-Service', 'Remove-Printer',
            'Remove-PrintJob', 'Disable-NetAdapter', 'Enable-NetAdapter', 'Restart-Computer',
            'Install-WindowsUpdate', 'Start-WUScan'
        )) {
            $coreSource.Contains($prohibitedCommand) | Should Be $false
        }
    }

    It 'wires bounded user computer and group directory searches' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $coreSource.Contains('Find-KNATADUser') | Should Be $true
        $coreSource.Contains('Find-KNATADComputer') | Should Be $true
        $coreSource.Contains('Find-KNATADGroup') | Should Be $true
        $coreSource.Contains('ResultLimit') | Should Be $true
        $coreSource.Contains('-Configuration $Configuration') | Should Be $true
    }


    It 'normalizes nested search membership member and comparison response rows' {
        $state = & $script:GuiModule {
            $one = [pscustomobject]@{ Name='One' }
            $two = [pscustomobject]@{ Name='Two' }
            [pscustomobject]@{
                Items       = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Items=@($one,$two) }))
                Memberships = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Memberships=@($one,$two) }))
                Members     = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Members=@($one,$two) }))
                Comparisons = @(ConvertTo-KNATGuiResultCollection -InputObject @([pscustomobject]@{ Comparisons=@($one,$two) }))
            }
        }
        $state.Items.Count | Should Be 2
        $state.Memberships.Count | Should Be 2
        $state.Members.Count | Should Be 2
        $state.Comparisons.Count | Should Be 2
        $state.Items[1].Name | Should Be 'Two'
    }


    It 'surfaces truncated incomplete and provider warning notices' {
        $notice = & $script:GuiModule {
            Get-KNATGuiResultNotice -InputObject @(
                [pscustomobject]@{ Truncated=$true; IsComplete=$false; Warnings=@('Nested lookup failed.') }
            )
        }
        $notice | Should Match 'result limit'
        $notice | Should Match 'incomplete directory results'
        $notice | Should Match 'Nested lookup failed'
    }

    It 'preserves standalone directory detail objects as one result row' {
        $rows = @(& $script:GuiModule {
            $detail = [pscustomobject]@{ ObjectType='User'; Identity='test.user'; Attributes=[ordered]@{ cn='Test User' } }
            ConvertTo-KNATGuiResultCollection -InputObject @($detail)
        })
        $rows.Count | Should Be 1
        $rows[0].Identity | Should Be 'test.user'
        $rows[0].Attributes['cn'] | Should Be 'Test User'
    }

    It 'wires bounded directory detail membership member and comparison commands' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        foreach ($name in @(
            'Get-KNATADUserDetail', 'Get-KNATADComputerDetail', 'Get-KNATADGroupDetail',
            'Get-KNATADGroupMembership', 'Get-KNATADGroupMember', 'Compare-KNATADGroupMembership'
        )) {
            $coreSource.Contains($name) | Should Be $true
        }
        $coreSource.Contains('ResultLimit $tool.ResultLimit') | Should Be $true
        $coreSource.Contains('-Configuration $Configuration') | Should Be $true
    }

    It 'does not expose directory mutation commands in the GUI workspace' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        foreach ($prohibitedCommand in @(
            'Set-ADUser', 'Set-ADComputer', 'Set-ADGroup', 'Add-ADGroupMember',
            'Remove-ADGroupMember', 'Enable-ADAccount', 'Disable-ADAccount', 'Remove-ADObject'
        )) {
            $coreSource.Contains($prohibitedCommand) | Should Be $false
        }
    }


    It 'wires bounded organizational-unit account administrative and mailbox reports' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        foreach ($name in @(
            'Get-KNATADOrganizationalUnit', 'Get-KNATADAccountReport',
            'Find-KNATADAdministrativeAccount', 'Find-KNATADOrganizationalMailbox'
        )) {
            $coreSource.Contains($name) | Should Be $true
        }
        $coreSource.Contains('InactiveDays=$report.InactiveDays') | Should Be $true
        $coreSource.Contains('ResultLimit=$report.ResultLimit') | Should Be $true
        $coreSource.Contains('-Configuration $Configuration') | Should Be $true
    }

    It 'exposes explicit stale-report approximation and bounded report controls' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $text = $xaml.OuterXml
        $text.Contains('lastLogonTimestamp') | Should Be $true
        $text.Contains('Tag="500"') | Should Be $true
        $text.Contains('DirectoryIncludeNeverLoggedOnCheckBox') | Should Be $true
        $text.Contains('DirectoryIncludeDisabledCheckBox') | Should Be $true
    }

    It 'parses GUI DRA parameter JSON as named values and rejects non-object input' {
        $state = & $script:GuiModule {
            $valid = ConvertFrom-KNATGuiDRAParameters -Json '{"Attribute":"title","Values":["One","Two"]}'
            $empty = ConvertFrom-KNATGuiDRAParameters -Json ' {} '
            $accepted = New-Object System.Collections.Generic.List[string]
            foreach ($json in @('["not","an","object"]', '[{"Attribute":"title"}]', '[]', '"text"', '5', 'true', 'null')) {
                try { $null = ConvertFrom-KNATGuiDRAParameters -Json $json; $accepted.Add($json) }
                catch { if ($_.Exception.Message -notmatch 'top-level object') { $accepted.Add("$json (wrong error)") } }
            }
            [pscustomobject]@{ Valid=$valid; EmptyIsDictionary=($empty -is [System.Collections.IDictionary]); Accepted=@($accepted) }
        }
        $state.Valid['Attribute'] | Should Be 'title'
        @($state.Valid['Values']).Count | Should Be 2
        $state.EmptyIsDictionary | Should Be $true
        ($state.Accepted -join ', ') | Should Be ''
    }

    It 'parks DRA in shipped configuration without startup discovery or installation prompts' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $text = $xaml.OuterXml
        $configuration = Get-KNATConfiguration -DoNotUpdateLastValid
        $configuration.EffectiveConfiguration.DRA.enabled | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowInstallPrompt | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowGroupMove | Should Be $false
        $text.Contains('Header="DRA (Parked)"') | Should Be $true
        $text.Contains('IsEnabled="False"') | Should Be $true
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $coreSource.Contains("if ([bool]`$effectiveConfiguration.DRA.enabled)") | Should Be $true
        $coreSource.Contains('No provider discovery or installation prompt was performed.') | Should Be $true
        foreach ($prohibitedCommand in @('Set-DRA','New-DRA','Remove-DRA','Move-DRA','Add-DRA')) {
            $coreSource.Contains($prohibitedCommand) | Should Be $false
        }
    }

    It 'wires local diagnostics and support-bundle creation without remote activity' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $coreSource.Contains('Get-KNATDiagnosticSnapshot') | Should Be $true
        $coreSource.Contains('Export-KNATSupportBundle') | Should Be $true
        $coreSource.Contains('SupportIncludeLogsCheckBox') | Should Be $true
        $coreSource.Contains('SupportIncludeConfigurationCheckBox') | Should Be $true
        foreach ($prohibitedCommand in @('Invoke-Command','New-PSSession','Enter-PSSession','Invoke-WebRequest')) {
            $coreSource.Contains($prohibitedCommand) | Should Be $false
        }
    }

    It 'wires confirmed local-only DRA handoff creation without submission or directory mutation' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $notice = & $script:GuiModule {
            Get-KNATGuiResultNotice -InputObject @([pscustomobject]@{ SubmissionState='NotSubmitted' })
        }
        $coreSource.Contains('New-KNATDRARequest') | Should Be $true
        $coreSource.Contains('MessageBoxButton]::YesNo') | Should Be $true
        $coreSource.Contains('Confirm=$false') | Should Be $true
        $coreSource.Contains('.DRA.requestTypes') | Should Be $true
        $notice | Should Match 'local only'
        $notice | Should Match 'not been submitted'
    }


    It 'exposes selectable health assessment kinds and validated one-target controls' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $text = $xaml.OuterXml
        foreach ($tag in @('Consolidated','Endpoint','ConfigMgr','Tanium','WindowsUpdate','EndpointSecurity','WindowsBaseline')) {
            $text.Contains(('Tag="{0}"' -f $tag)) | Should Be $true
        }
        $text.Contains('HealthDiskWarningTextBox') | Should Be $true
        $text.Contains('HealthDiskCriticalTextBox') | Should Be $true
        $text.Contains('HealthMaximumHotFixesTextBox') | Should Be $true
    }

    It 'wires every health workspace mode to existing read-only commands' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        foreach ($name in @(
            'Get-KNATEndpointHealth', 'Get-KNATConfigMgrClientHealth', 'Get-KNATTaniumClientHealth',
            'Get-KNATWindowsUpdateStatus', 'Get-KNATEndpointSecurityHealth', 'Get-KNATWindowsBaseline',
            'Get-KNATHealthAssessment'
        )) {
            $coreSource.Contains($name) | Should Be $true
        }
        $coreSource.Contains('InputObject=@($request.Target); MaximumTargets=1') | Should Be $true
    }

    It 'keeps thresholds and management-server detail choices explicit' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $coreSource.Contains('Disk critical percent must be less than disk warning percent.') | Should Be $true
        $coreSource.Contains('Maximum hot fixes must be a whole number from 1 through 100.') | Should Be $true
        $coreSource.Contains('if ($request.IncludeTaniumServerNames)') | Should Be $true
        $coreSource.Contains('if ($request.IncludeSecurityManagementServerNames)') | Should Be $true
    }

    It 'writes only explicit local health reports from successful assessment results' {
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $coreSource.Contains('Export-KNATHealthReport') | Should Be $true
        $coreSource.Contains('LastHealthResults') | Should Be $true
        $coreSource.Contains("PSObject.Properties['Succeeded']") | Should Be $true
        $coreSource.Contains('Run a successful health assessment before writing a health report.') | Should Be $true
        foreach ($prohibitedCommand in @('Repair-WindowsImage','Start-MpScan','Invoke-CMClientAction','Restart-Computer','Install-WindowsUpdate')) {
            $coreSource.Contains($prohibitedCommand) | Should Be $false
        }
    }

    It 'exports GUI results to local JSON and flattened CSV' {
        $jsonPath = Join-Path $TestDrive 'gui-results.json'
        $csvPath = Join-Path $TestDrive 'gui-results.csv'
        $records = @(
            [pscustomobject]@{ Name='One'; State='Healthy'; Values=@('A','B') },
            [pscustomobject]@{ Name='Two'; State='Warning'; Values=@('C') }
        )
        $artifacts = & $script:GuiModule {
            param($InputRecords, $JsonPath, $CsvPath)
            @(
                Export-KNATGuiResult -InputObject $InputRecords -Path $JsonPath -Format Json
                Export-KNATGuiResult -InputObject $InputRecords -Path $CsvPath -Format Csv
            )
        } $records $jsonPath $csvPath
        $artifacts.Count | Should Be 2
        $artifacts[0].PSObject.TypeNames[0] | Should Be 'KNAT.GuiExportArtifact'
        $artifacts[0].RecordCount | Should Be 2
        (Test-Path -LiteralPath $jsonPath) | Should Be $true
        (Test-Path -LiteralPath $csvPath) | Should Be $true
        $csvRows = @(Import-Csv -LiteralPath $csvPath)
        $csvRows[0].Values | Should Be '["A","B"]'
    }

    It 'rejects network and provider-qualified GUI export paths' {
        foreach ($path in @('\\server\share\results.json', '//server/share/results.json', 'https://server/results.json', 'FileSystem::C:\Temp\results.json')) {
            $rejected = $false
            $message = $null
            try {
                $null = & $script:GuiModule {
                    param($OutputPath)
                    Export-KNATGuiResult -InputObject @([pscustomobject]@{ Value=1 }) -Path $OutputPath -Format Json -ErrorAction Stop
                } $path
            }
            catch {
                $rejected = $true
                $message = $_.Exception.Message
            }
            $rejected | Should Be $true
            $message | Should Match 'local file-system path'
        }
    }
}
