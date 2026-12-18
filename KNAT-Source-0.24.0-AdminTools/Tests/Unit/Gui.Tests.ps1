#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
$corePath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'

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
            'SessionText', 'WorkspaceTabControl', 'TargetTextBox', 'SummaryButton',
            'EndpointWorkspaceTabItem', 'DirectoryWorkspaceTabItem', 'DiagnosticsWorkspaceTabItem', 'DirectoryViewTabControl',
            'CommandBar', 'CommandPaletteTextBox', 'GaugeItemsControl',
            'EndpointConnectButton', 'EndpointElevateButton', 'EndpointBackButton', 'EndpointStateText', 'EndpointUserText',
            'EndpointSystemText', 'EndpointAdminNotice', 'EndpointViewHeader', 'EndpointHomeView', 'EndpointPowerView',
            'EndpointPolicyView', 'EndpointSoftwareView', 'EndpointInventoryView', 'EndpointHealthView', 'EndpointServiceView',
            'EndpointProcessView',
            'EndpointConsoleTileButton', 'EndpointPowerTileButton', 'EndpointPolicyTileButton',
            'EndpointSoftwareTileButton', 'EndpointInventoryTileButton', 'EndpointHealthTileButton',
            'EndpointProcessTileButton', 'EndpointServiceTileButton', 'EndpointToolsTileButton',
            'EndpointRdpButton', 'EndpointCompMgmtButton', 'EndpointEventViewerButton', 'EndpointServicesConsoleButton',
            'EndpointAdminShareButton', 'EndpointGpResultButton', 'EndpointBitLockerKeyButton',
            'EndpointUninstallNameTextBox', 'EndpointUninstallButton', 'EndpointKbTextBox', 'EndpointKbSearchButton',
            'EndpointKbInstallSelectedButton', 'EndpointKbInstallFileButton', 'EndpointScriptFolderTextBox',
            'EndpointScriptBrowseButton', 'EndpointScriptListButton', 'EndpointScriptComboBox', 'EndpointScriptRunOnComboBox',
            'EndpointScriptRunButton', 'EndpointCopyDestinationTextBox', 'EndpointCopyFileButton',
            'RsatStatusButton', 'RsatInstallButton', 'ResultAllColumnsCheckBox', 'ResultDetailsCheckBox',
            'EndpointPackagePathTextBox', 'EndpointPackageBrowseButton', 'EndpointPackageTypeComboBox', 'EndpointPackageDeployButton',
            'EndpointProfileDaysTextBox', 'EndpointProfilePreviewButton', 'EndpointProfileRemoveButton',
            'EndpointStorageDriveTextBox', 'EndpointStorageScanButton', 'EndpointStorageShowButton',
            'EndpointRestartButton', 'EndpointShutdownButton', 'EndpointSessionComboBox',
            'EndpointSessionsRefreshButton', 'EndpointLogOffButton',
            'EndpointGroupPolicyButton', 'EndpointCcmMachinePolicyButton', 'EndpointCcmHardwareInventoryButton',
            'EndpointCcmSoftwareInventoryButton', 'EndpointCcmUpdateScanButton', 'EndpointCcmUpdateEvaluationButton',
            'EndpointCcmApplicationEvaluationButton', 'EndpointTaniumRestartButton',
            'EndpointSoftwareListButton', 'EndpointUpdateStatusButton', 'EndpointPendingRestartButton',
            'EndpointUpdateEventsButton',
            'EndpointServiceNameTextBox', 'EndpointServiceListButton', 'EndpointServiceStartButton',
            'EndpointServiceStopButton', 'EndpointServiceRestartButton',
            'EndpointProcessTextBox', 'EndpointProcessListButton', 'EndpointProcessEndButton',
            'EndpointPrinterListButton', 'EndpointPrintClearButton', 'EndpointDnsFlushButton',
            'EndpointInventoryKindComboBox',
            'HealthAssessmentKindComboBox', 'HealthDiskWarningTextBox',
            'HealthDiskCriticalTextBox', 'HealthMaximumHotFixesTextBox', 'HealthAssessmentButton',
            'HealthIncludeTaniumServerCheckBox', 'HealthIncludeSecurityServerCheckBox',
            'HealthReportPathTextBox', 'HealthReportFormatComboBox', 'HealthCreateDirectoryCheckBox',
            'HealthOverwriteCheckBox', 'HealthReportButton',
            'EndpointFilterTextBox', 'EndpointProtocolComboBox', 'EndpointResultLimitComboBox',
            'EndpointLookbackDaysTextBox', 'EndpointIncludeOwnerCheckBox',
            'EndpointIncludeCommandLineCheckBox', 'EndpointIncludeUpdatesCheckBox',
            'EndpointIncludeSystemComponentsCheckBox', 'EndpointAutomaticNotRunningCheckBox',
            'EndpointInteractiveOnlyCheckBox', 'EndpointInventoryButton', 'DirectoryDomainComboBox', 'DirectoryObjectTypeComboBox',
            'DirectoryUserCriteriaGrid', 'DirectoryDodIdTextBox', 'DirectoryGivenNameTextBox', 'DirectorySurnameTextBox',
            'DirectoryOrganizationTextBox', 'DirectoryRankComboBox', 'DirectoryGroupCriteriaPanel',
            'DirectoryGroupCategoryComboBox', 'DirectoryResolveIPCheckBox',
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
            'TaniumWorkspaceTabItem', 'TaniumConnectionStatusText', 'TaniumServerTextBox', 'TaniumSaveServerButton', 'TaniumApiTokenBox',
            'TaniumKeyExpiryTextBox', 'TaniumTokenExpiryBanner', 'TaniumTokenExpiryText', 'TaniumTokenHelpButton', 'TaniumTokenHelpPanel',
            'TaniumHelpAddressTextBox', 'TaniumCopyAddressButton', 'TaniumSearchFieldComboBox', 'TaniumSearchMatchComboBox',
            'TaniumSearchValueTextBox', 'TaniumSearchButton', 'TaniumSearchSensorPanel', 'TaniumSearchSensorTextBox',
            'TaniumSearchSensorComboBox', 'TaniumLoadSensorsButton',
            'TaniumTestConnectionButton', 'TaniumTokenHintText', 'TaniumRememberTokenCheckBox',
            'TaniumForgetTokenButton', 'TaniumSmartCardCheckBox', 'TaniumCertificatePanel', 'TaniumCertificateComboBox',
            'TaniumFindCertificatesButton', 'TaniumComputerNameTextBox', 'TaniumEndpointButton',
            'TaniumIncludePrimaryUserCheckBox', 'TaniumApplicationFilterTextBox',
            'TaniumInstalledApplicationsButton', 'TaniumGroupNameTextBox', 'TaniumGroupNameMatchComboBox',
            'TaniumGroupsButton', 'TaniumGroupMembershipButton', 'TaniumQuestionHintText',
            'TaniumQuestionTargetsTextBox', 'TaniumQuestionSensorComboBox', 'TaniumQuestionButton',
            'ResultViewTabControl', 'ResultDataGrid', 'OutputTextBox', 'HistoryDataGrid',
            'ExportButton', 'ClearButton', 'StatusText'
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

    Context 'GUI mode validation stays inside the test drive' {
        It 'validates GUI mode without opening a window' {
            Mock -ModuleName KNAT Get-KNATDataRoot { Join-Path $TestDrive 'operator-data-root' }
            $logPath = Join-Path $TestDrive 'gui.jsonl'
            $session = Start-KNAT -Mode Gui -NoGuiShow `
                -UserConfigurationPath (Join-Path $TestDrive 'knat.user.json') `
                -LastValidConfigurationPath (Join-Path $TestDrive 'knat.last-valid.json') `
                -LogPath $logPath -PassThru
            $session.SelectedMode | Should Be 'Gui'
            (@('Ready', 'Unavailable') -contains $session.ModeState) | Should Be $true
            [string]::IsNullOrWhiteSpace($session.ModeMessage) | Should Be $false
            (Test-Path -LiteralPath $logPath -PathType Leaf) | Should Be $true
            @($session.LogPaths | Where-Object { $_ -ne $logPath }).Count | Should Be 0
            Assert-MockCalled -ModuleName KNAT Get-KNATDataRoot -Times 0 -Exactly -Scope It
        }
    }

    It 'keeps GUI implementation helpers private and endpoint actions read-only' {
        foreach ($name in @(
            'Get-KNATGuiAvailability', 'Show-KNATMainWindow', 'Show-KNATMainWindowCore',
            'Resolve-KNATLocalGuiExportPath', 'Export-KNATGuiResult',
            'ConvertTo-KNATGuiResultCollection', 'ConvertFrom-KNATGuiDRAParameters', 'Get-KNATGuiResultNotice',
            'ConvertTo-KNATGuiDRAGroupMovePlanRow', 'Get-KNATGuiDRAGroupMoveConfirmationText',
            'Test-KNATGuiDRAGroupMoveConfirmation', 'ConvertFrom-KNATGuiTaniumInput',
            'Get-KNATGuiTaniumQuestionConfirmationText'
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
        # 0.23.0: Endpoint, Active Directory (Search AD, AD Tools, AD Reports), Tanium, Operations, DRA.
        # Health is a tile on the Endpoint page; Diagnostics is reached from the command bar.
        $text.Contains('Header="Endpoint"') | Should Be $true
        $text.Contains('Header="Active Directory"') | Should Be $true
        $text.Contains('Header="Search AD"') | Should Be $true
        $text.Contains('Header="AD Tools"') | Should Be $true
        $text.Contains('Header="AD Reports"') | Should Be $true
        $text.Contains('Header="Operations"') | Should Be $true
        $text.Contains('Header="Health"') | Should Be $false
        $text.Contains('Header="Directory Search"') | Should Be $false
        $text.Contains('x:Name="DiagnosticsWorkspaceTabItem" Visibility="Collapsed" Header="Diagnostics"') | Should Be $true
        $text.Contains('Header="DRA (Parked)"') | Should Be $true
        $text.Contains('Header="Tanium (Parked)"') | Should Be $true
        $text.Contains('Header="Table"') | Should Be $true
        $text.Contains('Header="JSON"') | Should Be $true
        $text.Contains('Header="Session History"') | Should Be $true
    }

    It 'keeps tab spacing inside the TabItem template so TabPanel does not clip the selected tab' {
        # TabPanel takes a TabItem's Margin off its arrange slot twice, so a TabItem margin clips
        # the right edge of the selected tab's highlight by that amount.
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $tabItemStyles = @($xaml.SelectNodes("//*[local-name()='Style'][@TargetType='TabItem']"))
        $tabItemStyles.Count | Should BeGreaterThan 0
        foreach ($style in $tabItemStyles) {
            @($style.SelectNodes("*[local-name()='Setter'][@Property='Margin']")).Count | Should Be 0
        }
        @($xaml.SelectNodes("//*[local-name()='TabItem'][@Margin]")).Count | Should Be 0
        $workspaceStyle = @($tabItemStyles | Where-Object { [string]::IsNullOrEmpty($_.GetAttribute('Key', 'http://schemas.microsoft.com/winfx/2006/xaml')) })
        $workspaceStyle.Count | Should Be 1
        $chip = @($workspaceStyle[0].SelectNodes(".//*[local-name()='Border'][@*[local-name()='Name']='Chip']"))
        $chip.Count | Should Be 1
        # The gap between tabs is the chip's padding, and the group separator is a column of the template.
        $chip[0].GetAttribute('Padding') | Should Be '11,0'
        $chip[0].HasAttribute('Margin') | Should Be $false
        @($workspaceStyle[0].SelectNodes(".//*[local-name()='Border'][@*[local-name()='Name']='Marker']")).Count | Should Be 1
        $focusSetter = @($workspaceStyle[0].SelectNodes("*[local-name()='Setter'][@Property='FocusVisualStyle']"))
        $focusSetter[0].GetAttribute('Value') | Should Be '{StaticResource FocusRingWorkspaceTab}'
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

    It 'shows a notice when a target result succeeded with collector warnings' {
        $state = & $script:GuiModule {
            $warned = [pscustomobject]@{
                Succeeded=$true; Status='SucceededWithWarnings'; Target='PC1'
                Data=[pscustomobject]@{ Applications=@([pscustomobject]@{ DisplayName='App One' }) }
            }
            $clean = [pscustomobject]@{
                Succeeded=$true; Status='Succeeded'; Target='PC1'
                Data=[pscustomobject]@{ Applications=@([pscustomobject]@{ DisplayName='App One' }) }
            }
            [pscustomobject]@{
                WarnedRows   = @(ConvertTo-KNATGuiResultCollection -InputObject @($warned))
                WarnedNotice = Get-KNATGuiResultNotice -InputObject @($warned)
                NoTarget     = Get-KNATGuiResultNotice -InputObject @([pscustomobject]@{ Succeeded=$true; Status='SucceededWithWarnings'; Data=$null })
                CleanNotice  = Get-KNATGuiResultNotice -InputObject @($clean)
                FailedNotice = Get-KNATGuiResultNotice -InputObject @([pscustomobject]@{ Succeeded=$false; Status='AccessDenied'; Target='PC1'; Data=$null })
                OperationRow = Get-KNATGuiResultNotice -InputObject @([pscustomobject]@{ Status='CompletedWithErrors' })
            }
        }
        $state.WarnedRows.Count | Should Be 1
        $state.WarnedRows[0].DisplayName | Should Be 'App One'
        $state.WarnedNotice | Should BeExactly 'The collector reported warnings for PC1; the results may be incomplete.'
        $state.NoTarget | Should BeExactly 'The collector reported warnings for the target; the results may be incomplete.'
        $state.CleanNotice | Should BeNullOrEmpty
        $state.FailedNotice | Should BeNullOrEmpty
        $state.OperationRow | Should BeNullOrEmpty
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

    It 'keeps GUI DRA parameter date text exactly as typed in every PowerShell host' {
        $state = & $script:GuiModule {
            $parsed = ConvertFrom-KNATGuiDRAParameters -Json '{"ExpiresAt":"2026-12-31T00:00:00+02:00","Utc":"2026-06-01T08:00:00Z","List":["2026-06-01T08:00:00+00:00","x"],"Title":"Engineer"}'
            [pscustomobject]@{
                ExpiresAt = $parsed['ExpiresAt']
                Utc       = $parsed['Utc']
                ListFirst = @($parsed['List'])[0]
                Title     = $parsed['Title']
            }
        }
        ($state.ExpiresAt -is [string]) | Should Be $true
        $state.ExpiresAt | Should BeExactly '2026-12-31T00:00:00+02:00'
        ($state.Utc -is [string]) | Should Be $true
        $state.Utc | Should BeExactly '2026-06-01T08:00:00Z'
        ($state.ListFirst -is [string]) | Should Be $true
        $state.ListFirst | Should BeExactly '2026-06-01T08:00:00+00:00'
        $state.Title | Should BeExactly 'Engineer'
    }

    It 'parks DRA in shipped configuration without startup discovery or installation prompts' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $text = $xaml.OuterXml
        # Load only the shipped defaults; an operator override must not decide this test.
        $configuration = Get-KNATConfiguration `
            -UserConfigurationPath (Join-Path $TestDrive 'none.json') `
            -LastValidConfigurationPath (Join-Path $TestDrive 'last.json') -DoNotUpdateLastValid
        $configuration.Source | Should Be 'ShippedDefault'
        $configuration.EffectiveConfiguration.DRA.enabled | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowInstallPrompt | Should Be $false
        $configuration.EffectiveConfiguration.DRA.allowGroupMove | Should Be $false
        $text.Contains('Header="DRA (Parked)"') | Should Be $true
        $text.Contains('IsEnabled="False"') | Should Be $true
        $coreSource = [IO.File]::ReadAllText((Join-Path $sourceRoot 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'))
        $coreSource.Contains('if ($draEnabled) {') | Should Be $true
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
        $csvRows[1].Values | Should Be '["C"]'
    }

    It 'exports nested CSV values as stable JSON and version values as text' {
        $csvPath = Join-Path $TestDrive 'gui-nested.csv'
        $records = @(
            [pscustomobject]@{ Name='Two'; Values=@('A','B'); Version=[version]'10.0.26100'; PowerShellVersion=$PSVersionTable.PSVersion; Objects=@([pscustomobject]@{ A=1 }) },
            [pscustomobject]@{ Name='One'; Values=@('C'); Version=$null; PowerShellVersion=$null; Objects=$null },
            [pscustomobject]@{ Name='None'; Values=@(); Version=$null; PowerShellVersion=$null; Objects=$null }
        )
        $artifact = & $script:GuiModule {
            param($InputRecords, $CsvPath)
            Export-KNATGuiResult -InputObject $InputRecords -Path $CsvPath -Format Csv
        } $records $csvPath
        $artifact.RecordCount | Should Be 3
        $csvRows = @(Import-Csv -LiteralPath $csvPath)
        $csvRows.Count | Should Be 3
        $csvRows[0].Values | Should BeExactly '["A","B"]'
        $csvRows[1].Values | Should BeExactly '["C"]'
        $csvRows[2].Values | Should BeExactly '[]'
        $csvRows[0].Version | Should BeExactly '10.0.26100'
        $csvRows[1].Version | Should BeExactly ''
        $csvRows[0].PowerShellVersion | Should BeExactly ([string]$PSVersionTable.PSVersion)
        $csvRows[0].Objects | Should BeExactly '[{"A":1}]'
    }

    It 'neutralizes spreadsheet formula text in CSV export and keeps numbers and JSON export values unchanged' {
        $csvPath = Join-Path $TestDrive 'gui-formula.csv'
        $jsonPath = Join-Path $TestDrive 'gui-formula.json'
        $formulaTexts = @(
            '=1+1', '+1+1', '-1+A1', '@SUM(1)', "`t=1", "`r=1", "`n=1",
            '=HYPERLINK("http://example.invalid/?x="&A2,"Details")'
        )
        $records = @(foreach ($text in $formulaTexts) {
            [pscustomobject]@{
                Name=$text; Placeholder='-'; NegativeText='-1'; SignedText='+1.5'; Plain='Contoso VPN'
                Total=-5; Ratio=-1.5; Enabled=$true; Letter=[char]'='; Nested=@($text)
            }
        })
        $null = & $script:GuiModule {
            param($InputRecords, $JsonPath, $CsvPath)
            Export-KNATGuiResult -InputObject $InputRecords -Path $CsvPath -Format Csv
            Export-KNATGuiResult -InputObject $InputRecords -Path $JsonPath -Format Json
        } $records $jsonPath $csvPath

        # Numbers and Booleans must be written exactly as ConvertTo-Csv writes the raw value.
        $csvParameters = @{}
        if ($PSVersionTable.PSVersion.Major -lt 6) {
            $csvParameters.NoTypeInformation = $true
        }
        $reference = @([pscustomobject]@{ Total=-5; Ratio=-1.5; Enabled=$true } | ConvertTo-Csv @csvParameters | ConvertFrom-Csv)[0]

        $csvRows = @(Import-Csv -LiteralPath $csvPath)
        $csvRows.Count | Should Be $formulaTexts.Count
        for ($index = 0; $index -lt $formulaTexts.Count; $index++) {
            $csvRows[$index].Name | Should BeExactly ("'" + $formulaTexts[$index])
            $csvRows[$index].Placeholder | Should BeExactly '-'
            $csvRows[$index].NegativeText | Should BeExactly '-1'
            $csvRows[$index].SignedText | Should BeExactly '+1.5'
            $csvRows[$index].Plain | Should BeExactly 'Contoso VPN'
            $csvRows[$index].Total | Should BeExactly $reference.Total
            $csvRows[$index].Ratio | Should BeExactly $reference.Ratio
            $csvRows[$index].Enabled | Should BeExactly $reference.Enabled
            $csvRows[$index].Letter | Should BeExactly "'="
            $csvRows[$index].Nested.StartsWith('[') | Should Be $true
        }
        $document = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($jsonPath))
        for ($index = 0; $index -lt $formulaTexts.Count; $index++) {
            $document.Records[$index].Name | Should BeExactly $formulaTexts[$index]
        }
    }

    It 'shows PowerShell version values as text in the Table view' {
        $row = & $script:GuiModule {
            param($VersionValue)
            @(ConvertTo-KNATGuiDisplayRow -InputObject @([pscustomobject]@{ PowerShellVersion=$VersionValue; Versions=@($VersionValue) }))[0]
        } $PSVersionTable.PSVersion
        [string]$row.PowerShellVersion | Should BeExactly ([string]$PSVersionTable.PSVersion)
        [string]$row.Versions | Should BeExactly ([string]$PSVersionTable.PSVersion)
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

    It 'resolves a PowerShell drive to its real folder before validating a GUI export path' {
        $usedLetters = @([IO.DriveInfo]::GetDrives() | ForEach-Object { $_.Name.Substring(0, 1).ToUpperInvariant() })
        $letter = $null
        foreach ($code in 90..68) {
            $candidate = [string][char]$code
            if ($usedLetters -notcontains $candidate -and $null -eq (Get-PSDrive -Name $candidate -ErrorAction SilentlyContinue)) {
                $letter = $candidate
                break
            }
        }
        ($null -ne $letter) | Should Be $true
        $null = New-PSDrive -Name $letter -PSProvider FileSystem -Root $TestDrive -Scope Global
        try {
            $artifact = & $script:GuiModule {
                param($OutputPath)
                Export-KNATGuiResult -InputObject @([pscustomobject]@{ Value = 1 }) -Path $OutputPath -Format Json
            } ('{0}:\gui-psdrive.json' -f $letter)
        }
        finally {
            Remove-PSDrive -Name $letter -Scope Global -Force -ErrorAction SilentlyContinue
        }
        $artifact.Path | Should Be (Join-Path $TestDrive 'gui-psdrive.json')
        (Test-Path -LiteralPath (Join-Path $TestDrive 'gui-psdrive.json') -PathType Leaf) | Should Be $true
    }

    # Pester 3.4 keeps a mock for the rest of its Describe or Context, so the drive-type mock
    # lives in its own Context.
    Context 'GUI export drives that cannot be validated as local' {
        It 'rejects a drive whose type is NoRootDirectory or Unknown' {
            Mock -ModuleName KNAT Get-KNATGuiDriveType { [IO.DriveType]$global:KNATGuiTestDriveType }
            try {
                foreach ($driveType in @('NoRootDirectory', 'Unknown')) {
                    $global:KNATGuiTestDriveType = $driveType
                    $exportPath = Join-Path $TestDrive ('drive-{0}.json' -f $driveType)
                    $message = ''
                    try {
                        $null = & $script:GuiModule {
                            param($OutputPath)
                            Export-KNATGuiResult -InputObject @([pscustomobject]@{ Value = 1 }) -Path $OutputPath -Format Json
                        } $exportPath
                    }
                    catch {
                        $message = $_.Exception.Message
                    }
                    $message | Should Match 'could not be validated as local'
                    (Test-Path -LiteralPath $exportPath) | Should Be $false
                }
            }
            finally {
                Remove-Variable -Name KNATGuiTestDriveType -Scope Global -ErrorAction SilentlyContinue
            }
            Assert-MockCalled -ModuleName KNAT Get-KNATGuiDriveType -Times 2 -Exactly -Scope It
        }
    }

    It 'exports dates to JSON as ISO 8601 text in every PowerShell host' {
        $jsonPath = Join-Path $TestDrive 'gui-dates.json'
        $localTime = New-Object DateTime -ArgumentList 2026, 3, 1, 8, 30, 15, ([DateTimeKind]::Local)
        $offsetTime = New-Object DateTimeOffset -ArgumentList 2026, 7, 4, 9, 0, 0, ([timespan]::FromHours(2))
        $records = @([pscustomobject]@{
            Name = 'One'; When = $localTime; At = $offsetTime; Nested = [pscustomobject]@{ Seen = $offsetTime }
            List = @($localTime); Map = @{ Key = $offsetTime }; Count = 3; Values = @('A')
        })
        $artifact = & $script:GuiModule {
            param($InputRecords, $JsonPath)
            Export-KNATGuiResult -InputObject $InputRecords -Path $JsonPath -Format Json
        } $records $jsonPath
        $artifact.RecordCount | Should Be 1
        $text = [IO.File]::ReadAllText($jsonPath)
        $expectedLocal = [regex]::Escape($localTime.ToString('o', [Globalization.CultureInfo]::InvariantCulture))
        $expectedOffset = [regex]::Escape('2026-07-04T09:00:00.0000000+02:00')
        $text.Contains('Date(') | Should Be $false
        $text | Should Match ('"When":\s+"{0}"' -f $expectedLocal)
        $text | Should Match ('"At":\s+"{0}"' -f $expectedOffset)
        $text | Should Match ('"Seen":\s+"{0}"' -f $expectedOffset)
        $text | Should Match ('"List":\s+\[\s+"{0}"\s+\]' -f $expectedLocal)
        $text | Should Match ('"Key":\s+"{0}"' -f $expectedOffset)
        $text | Should Match '"GeneratedAt":\s+"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{7}[+-]\d{2}:\d{2}"'
        $text | Should Match '"Count":\s+3'
        $text | Should Match '"Values":\s+\[\s+"A"\s+\]'
        $text | Should Match '"Records":\s+\['
    }

    It 'opens a DRA gate in the window only for the Boolean true' {
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($corePath, [ref]$tokens, [ref]$parseErrors)
        @($parseErrors).Count | Should Be 0
        $gateParts = New-Object System.Collections.Generic.List[string]
        foreach ($gateName in @('$draEnabled', '$draGroupMoveEnabled', '$draInstallPromptAllowed')) {
            $found = @($ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq $gateName
            }, $true))
            $found.Count | Should Be 1
            $gateParts.Add($found[0].Extent.Text)
        }
        $gateText = $gateParts -join [Environment]::NewLine
        $evaluate = {
            param([string]$GateText, [hashtable]$Dra)
            Set-StrictMode -Version Latest
            $effectiveConfiguration = @{ DRA = $Dra }
            . ([scriptblock]::Create($GateText))
            '{0},{1},{2}' -f $draEnabled, $draGroupMoveEnabled, $draInstallPromptAllowed
        }
        (& $evaluate $gateText @{ enabled = $true; allowGroupMove = $true; allowInstallPrompt = $true }) | Should BeExactly 'True,True,True'
        (& $evaluate $gateText @{ enabled = 'false'; allowGroupMove = 'false'; allowInstallPrompt = 'false' }) | Should BeExactly 'False,False,False'
        (& $evaluate $gateText @{ enabled = 'true'; allowGroupMove = $true; allowInstallPrompt = $true }) | Should BeExactly 'False,False,False'
        (& $evaluate $gateText @{ enabled = $true; allowGroupMove = 'false'; allowInstallPrompt = 1 }) | Should BeExactly 'True,False,False'
        (& $evaluate $gateText @{ enabled = $false; allowGroupMove = $true; allowInstallPrompt = $true }) | Should BeExactly 'False,False,False'
        $coreSource = [IO.File]::ReadAllText($corePath)
        $coreSource.Contains('[bool]$effectiveConfiguration.DRA.') | Should Be $false
    }

    It 'does not repeat entered DRA parameter text in a JSON error' {
        $message = & $script:GuiModule {
            try {
                $null = ConvertFrom-KNATGuiDRAParameters -Json '{"Server":"SRV-SECRET-0042", broken'
                ''
            }
            catch {
                $_.Exception.Message
            }
        }
        $message | Should Match '^DRA parameters must be valid JSON\.'
        $message.Contains('SRV-SECRET-0042') | Should Be $false
    }

    It 'shows health collection warnings as a notice' {
        $notice = & $script:GuiModule {
            Get-KNATGuiResultNotice -InputObject @(
                [pscustomobject]@{ Target = 'PC01'; Status = 'Succeeded'; Data = [pscustomobject]@{ CollectionWarnings = @('The disk query timed out.', ' ') } },
                [pscustomobject]@{ Target = 'PC02'; Status = 'Succeeded'; Data = [pscustomobject]@{ Name = 'No warnings here' } }
            )
        }
        $notice | Should BeExactly 'The disk query timed out.'
    }

    It 'shows configuration warnings once at startup without blocking the window' {
        $userPath = Join-Path $TestDrive 'notice-user.json'
        [IO.File]::WriteAllText($userPath, '{ "DRA": ')
        $configuration = Get-KNATConfiguration -UserConfigurationPath $userPath `
            -LastValidConfigurationPath (Join-Path $TestDrive 'notice-last.json') -DoNotUpdateLastValid
        $notices = & $script:GuiModule {
            param($LoadedConfiguration)
            [pscustomobject]@{
                Loaded       = Get-KNATGuiConfigurationNotice -Configuration $LoadedConfiguration
                None         = Get-KNATGuiConfigurationNotice -Configuration ([pscustomobject]@{ Source = 'ShippedDefault'; IsFallback = $false; Warnings = @() })
                Bare         = Get-KNATGuiConfigurationNotice -Configuration @{ DRA = @{ enabled = $false } }
                BareObject   = Get-KNATGuiConfigurationNotice -Configuration ([pscustomobject]@{ DRA = [pscustomobject]@{ enabled = $false } })
                FallbackOnly = Get-KNATGuiConfigurationNotice -Configuration ([pscustomobject]@{ IsFallback = $true; Warnings = @() })
                Several      = Get-KNATGuiConfigurationNotice -Configuration ([pscustomobject]@{ IsFallback = $false; Warnings = @(' First. ', '', 'Second.', 'First.') })
            }
        } $configuration
        $notices.Loaded | Should Match '^User configuration was not applied\.'
        ($null -eq $notices.None) | Should Be $true
        ($null -eq $notices.Bare) | Should Be $true
        ($null -eq $notices.BareObject) | Should Be $true
        $notices.FallbackOnly | Should Match 'fallback configuration'
        $notices.Several | Should BeExactly 'First. Second.'

        $coreSource = [IO.File]::ReadAllText($corePath)
        $coreSource.Contains('Get-KNATGuiConfigurationNotice -Configuration $Configuration') | Should Be $true
        $coreSource.Contains("& `$addHistory -Action 'Configuration' -Status 'Warning'") | Should Be $true
        $coreSource.Contains("-Tone Warn -Lead 'Configuration'") | Should Be $true
    }
}
