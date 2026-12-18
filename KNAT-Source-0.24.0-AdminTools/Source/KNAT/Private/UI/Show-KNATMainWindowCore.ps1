function Show-KNATMainWindowCore {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][string]$XamlPath,
        [Parameter(Mandatory)][string]$VersionText,
        [Parameter(Mandatory)][string]$IdentityText,
        [Parameter(Mandatory)][object]$Configuration
    )

    Add-Type -AssemblyName PresentationFramework -ErrorAction Stop
    Add-Type -AssemblyName PresentationCore -ErrorAction Stop
    Add-Type -AssemblyName WindowsBase -ErrorAction Stop

    [xml]$xaml = [IO.File]::ReadAllText($XamlPath)
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    try {
        $window = [Windows.Markup.XamlReader]::Load($reader)
        # Without graphics acceleration (render tier below 2) or in a Remote Desktop session,
        # Windows draws blur and drop shadows on the CPU, and every repaint near them redraws
        # them. Those effects are removed then; colours and layout stay the same.
        # KNAT_VISUAL_EFFECTS=Full or Reduced overrides the choice.
        $renderTier = [Windows.Media.RenderCapability]::Tier -shr 16
        $effectsMode = [string]$env:KNAT_VISUAL_EFFECTS
        $reduceEffects = if ($effectsMode -eq 'Full') { $false }
        elseif ($effectsMode -eq 'Reduced') { $true }
        else { ($renderTier -lt 2) -or [Windows.SystemParameters]::IsRemoteSession }
        if ($reduceEffects) {
            foreach ($effectKey in @('PanelShadowEffect', 'DeepShadowEffect', 'PrimaryGlowEffect')) {
                if ($window.Resources.Contains($effectKey)) { $window.Resources[$effectKey] = $null }
            }
            $window.Resources['PrimaryGlowBrush'] = [Windows.Media.Brushes]::Transparent
        }
    }
    finally {
        $reader.Close()
    }
    if ($null -eq $window) {
        throw 'The KNAT main window could not be created from XAML.'
    }

    $requiredControls = @(
        'SessionText', 'WorkspaceTabControl', 'TargetTextBox', 'SummaryButton',
        'EndpointConnectButton', 'EndpointElevateButton', 'EndpointBackButton', 'EndpointQuickFixTileButton',
        'EndpointQuickDnsButton', 'EndpointQuickGroupPolicyButton', 'EndpointQuickPrintClearButton',
        'EndpointQuickSpoolerButton', 'EndpointQuickMachinePolicyButton', 'EndpointQuickTaniumButton',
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
        'OperationsWorkspaceTabItem', 'OperationsStatusText', 'OperationsRootTextBox',
        'OperationsTailTextBox', 'OperationsFunctionTextBox', 'OperationsStatusComboBox',
        'OperationsRefreshButton', 'OperationsDataGrid', 'OperationsOperationIdTextBox',
        'OperationsDetailButton', 'OperationsProgressButton', 'OperationsProgressHistoryButton',
        'OperationsResultsButton',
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
        'ResultDetailPanel', 'ResultDetailList', 'ResultDetailTitleText', 'ResultTableRow', 'ResultDetailRow',
        'ExportButton', 'ClearButton', 'StatusText',
        'ResultSplitter', 'ResultSummaryText', 'ActionProgressBar', 'CancelActionButton'
    )
    $controls = @{}
    foreach ($controlName in $requiredControls) {
        $control = $window.FindName($controlName)
        if ($null -eq $control) {
            throw "The KNAT main-window control '$controlName' was not found."
        }
        $controls[$controlName] = $control
    }
    # UI-only elements (title bar, command bar, gauges, the endpoint page's views and overview
    # line, overlays, copy menu, toast), kept apart from the required controls above.
    $uiControlNames = @(
        'TitleMinimizeButton', 'TitleMaximizeButton', 'TitleCloseButton', 'CommandBar', 'TargetRecentButton',
        'GaugeItemsControl', 'EndpointWorkspaceTabItem', 'DirectoryWorkspaceTabItem', 'DiagnosticsWorkspaceTabItem',
        'DirectoryViewTabControl', 'EndpointStateDot', 'EndpointStateText', 'EndpointUserText', 'EndpointSystemText',
        'EndpointAdminNotice', 'EndpointAdminNoticeText', 'EndpointViewHeader', 'EndpointViewTitleText',
        'EndpointHomeView', 'EndpointQuickFixView', 'EndpointPowerView', 'EndpointPolicyView', 'EndpointSoftwareView', 'EndpointInventoryView',
        'EndpointHealthView', 'EndpointServiceView', 'EndpointProcessView', 'EndpointToolsView',
        'ResultEmptyTitleText', 'ResultEmptyDetailText', 'ResultEmptyTips', 'ResultCopyValueMenuItem',
        'ResultCopyRowMenuItem', 'ResultCopyRowsMenuItem', 'ResultOpenEndpointMenuItem', 'ResultExportMenuItem', 'ToastHost', 'ToastText', 'ToastValueText',
        'CommandPaletteOverlay', 'CommandPaletteScrim', 'CommandPaletteTextBox', 'CommandPaletteListBox', 'CommandPaletteEmptyText',
        'ShortcutSheetOverlay', 'ShortcutSheetScrim', 'ShortcutSheetCloseButton', 'ShortcutTabTitleText',
        'ShortcutEverywhereItemsControl', 'ShortcutTabItemsControl', 'ShortcutResultsItemsControl'
    )
    $ui = @{}
    foreach ($controlName in $uiControlNames) {
        $control = $window.FindName($controlName)
        if ($null -eq $control) {
            throw "The KNAT main-window control '$controlName' was not found."
        }
        $ui[$controlName] = $control
    }

    # Fit the window to the monitor work area. A 1920x1080 display at 150 percent scaling
    # offers about 1280x690 device-independent pixels, less than the 1240x860 default.
    $workArea = [Windows.SystemParameters]::WorkArea
    $window.MinWidth = [Math]::Min(800, [Math]::Floor($workArea.Width))
    $window.MinHeight = [Math]::Min(560, [Math]::Floor($workArea.Height))
    $window.Width = [Math]::Max($window.MinWidth, [Math]::Min(1240, [Math]::Floor($workArea.Width) - 24))
    $window.Height = [Math]::Max($window.MinHeight, [Math]::Min(860, [Math]::Floor($workArea.Height) - 24))
    if ([Windows.SystemParameters]::HighContrast) {
        # Keep system colors in high-contrast themes: the accent button style is replaced
        # with the plain button style.
        $window.Resources['PrimaryButton'] = $window.Resources[[Windows.Controls.Button]]
        # Every theme brush takes a system color, read once at launch. Glows, halos, shadows,
        # the scrim and zebra rows turn off; the focus ring is 2 px and the window gets an edge.
        $highContrastBrushes = [ordered]@{
            WindowBrush        = @('Canvas', 'Base', 'Raised', 'Overlay', 'Hover', 'Pressed', 'OkBack', 'WarnBack', 'BadBack', 'ChipOn',
                                   'Tile', 'TileIconBack')
            WindowTextBrush    = @('Text', 'Muted', 'Ok', 'Warn', 'Bad', 'Stroke', 'Line', 'PanelEdge', 'ButtonEdge', 'GhostEdge',
                                   'Hairline', 'TrackEdge', 'TableEdge', 'PillLine', 'NoticeLine', 'ChipLine', 'WindowEdge',
                                   'ChipBoxOn', 'Logo', 'Caret', 'TabBusy', 'TabBusyOn', 'TabOnText', 'TabOnIcon',
                                   'Series1', 'Series2', 'Series3', 'Series4')
            GrayTextBrush      = @('Faint', 'GaugeTrack')
            HighlightBrush     = @('Accent', 'AccentLight', 'AccentRose', 'AccentGradient', 'Selection', 'ItemHover', 'TabOn',
                                   'SegmentOn', 'CaptionCloseHover')
            HighlightTextBrush = @('OnAccent', 'SelectionText', 'ItemHoverText', 'ItemHoverMuted',
                                   'SegmentOnText', 'CaptionCloseHoverText')
            HotTrackBrush      = @('Focus', 'ButtonHoverEdge')
        }
        foreach ($systemBrushName in $highContrastBrushes.Keys) {
            $systemBrush = [Windows.SystemColors]::$systemBrushName
            foreach ($themeKey in $highContrastBrushes[$systemBrushName]) {
                $window.Resources["$($themeKey)Brush"] = $systemBrush
            }
        }
        foreach ($themeKey in @('FocusHalo', 'BadHalo', 'Scrim', 'GlowWarm', 'GlowRose', 'GlowViolet', 'Contour', 'IconFill',
                                'TabOnEdge', 'SegmentOnEdge', 'RowLine',
                                'AltRow', 'KeycapEdge', 'TabBusyHalo', 'PrimaryGlow', 'PrimaryHoverSheen', 'PrimaryPressedSheen',
                                'SheetShadow')) {
            $window.Resources["$($themeKey)Brush"] = [Windows.Media.Brushes]::Transparent
        }
        # ::new() stores a plain Thickness; a New-Object value reaches the dictionary wrapped,
        # and every DynamicResource that reads it then fails.
        $window.Resources['FocusRingThickness'] = [Windows.Thickness]::new(2)
        $window.Resources['WindowEdgeThickness'] = [Windows.Thickness]::new(1)
        $window.Resources['PanelShadowEffect'] = $null
        $window.Resources['DeepShadowEffect'] = $null
    }
    # Overlays and toasts fade only while Windows animation effects are on (read at launch).
    $animate = [bool][Windows.SystemParameters]::ClientAreaAnimation

    $controls.SessionText.Text = "$VersionText | $IdentityText"
    $effectiveConfiguration = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) {
        $Configuration.EffectiveConfiguration
    }
    else {
        $Configuration
    }
    foreach ($requestType in @($effectiveConfiguration.DRA.requestTypes)) {
        $requestTypeText = [string]$requestType
        if (-not [string]::IsNullOrWhiteSpace($requestTypeText)) {
            $null = $controls.DRARequestTypeComboBox.Items.Add($requestTypeText)
        }
    }
    if ($controls.DRARequestTypeComboBox.Items.Count -gt 0) {
        $controls.DRARequestTypeComboBox.SelectedIndex = 0
    }
    # A DRA gate is open only when it is the Boolean true, as in the DRA commands; text such
    # as 'false' or any other value keeps it closed.
    $draEnabled = ($effectiveConfiguration.DRA.enabled -is [bool] -and $effectiveConfiguration.DRA.enabled)
    $draGroupMoveEnabled = ($draEnabled -and $effectiveConfiguration.DRA.allowGroupMove -is [bool] -and $effectiveConfiguration.DRA.allowGroupMove)
    $draInstallPromptAllowed = ($draEnabled -and $effectiveConfiguration.DRA.allowInstallPrompt -is [bool] -and $effectiveConfiguration.DRA.allowInstallPrompt)
    $controls.DRAWorkspaceTabItem.IsEnabled = $draEnabled
    $controls.DRAWorkspaceTabItem.Header = if ($draEnabled) { 'DRA' } else { 'DRA (Parked)' }
    if ($draEnabled) {
        # The pause icon marks the parked tab only.
        $controls.DRAWorkspaceTabItem.Tag = $window.Resources['IconLock']
    }
    # Tanium Gateway gates, read once at startup like the DRA gates and with the same rule: only
    # the Boolean true opens a gate. Get-KNATTaniumApiSettings reads the configuration through
    # dictionary indexers, so a missing Tanium.api section closes the gate instead of failing
    # under strict mode. The API gate needs Tanium.enabled and Tanium.api.enabled; live
    # questions and token persistence each need the API gate and their own key.
    $taniumSettings = Get-KNATTaniumApiSettings -Configuration $effectiveConfiguration
    $taniumApiEnabled = ($taniumSettings.GateOpen -is [bool] -and $taniumSettings.GateOpen)
    $taniumLiveQuestionsEnabled = ($taniumApiEnabled -and $taniumSettings.LiveQuestionsAllowed -is [bool] -and $taniumSettings.LiveQuestionsAllowed)
    $taniumTokenPersistenceEnabled = ($taniumApiEnabled -and $taniumSettings.TokenPersistenceAllowed -is [bool] -and $taniumSettings.TokenPersistenceAllowed)
    # Read each time it is needed: the CAC/PIV switch on the Tanium tab changes the mode while
    # the window is open. The certificate picker is shown only in SmartCard mode without a
    # pinned thumbprint; with a pin, the commands always present the pinned certificate.
    $testTaniumSmartCard = { ($taniumApiEnabled -and [string]$taniumSettings.ClientCertificateMode -eq 'SmartCard') }
    $showTaniumCertificatePicker = {
        $smartCardOn = [bool](& $testTaniumSmartCard)
        $pickerShown = ($smartCardOn -and [string]::IsNullOrEmpty([string]$taniumSettings.ClientCertificateThumbprint))
        $controls.TaniumCertificatePanel.Visibility = if ($pickerShown) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        $controls.TaniumSmartCardCheckBox.IsChecked = $smartCardOn
    }
    $controls.TaniumWorkspaceTabItem.IsEnabled = $taniumApiEnabled
    $controls.TaniumWorkspaceTabItem.Header = if ($taniumApiEnabled) { 'Tanium' } else { 'Tanium (Parked)' }
    if ($taniumApiEnabled) {
        # The pause icon marks the parked tab only.
        $controls.TaniumWorkspaceTabItem.Tag = $window.Resources['IconNodes']
        $controls.TaniumServerTextBox.Text = [string]$taniumSettings.ServerUrl
        $controls.TaniumRememberTokenCheckBox.Visibility = if ($taniumTokenPersistenceEnabled) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        & $showTaniumCertificatePicker
    }
    # The live-question controls depend only on the live-question gate. The sensor list is the
    # configured allow-list and nothing else.
    if ($taniumLiveQuestionsEnabled) {
        foreach ($taniumSensorName in @($taniumSettings.SensorAllowList)) {
            $null = $controls.TaniumQuestionSensorComboBox.Items.Add([string]$taniumSensorName)
        }
        if ($controls.TaniumQuestionSensorComboBox.Items.Count -gt 0) {
            $controls.TaniumQuestionSensorComboBox.SelectedIndex = 0
        }
    }
    $controls.TaniumQuestionTargetsTextBox.IsEnabled = $taniumLiveQuestionsEnabled
    $controls.TaniumQuestionSensorComboBox.IsEnabled = $taniumLiveQuestionsEnabled
    $controls.TaniumQuestionHintText.Text = if (-not $taniumLiveQuestionsEnabled) {
        'Disabled by configuration (Tanium.api.allowLiveQuestions).'
    }
    elseif ($controls.TaniumQuestionSensorComboBox.Items.Count -eq 0) {
        'No sensor is allowed. Add sensor names to Tanium.api.liveQuestion.sensorAllowList to ask live questions.'
    }
    else {
        'Endpoints run the selected sensor. At most {0} computers. A question cannot be cancelled once issued.' -f $taniumSettings.LiveQuestionMaximumTargets
    }
    $controls.DRACreateButton.IsEnabled = ($draEnabled -and $controls.DRARequestTypeComboBox.Items.Count -gt 0)
    $controls.DRAGroupMoveBrowseButton.IsEnabled = $draEnabled
    $controls.DRAGroupMoveImportButton.IsEnabled = $draEnabled
    $controls.SupportBundlePathTextBox.Text = Join-Path -Path (Join-Path -Path (Get-KNATDataRoot) -ChildPath 'Support') -ChildPath ('KNAT-Support-{0}.zip' -f [datetime]::Now.ToString('yyyyMMdd-HHmmss'))
    $controls.DRAQueryDomainTextBox.Text = [string]$effectiveConfiguration.DRA.defaultDomain
    $controls.DRARestServerTextBox.Text = [string]$effectiveConfiguration.DRA.restServer
    $controls.DRAQueryTimeoutTextBox.Text = [string]$effectiveConfiguration.DRA.timeoutSeconds

    # Actions run in a background worker runspace that imports this same module manifest.
    $moduleManifestPath = Join-Path -Path $script:KNATModuleRoot -ChildPath 'KNAT.psd1'
    $separator = ' {0} ' -f [char]0x00B7

    $state = @{
        ActionCount = 0
        ExportCount = 0
        LastAction  = $null
        LastResults       = @()
        LastHealthResults = @()
        DRAProvider       = $null
        DRAPromptShown    = $false
        DRAGroupMovePlan  = $null
        DRAGroupMovePlanPathText = $null
        DRAGroupMoveImportedPlan = $null
        DRAGroupMoveExecuted = $false
        DRAGroupMoveInputsDirty = $false
        DRAGroupMoveInputGeneration = 0
        DRAGroupMoveOperationId = $null
        TaniumSavedTokenState = 'None'
        TaniumProviderState = $null
        TaniumPendingWait = $null
        ChainedAction     = $null
        EndpointTaniumTarget = $null
        EndpointOverview  = $null
        EndpointView      = 'Home'
        EndpointPendingRequest = $null
        AdminAvailable    = $false
        ElevationRecommended = $false
        ElevationPromptShown = $false
        LastDisplayRows   = @()
        ResultKeyColumns  = $null
        ResultDetailGroups = @()
        ResultDetailColumnCount = 0
        LastStatusColumn  = $null
        OperationRows     = @()
        History           = (New-Object 'System.Collections.Generic.List[object]')
        Worker            = $null
        ActionRunning     = $false
        ActionName        = $null
        ActionCancellable = $false
        ActionStartedAt   = $null
        ActionOnComplete  = $null
        ActionContext     = $null
        ActionLastSecond  = -1
        CancelRequested   = $false
        InvalidControl    = $null
        InvalidMarks      = @{}
        RecentTargets     = (New-Object 'System.Collections.Generic.List[object]')
        RecentMenuTarget  = $null
        StorageMap        = $null
        StorageMapWindow  = $null
        BusyTab           = $null
        OpenOverlay       = $null
        OverlayReturnFocus = $null
        FocusAfter        = $null
        PaletteItems      = @()
        ContextCell       = $null
    }

    # Starts a TextBlock with its lead (an action name) in semibold Text color, when the text
    # begins with it. TextBlock.Text still returns the whole text.
    $setLeadText = {
        param([Parameter(Mandatory)][object]$TextBlock, [AllowEmptyString()][string]$Text, [AllowNull()][string]$Lead)
        if ([string]::IsNullOrEmpty($Lead) -or -not $Text.StartsWith($Lead, [StringComparison]::Ordinal)) { return }
        $leadRun = New-Object Windows.Documents.Run $Lead
        $leadRun.FontWeight = [Windows.FontWeights]::SemiBold
        $leadRun.SetResourceReference([Windows.Documents.TextElement]::ForegroundProperty, 'TextBrush')
        $TextBlock.Inlines.Clear()
        $TextBlock.Inlines.Add($leadRun)
        $TextBlock.Inlines.Add((New-Object Windows.Documents.Run $Text.Substring($Lead.Length)))
    }
    # Asks screen readers to read a live region (LiveSetting in the XAML) again. Best effort.
    $announce = {
        param([Parameter(Mandatory)][object]$Element)
        try {
            if ([Windows.Automation.Peers.AutomationPeer]::ListenerExists([Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged)) {
                $peer = [Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($Element)
                if ($null -ne $peer) { $peer.RaiseAutomationEvent([Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged) }
            }
        }
        catch {
            # An announcement that cannot be raised is skipped; the text is still shown.
            $null = $_
        }
    }
    # -Tone colors the dot beside the status (Ok, Warn, Bad; empty is neutral) and announces
    # the outcome; -Lead is the action name the message starts with, shown in semibold.
    $writeStatus = {
        param([Parameter(Mandatory)][string]$Message, [string]$Tone = '', [AllowNull()][string]$Lead)
        $controls.StatusText.Text = $Message
        $controls.StatusText.Tag = $Tone
        & $setLeadText $controls.StatusText $Message $Lead
        if (-not [string]::IsNullOrEmpty($Tone)) { & $announce $controls.StatusText }
    }
    $formatDuration = {
        param([double]$Milliseconds)
        if ($Milliseconds -lt 1000) { return ('{0:0} ms' -f $Milliseconds) }
        if ($Milliseconds -lt 60000) { return ('{0:0.0} s' -f ($Milliseconds / 1000)) }
        return ([timespan]::FromMilliseconds($Milliseconds)).ToString('hh\:mm\:ss')
    }
    # A group-move plan belongs to the path text it was imported from. It can be validated,
    # previewed or executed only while the path box still shows that text, so a changed path
    # always needs a new import.
    $draPlanMatchesPath = {
        ($null -ne $state.DRAGroupMovePlan) -and ($null -ne $state.DRAGroupMoveImportedPlan) -and
        ($null -ne $state.DRAGroupMovePlanPathText) -and
        (([string]$controls.DRAGroupMovePathTextBox.Text).Trim() -ceq [string]$state.DRAGroupMovePlanPathText)
    }
    # Preview and execution need the online-validated plan of the file shown, unchanged inputs,
    # and a ticket and reason on every move that would be submitted.
    $draPlanReadyForExecution = {
        if (-not (& $draPlanMatchesPath) -or $state.DRAGroupMoveInputsDirty) { return $false }
        $plan = $state.DRAGroupMovePlan
        if ([string]$plan.ValidationMode -ne 'Online' -or -not [bool]$plan.ReadyForExecution) { return $false }
        foreach ($item in @($plan.Items)) {
            if ([bool]$item.EligibleForExecution -and
                ([string]::IsNullOrWhiteSpace([string]$item.Ticket) -or [string]::IsNullOrWhiteSpace([string]$item.Reason))) {
                return $false
            }
        }
        return $true
    }
    $refreshDraGroupMoveControls = {
        $idle = -not $state.ActionRunning
        $hasPlan = [bool](& $draPlanMatchesPath)
        $onlineReady = [bool](& $draPlanReadyForExecution)
        $controls.DRAGroupMoveBrowseButton.IsEnabled = ($idle -and $draEnabled)
        $controls.DRAGroupMoveImportButton.IsEnabled = ($idle -and $draEnabled)
        $controls.DRAGroupMoveOfflineValidateButton.IsEnabled = ($idle -and $draEnabled -and $hasPlan -and -not $state.DRAGroupMoveExecuted)
        $controls.DRAGroupMoveOnlineValidateButton.IsEnabled = ($idle -and $draEnabled -and $hasPlan -and -not $state.DRAGroupMoveExecuted)
        $controls.DRAGroupMoveWhatIfButton.IsEnabled = ($idle -and $draGroupMoveEnabled -and $onlineReady -and -not $state.DRAGroupMoveExecuted)
        $controls.DRAGroupMoveExecuteButton.IsEnabled = ($idle -and $draGroupMoveEnabled -and $onlineReady -and -not $state.DRAGroupMoveExecuted)
        $controls.DRAGroupMoveRefreshOperationButton.IsEnabled = ($idle -and $null -ne $state.DRAGroupMoveOperationId)
    }
    $refreshOperationControls = {
        $operationIdText = [string]$controls.OperationsOperationIdTextBox.Text
        $parsedOperationId = [guid]::Empty
        $hasOperationId = (
            -not [string]::IsNullOrWhiteSpace($operationIdText) -and
            [guid]::TryParse($operationIdText.Trim(), [ref]$parsedOperationId) -and
            $parsedOperationId -ne [guid]::Empty
        )
        $controls.OperationsDetailButton.IsEnabled = ($hasOperationId -and -not $state.ActionRunning)
        $controls.OperationsProgressButton.IsEnabled = ($hasOperationId -and -not $state.ActionRunning)
        $controls.OperationsProgressHistoryButton.IsEnabled = ($hasOperationId -and -not $state.ActionRunning)
        $controls.OperationsResultsButton.IsEnabled = ($hasOperationId -and -not $state.ActionRunning)
    }
    $refreshHistory = {
        $controls.HistoryDataGrid.ItemsSource = $null
        $controls.HistoryDataGrid.ItemsSource = @($state.History.ToArray())
    }
    $addHistory = {
        param(
            [Parameter(Mandatory)][string]$Action,
            [Parameter(Mandatory)][string]$Status,
            [int]$RecordCount = 0,
            [string]$Message,
            [string]$Duration
        )
        $entry = [pscustomobject]@{
            CompletedAt = [datetimeoffset]::Now
            Action      = $Action
            Status      = $Status
            RecordCount = $RecordCount
            Duration    = $Duration
            Message     = $Message
        }
        $state.History.Add($entry)
        & $refreshHistory
    }
    $setResults = {
        param(
            [AllowEmptyCollection()][object[]]$Value,
            [AllowNull()][object[]]$DisplayRows,
            [AllowNull()][string]$JsonText,
            [AllowNull()][string]$Summary,
            [AllowNull()][string]$Lead
        )
        $results = @($Value | Where-Object { $null -ne $_ })
        $state.LastResults = $results
        if ($null -eq $DisplayRows) {
            $DisplayRows = @(ConvertTo-KNATGuiDisplayRow -InputObject $results)
        }
        # Rows that share a status column are grouped by it (a tree with one header per status).
        $state.LastDisplayRows = @($DisplayRows | Where-Object { $null -ne $_ })
        $state.LastStatusColumn = & $getStatusColumn $state.LastDisplayRows
        & $bindResultRows
        & $updateGauges
        if ([string]::IsNullOrEmpty($JsonText)) {
            # -InputObject keeps one result a JSON array; piping would unroll it.
            $JsonText = if ($results.Count -eq 0) { '[]' } else { [string](ConvertTo-Json -InputObject @($results) -Depth 12) }
        }
        $controls.OutputTextBox.Text = $JsonText
        $controls.OutputTextBox.ScrollToHome()
        $controls.ExportButton.IsEnabled = ($results.Count -gt 0)
        $controls.ResultViewTabControl.SelectedIndex = 0
        $controls.ResultSummaryText.Text = if ([string]::IsNullOrWhiteSpace($Summary)) {
            if ($results.Count -eq 0) { 'No results.' } else { '{0} row(s)' -f $results.Count }
        }
        else {
            $Summary
        }
        $controls.ResultSummaryText.ToolTip = $controls.ResultSummaryText.Text
        & $setLeadText $controls.ResultSummaryText $controls.ResultSummaryText.Text $Lead
        if ($controls.ResultDataGrid.Items.Count -eq 0) {
            # The empty table says the run found nothing (Clear restores the first-launch hint).
            $ui.ResultEmptyTitleText.Text = 'No rows to show'
            $ui.ResultEmptyDetailText.Text = $controls.ResultSummaryText.Text
            $ui.ResultEmptyTips.Visibility = [Windows.Visibility]::Collapsed
        }
    }
    # 0.24.0 results layout (property sheet). The fields of one row are grouped into cards and
    # the cards are laid out in columns. One row: only the cards, at full height. Several rows:
    # the key columns (or every column with "All columns"), and under the table the cards of the
    # selected row, unless "Details" is cleared.
    $layoutResultDetails = {
        # About 300 px for each column; a narrow pane keeps one column.
        $width = [double]$controls.ResultDetailPanel.ActualWidth
        $columnCount = if ($width -le 0) { 3 } else { [int][Math]::Max(1, [Math]::Min(6, [Math]::Floor($width / 300))) }
        $groups = @($state.ResultDetailGroups)
        $state.ResultDetailColumnCount = $columnCount
        if ($groups.Count -eq 0) {
            $controls.ResultDetailList.ItemsSource = $null
            return
        }
        $controls.ResultDetailList.ItemsSource = @(Split-KNATGuiDetailGroup -Group $groups -ColumnCount $columnCount)
    }
    $showResultDetails = {
        param([AllowNull()][object]$Row)
        if ($null -eq $Row -or $null -eq $Row.PSObject -or $Row -isnot [pscustomobject]) {
            $state.ResultDetailGroups = @()
            $controls.ResultDetailList.ItemsSource = $null
            $controls.ResultDetailTitleText.Text = 'Details'
            return
        }
        $state.ResultDetailGroups = @(Get-KNATGuiDetailGroup -Row $Row)
        & $layoutResultDetails
        $title = 'Details'
        foreach ($titleName in @('DisplayName', 'Name', 'ComputerName', 'Title', 'UserName', 'Action')) {
            $titleProperty = $Row.PSObject.Properties[$titleName]
            if ($null -ne $titleProperty -and -not [string]::IsNullOrWhiteSpace([string]$titleProperty.Value)) { $title = [string]$titleProperty.Value; break }
        }
        $controls.ResultDetailTitleText.Text = $title
    }
    # Under a table the cards take at most 40% of the height of the results area.
    $sizeResultDetails = {
        if ($controls.ResultDataGrid.Visibility -ne [Windows.Visibility]::Visible) {
            $controls.ResultDetailPanel.MaxHeight = [double]::PositiveInfinity
            return
        }
        $area = $controls.ResultDetailPanel.Parent
        $height = if ($null -ne $area) { [double]$area.ActualHeight } else { 0 }
        $controls.ResultDetailPanel.MaxHeight = if ($height -gt 0) { [Math]::Max(96, [Math]::Floor($height * 0.4)) } else { 200 }
    }
    $bindResultRows = {
        $rows = @($state.LastDisplayRows)
        $state.ResultKeyColumns = $null
        if ($rows.Count -gt 1 -and -not [bool]$controls.ResultAllColumnsCheckBox.IsChecked) {
            $keyColumns = @(Get-KNATGuiKeyColumn -Rows $rows -StatusColumn ([string]$state.LastStatusColumn))
            if ($keyColumns.Count -gt 0) {
                $state.ResultKeyColumns = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                foreach ($keyColumn in $keyColumns) { $null = $state.ResultKeyColumns.Add($keyColumn) }
            }
        }
        $controls.ResultDataGrid.ItemsSource = $null
        if ([string]::IsNullOrEmpty([string]$state.LastStatusColumn)) {
            $controls.ResultDataGrid.ItemsSource = $rows
        }
        else {
            $rowList = New-Object 'System.Collections.Generic.List[object]'
            foreach ($displayRow in $rows) { $rowList.Add($displayRow) }
            $resultView = New-Object Windows.Data.ListCollectionView -ArgumentList (,$rowList)
            $resultView.GroupDescriptions.Add((New-Object Windows.Data.PropertyGroupDescription ([string]$state.LastStatusColumn)))
            $controls.ResultDataGrid.ItemsSource = $resultView
        }
        $star = New-Object Windows.GridLength 1, ([Windows.GridUnitType]::Star)
        # "Details" only matters under a table; one result is always shown as cards.
        $controls.ResultDetailsCheckBox.Visibility = if ($rows.Count -gt 1) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        $controls.ResultAllColumnsCheckBox.Visibility = $controls.ResultDetailsCheckBox.Visibility
        if ($rows.Count -eq 0) {
            $controls.ResultDataGrid.Visibility = [Windows.Visibility]::Visible
            $controls.ResultDetailPanel.Visibility = [Windows.Visibility]::Collapsed
            $controls.ResultTableRow.Height = $star
            $controls.ResultDetailRow.Height = [Windows.GridLength]::Auto
            & $showResultDetails $null
        }
        elseif ($rows.Count -eq 1) {
            $controls.ResultDataGrid.Visibility = [Windows.Visibility]::Collapsed
            $controls.ResultDetailPanel.Visibility = [Windows.Visibility]::Visible
            $controls.ResultDetailPanel.Margin = New-Object Windows.Thickness 0
            $controls.ResultDetailTitleText.Visibility = [Windows.Visibility]::Visible
            $controls.ResultTableRow.Height = New-Object Windows.GridLength 0
            $controls.ResultDetailRow.Height = $star
            & $showResultDetails $rows[0]
        }
        else {
            $controls.ResultDataGrid.Visibility = [Windows.Visibility]::Visible
            $controls.ResultDetailPanel.Margin = New-Object Windows.Thickness 0, 8, 0, 0
            # The selected row already names the cards, so the title line is left out to save a row.
            $controls.ResultDetailTitleText.Visibility = [Windows.Visibility]::Collapsed
            $controls.ResultTableRow.Height = $star
            $controls.ResultDetailRow.Height = [Windows.GridLength]::Auto
            $controls.ResultDataGrid.SelectedIndex = 0
            if ([bool]$controls.ResultDetailsCheckBox.IsChecked) {
                $controls.ResultDetailPanel.Visibility = [Windows.Visibility]::Visible
                & $showResultDetails $controls.ResultDataGrid.SelectedItem
            }
            else {
                $controls.ResultDetailPanel.Visibility = [Windows.Visibility]::Collapsed
                & $showResultDetails $null
            }
        }
        & $sizeResultDetails
    }
    $controls.ResultDataGrid.Add_SelectionChanged({
        if ($controls.ResultDataGrid.Visibility -ne [Windows.Visibility]::Visible) { return }
        if ($controls.ResultDetailPanel.Visibility -ne [Windows.Visibility]::Visible) { return }
        & $showResultDetails $controls.ResultDataGrid.SelectedItem
    })
    $controls.ResultAllColumnsCheckBox.Add_Click({ & $bindResultRows })
    $controls.ResultDetailsCheckBox.Add_Click({
        $selectedIndex = $controls.ResultDataGrid.SelectedIndex
        if (@($state.LastDisplayRows).Count -le 1) { return }
        if ([bool]$controls.ResultDetailsCheckBox.IsChecked) {
            $controls.ResultDetailPanel.Visibility = [Windows.Visibility]::Visible
            if ($selectedIndex -lt 0) { $controls.ResultDataGrid.SelectedIndex = 0 }
            & $showResultDetails $controls.ResultDataGrid.SelectedItem
        }
        else {
            $controls.ResultDetailPanel.Visibility = [Windows.Visibility]::Collapsed
            & $showResultDetails $null
        }
        & $sizeResultDetails
    })
    # A wider or narrower pane changes the number of card columns; a taller one, the room for the cards.
    $controls.ResultDetailPanel.Add_SizeChanged({
        if (-not $args[1].WidthChanged) { return }
        $width = [double]$controls.ResultDetailPanel.ActualWidth
        $columnCount = [int][Math]::Max(1, [Math]::Min(6, [Math]::Floor($width / 300)))
        if ($columnCount -ne [int]$state.ResultDetailColumnCount) { & $layoutResultDetails }
    })
    $controls.ResultDetailPanel.Parent.Add_SizeChanged({
        if ($args[1].HeightChanged) { & $sizeResultDetails }
    })
    $resetEmptyState = {
        $ui.ResultEmptyTitleText.Text = 'Run an action to see results here'
        $ui.ResultEmptyDetailText.Text = 'Table and JSON show the latest run. Session History lists every action in this session.'
        $ui.ResultEmptyTips.Visibility = [Windows.Visibility]::Visible
    }

    # Inline validation: the field that needs attention gets a red ring and halo (its template's
    # Validation.HasError trigger), a red label, the message on the error line under its row, the
    # message as its tooltip and accessible help text, and keyboard focus. The mark clears when
    # the field changes.
    $failInput = {
        param([Parameter(Mandatory)][object]$Control, [Parameter(Mandatory)][string]$Message)
        $state.InvalidControl = $Control
        throw $Message
    }
    $clearInvalid = {
        param([AllowNull()][object]$Control)
        if ($null -eq $Control -or [string]::IsNullOrEmpty([string]$Control.Name)) { return }
        if (-not $state.InvalidMarks.ContainsKey($Control.Name)) { return }
        $mark = $state.InvalidMarks[$Control.Name]
        $state.InvalidMarks.Remove($Control.Name)
        $Control.ClearValue([Windows.Controls.Control]::BorderBrushProperty)
        $Control.ClearValue([Windows.Controls.Control]::BorderThicknessProperty)
        $Control.ToolTip = $mark.ToolTip
        [Windows.Automation.AutomationProperties]::SetHelpText($Control, [string]$mark.HelpText)
        [Windows.Controls.Validation]::ClearInvalid($mark.Binding)
        [Windows.Data.BindingOperations]::ClearBinding($Control, [Windows.UIElement]::UidProperty)
        if ($null -ne $mark.ErrorLine) {
            $mark.ErrorLine.Content = $null
            $mark.ErrorLine.Visibility = [Windows.Visibility]::Collapsed
        }
        if ($null -ne $mark.Label) { $mark.Label.ClearValue([Windows.Controls.TextBlock]::ForegroundProperty) }
    }
    # Finds the field's row Grid (the Grid that holds a Tag="FieldError" line), the field's
    # column in it, its label (row 0, same column) and the error line.
    $getFieldParts = {
        param([Parameter(Mandatory)][object]$Control)
        $cell = $Control
        for ($depth = 0; $depth -lt 3; $depth++) {
            $parent = [Windows.LogicalTreeHelper]::GetParent($cell)
            if ($null -eq $parent) { return $null }
            if ($parent -is [Windows.Controls.Grid]) {
                $column = [Windows.Controls.Grid]::GetColumn($cell)
                $errorLine = $null
                $label = $null
                foreach ($child in $parent.Children) {
                    if ($child -is [Windows.Controls.ContentControl] -and [string]$child.Tag -eq 'FieldError') {
                        $errorLine = $child
                    }
                    elseif ($child -is [Windows.Controls.TextBlock] -and [Windows.Controls.Grid]::GetRow($child) -eq 0 -and
                            [Windows.Controls.Grid]::GetColumn($child) -eq $column) {
                        $label = $child
                    }
                }
                if ($null -ne $errorLine) {
                    return [pscustomobject]@{ Grid = $parent; Column = $column; Label = $label; ErrorLine = $errorLine }
                }
            }
            $cell = $parent
        }
        return $null
    }
    $markInvalid = {
        param([Parameter(Mandatory)][object]$Control, [Parameter(Mandatory)][string]$Message)
        & $clearInvalid $Control
        $parts = & $getFieldParts $Control
        $label = $null
        $errorLine = $null
        if ($null -ne $parts) {
            $label = $parts.Label
            $errorLine = $parts.ErrorLine
            # One message per row: a newer mark replaces an older one on the same error line.
            foreach ($markedName in @($state.InvalidMarks.Keys)) {
                if ([object]::ReferenceEquals($state.InvalidMarks[$markedName].ErrorLine, $errorLine)) {
                    & $clearInvalid $controls[$markedName]
                }
            }
        }
        # Validation needs a binding expression; a one-way binding of Uid to an empty string
        # changes nothing else.
        $markBinding = New-Object Windows.Data.Binding
        $markBinding.Source = [string]::Empty
        $markBinding.Mode = [Windows.Data.BindingMode]::OneWay
        $markExpression = [Windows.Data.BindingOperations]::SetBinding($Control, [Windows.UIElement]::UidProperty, $markBinding)
        $state.InvalidMarks[$Control.Name] = [pscustomobject]@{
            ToolTip   = $Control.ToolTip
            HelpText  = [Windows.Automation.AutomationProperties]::GetHelpText($Control)
            Binding   = $markExpression
            Label     = $label
            ErrorLine = $errorLine
        }
        $validationError = New-Object Windows.Controls.ValidationError -ArgumentList (New-Object Windows.Controls.ExceptionValidationRule), $markExpression, $Message, $null
        [Windows.Controls.Validation]::MarkInvalid($markExpression, $validationError)
        $Control.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, 'BadBrush')
        $Control.ToolTip = $Message
        [Windows.Automation.AutomationProperties]::SetHelpText($Control, $Message)
        if ($null -ne $errorLine) {
            # The message runs from the field's column to the end of the row, starting further
            # left when that space is narrow.
            $columnCount = $parts.Grid.ColumnDefinitions.Count
            $start = 0
            if ($columnCount -gt 0) {
                $start = [Math]::Min($parts.Column, $columnCount - 1)
                $width = 0.0
                for ($index = $start; $index -lt $columnCount; $index++) { $width += $parts.Grid.ColumnDefinitions[$index].ActualWidth }
                while ($start -gt 0 -and $width -lt 280) {
                    $start--
                    $width += $parts.Grid.ColumnDefinitions[$start].ActualWidth
                }
            }
            [Windows.Controls.Grid]::SetColumn($errorLine, $start)
            [Windows.Controls.Grid]::SetColumnSpan($errorLine, [Math]::Max(1, $columnCount - $start))
            $errorLine.Content = $Message
            $errorLine.Visibility = [Windows.Visibility]::Visible
            if ($null -ne $label) { $label.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'BadBrush') }
        }
        if ($Control.IsEnabled -and $Control.IsVisible) {
            $null = $Control.Focus()
            if ($Control -is [Windows.Controls.TextBox]) { $Control.SelectAll() }
        }
    }
    $clearAllInvalid = {
        foreach ($markedName in @($state.InvalidMarks.Keys)) {
            & $clearInvalid $controls[$markedName]
        }
    }
    $rejectInput = {
        param([Parameter(Mandatory)][string]$ActionName, [Parameter(Mandatory)][string]$Message)
        $control = $state.InvalidControl
        $state.InvalidControl = $null
        $state.ActionCount++
        $state.LastAction = $ActionName
        & $addHistory -Action $ActionName -Status 'Rejected' -RecordCount 0 -Message $Message
        & $writeStatus "$ActionName was not started. $Message" -Tone Warn -Lead $ActionName
        if ($null -ne $control) { & $markInvalid $control $Message }
    }
    # Runs a Prepare block on the window thread. Returns its value, or $null after reporting
    # rejected input. Nothing reaches the background worker until Prepare succeeds.
    $prepareInput = {
        param([Parameter(Mandatory)][string]$ActionName, [Parameter(Mandatory)][scriptblock]$Prepare)
        $state.InvalidControl = $null
        try {
            $prepared = & $Prepare
            return ,$prepared
        }
        catch {
            & $rejectInput -ActionName $ActionName -Message $_.Exception.Message
            return $null
        }
    }

    $updateDraProviderStatus = {
        param([Parameter(Mandatory)][object]$Provider)
        $state.DRAProvider = $Provider
        $moduleLabel = if ([string]::IsNullOrWhiteSpace([string]$Provider.ModuleName)) {
            'No module identified'
        }
        else {
            $versionLabel = if ($null -eq $Provider.ModuleVersion) { 'unknown version' } else { [string]$Provider.ModuleVersion }
            "$($Provider.ModuleName) $versionLabel"
        }
        $controls.DRAModuleStatusText.Text = switch ([string]$Provider.State) {
            'Ready' { "Ready: $moduleLabel. Supported read-only commands: $(@($Provider.Commands | Where-Object Available).CommandName -join ', ')." }
            'Installed' { "Installed: $moduleLabel. Select Check Module or Query DRA to import the extensions." }
            'ImportFailed' { "Import failed: $moduleLabel. $($Provider.Reason)" }
            default { 'Missing: DRA PowerShell Extensions were not found on this computer.' }
        }
        $controls.DRAQueryButton.IsEnabled = ($draEnabled -and [bool]$Provider.Installed -and -not $state.ActionRunning)
        $controls.DRAInstallModuleButton.IsEnabled = ($draInstallPromptAllowed -and -not $state.ActionRunning)
        $controls.DRACheckModuleButton.IsEnabled = ($draEnabled -and -not $state.ActionRunning)
    }
    $promptDraInstall = {
        if (-not $draEnabled) {
            & $writeStatus 'DRA PowerShell integration is disabled in effective configuration.'
            return
        }
        if (-not $draInstallPromptAllowed) {
            & $writeStatus 'The DRA installer prompt is disabled by effective configuration.'
            return
        }
        $state.DRAPromptShown = $true
        $confirmation = [Windows.MessageBox]::Show(
            $window,
            'DRA PowerShell Extensions were not found. Would you like to select and launch an authorized local DRA client installer? KNAT does not download or silently install software.',
            'Install DRA PowerShell Extensions',
            [Windows.MessageBoxButton]::YesNo,
            [Windows.MessageBoxImage]::Question
        )
        if ($confirmation -ne [Windows.MessageBoxResult]::Yes) {
            & $writeStatus 'DRA extension installation was declined. No installer was launched.'
            return
        }
        $dialog = New-Object Microsoft.Win32.OpenFileDialog
        $dialog.Title = 'Select authorized DRA client installer'
        $dialog.Filter = 'DRA installer (*.msi;*.exe)|*.msi;*.exe|Windows Installer (*.msi)|*.msi|Application (*.exe)|*.exe'
        $dialog.Multiselect = $false
        $accepted = $dialog.ShowDialog($window)
        if ($accepted -ne $true) {
            & $writeStatus 'DRA extension installation was canceled. No installer was launched.'
            return
        }
        try {
            $launch = Start-KNATDRAInstaller -InstallerPath $dialog.FileName -Confirm:$false
            & $setResults -Value @($launch) -Summary 'Launch DRA Installer'
            $state.ActionCount++
            $state.LastAction = 'Launch DRA Installer'
            & $addHistory -Action 'Launch DRA Installer' -Status 'Started' -RecordCount 1 -Message $launch.Message
            & $writeStatus $launch.Message
        }
        catch {
            $message = $_.Exception.Message
            & $setResults -Value @([pscustomobject]@{ Action='Launch DRA Installer'; Status='Failed'; ErrorMessage=$message }) -Summary 'Launch DRA Installer failed'
            $state.ActionCount++
            $state.LastAction = 'Launch DRA Installer'
            & $addHistory -Action 'Launch DRA Installer' -Status 'Failed' -RecordCount 0 -Message $message
            & $writeStatus "DRA installer launch failed: $message" -Tone Bad
        }
    }
    if ($draEnabled) {
        $initialDraProvider = Get-KNATDRAProvider
        & $updateDraProviderStatus -Provider $initialDraProvider
    }
    else {
        $controls.DRAModuleStatusText.Text = 'DRA integration is parked in the shipped configuration. No provider discovery or installation prompt was performed.'
        $controls.DRACheckModuleButton.IsEnabled = $false
        $controls.DRAInstallModuleButton.IsEnabled = $false
        $controls.DRAQueryButton.IsEnabled = $false
        $controls.DRACreateButton.IsEnabled = $false
    }
    if (-not $draEnabled) {
        $controls.DRAGroupMoveStatusText.Text = 'DRA integration is parked in effective configuration. The group-move workspace is unavailable.'
    }
    elseif (-not $draGroupMoveEnabled) {
        $controls.DRAGroupMoveStatusText.Text = 'DRA is enabled for authorized read-only activity, but group-move execution remains blocked by DRA.allowGroupMove. Plans may be imported and validated.'
    }
    else {
        $controls.DRAGroupMoveStatusText.Text = 'Select a local CSV plan. Import and offline validation do not contact DRA; online validation is read-only.'
    }
    & $refreshDraGroupMoveControls
    & $refreshOperationControls
    $controls.OperationsRootTextBox.ToolTip = "Leave blank for the default KNAT Operations folder ($(Get-KNATOperationRoot)). A custom folder must already exist on a local drive; network, mapped-network, and wildcard paths are rejected."

    # Configuration warnings (for example a user configuration that was not applied) are shown
    # once at startup, as a Session History row and in the status bar. They never block the window.
    $configurationNotice = Get-KNATGuiConfigurationNotice -Configuration $Configuration
    if (-not [string]::IsNullOrWhiteSpace($configurationNotice)) {
        & $addHistory -Action 'Configuration' -Status 'Warning' -RecordCount 0 -Message $configurationNotice
        & $writeStatus "Configuration loaded with warnings. $configurationNotice" -Tone Warn -Lead 'Configuration'
    }

    # Inputs that apply to the selected inventory view, assessment, or report are enabled;
    # the others keep their values but are disabled and are not validated.
    $endpointKindsUsing = @{
        Filter              = @('Process', 'Service', 'Printer', 'PrintJob', 'LogonEvent', 'WindowsUpdateEvent')
        Protocol            = @('NetworkConnection')
        Days                = @('LogonEvent', 'WindowsUpdateEvent')
        Owner               = @('Process', 'NetworkConnection')
        CommandLine         = @('Process')
        Updates             = @('InstalledSoftware')
        SystemComponents    = @('InstalledSoftware')
        AutomaticNotRunning = @('Service')
        InteractiveOnly     = @('LogonEvent')
    }
    $healthKindsUsing = @{
        Disk     = @('Endpoint', 'Consolidated')
        HotFixes = @('WindowsUpdate', 'Consolidated')
        Tanium   = @('Tanium', 'Consolidated')
        Security = @('EndpointSecurity', 'Consolidated')
    }
    $reportKindsUsing = @{
        ObjectType = @('DisabledAccount', 'StaleAccount')
        Query      = @('OrganizationalUnit', 'AdministrativeAccount', 'OrganizationalMailbox')
        Stale      = @('StaleAccount')
    }
    $selectedTag = {
        param([Parameter(Mandatory)][object]$ComboBox)
        if ($null -eq $ComboBox.SelectedItem) { return '' }
        return [string]$ComboBox.SelectedItem.Tag
    }
    $updateEndpointInputs = {
        $kind = & $selectedTag $controls.EndpointInventoryKindComboBox
        $controls.EndpointFilterTextBox.IsEnabled = ($endpointKindsUsing.Filter -contains $kind)
        $controls.EndpointProtocolComboBox.IsEnabled = ($endpointKindsUsing.Protocol -contains $kind)
        $controls.EndpointLookbackDaysTextBox.IsEnabled = ($endpointKindsUsing.Days -contains $kind)
        $controls.EndpointIncludeOwnerCheckBox.IsEnabled = ($endpointKindsUsing.Owner -contains $kind)
        $controls.EndpointIncludeCommandLineCheckBox.IsEnabled = ($endpointKindsUsing.CommandLine -contains $kind)
        $controls.EndpointIncludeUpdatesCheckBox.IsEnabled = ($endpointKindsUsing.Updates -contains $kind)
        $controls.EndpointIncludeSystemComponentsCheckBox.IsEnabled = ($endpointKindsUsing.SystemComponents -contains $kind)
        $controls.EndpointAutomaticNotRunningCheckBox.IsEnabled = ($endpointKindsUsing.AutomaticNotRunning -contains $kind)
        $controls.EndpointInteractiveOnlyCheckBox.IsEnabled = ($endpointKindsUsing.InteractiveOnly -contains $kind)
    }
    $updateHealthInputs = {
        $kind = & $selectedTag $controls.HealthAssessmentKindComboBox
        $controls.HealthDiskWarningTextBox.IsEnabled = ($healthKindsUsing.Disk -contains $kind)
        $controls.HealthDiskCriticalTextBox.IsEnabled = ($healthKindsUsing.Disk -contains $kind)
        $controls.HealthMaximumHotFixesTextBox.IsEnabled = ($healthKindsUsing.HotFixes -contains $kind)
        $controls.HealthIncludeTaniumServerCheckBox.IsEnabled = ($healthKindsUsing.Tanium -contains $kind)
        $controls.HealthIncludeSecurityServerCheckBox.IsEnabled = ($healthKindsUsing.Security -contains $kind)
    }
    $updateDirectoryReportInputs = {
        $kind = & $selectedTag $controls.DirectoryReportKindComboBox
        $controls.DirectoryReportObjectTypeComboBox.IsEnabled = ($reportKindsUsing.ObjectType -contains $kind)
        $controls.DirectoryReportQueryTextBox.IsEnabled = ($reportKindsUsing.Query -contains $kind)
        $controls.DirectoryReportMatchModeComboBox.IsEnabled = ($reportKindsUsing.Query -contains $kind)
        $controls.DirectoryInactiveDaysTextBox.IsEnabled = ($reportKindsUsing.Stale -contains $kind)
        $controls.DirectoryIncludeNeverLoggedOnCheckBox.IsEnabled = ($reportKindsUsing.Stale -contains $kind)
        $controls.DirectoryIncludeDisabledCheckBox.IsEnabled = ($reportKindsUsing.Stale -contains $kind)
    }
    $controls.EndpointInventoryKindComboBox.Add_SelectionChanged({ & $updateEndpointInputs })
    $controls.HealthAssessmentKindComboBox.Add_SelectionChanged({ & $updateHealthInputs })
    $controls.DirectoryReportKindComboBox.Add_SelectionChanged({ & $updateDirectoryReportInputs })
    $updateDirectorySearchInputs = {
        $objectType = & $selectedTag $controls.DirectoryObjectTypeComboBox
        $visible = [Windows.Visibility]::Visible
        $collapsed = [Windows.Visibility]::Collapsed
        $controls.DirectoryUserCriteriaGrid.Visibility = if ($objectType -eq 'User') { $visible } else { $collapsed }
        $controls.DirectoryGroupCriteriaPanel.Visibility = if ($objectType -eq 'Group') { $visible } else { $collapsed }
        $controls.DirectoryResolveIPCheckBox.Visibility = if ($objectType -eq 'Computer') { $visible } else { $collapsed }
    }
    $controls.DirectoryObjectTypeComboBox.Add_SelectionChanged({ & $updateDirectorySearchInputs })
    & $updateEndpointInputs
    & $updateHealthInputs
    & $updateDirectoryReportInputs
    & $updateDirectorySearchInputs

    # AD domain picker: this computer's domain plus the enabled domain profiles in the
    # settings. Search AD, AD Tools, and AD Reports all use the selected domain.
    $directoryDomainChoices = @()
    try { $directoryDomainChoices = @(Get-KNATADDomainChoice -Configuration $Configuration) }
    catch { $directoryDomainChoices = @() }
    $controls.DirectoryDomainComboBox.ItemsSource = $directoryDomainChoices
    if ($directoryDomainChoices.Count -gt 0) {
        $defaultDomainChoice = @($directoryDomainChoices | Where-Object { $_.IsDefault }) | Select-Object -First 1
        if ($null -eq $defaultDomainChoice) { $defaultDomainChoice = $directoryDomainChoices[0] }
        $controls.DirectoryDomainComboBox.SelectedItem = $defaultDomainChoice
    }
    else {
        $controls.DirectoryDomainComboBox.IsEnabled = $false
        $controls.DirectoryDomainComboBox.ToolTip = 'This computer is not in a domain and no domain profiles are set up in the settings.'
    }
    $getDirectoryDomain = {
        $choice = $controls.DirectoryDomainComboBox.SelectedItem
        if ($null -eq $choice -or $null -eq $choice.PSObject.Properties['Name']) { return $null }
        return [string]$choice.Name
    }

    $getTarget = {
        $target = [string]$controls.TargetTextBox.Text
        if ([string]::IsNullOrWhiteSpace($target)) {
            & $failInput $controls.TargetTextBox 'Enter a target computer name or use a local alias such as a period.'
        }
        return $target.Trim()
    }
    # Recent targets: the last 8 computers this session sent to an Endpoint or Health action,
    # newest first. Kept in memory only; the local alias '.' is not listed.
    $rememberTarget = {
        param([AllowNull()][string]$Target)
        if ([string]::IsNullOrWhiteSpace($Target)) { return }
        $targetName = $Target.Trim()
        if ($targetName -eq '.') { return }
        for ($index = $state.RecentTargets.Count - 1; $index -ge 0; $index--) {
            if ([string]::Equals([string]$state.RecentTargets[$index].Name, $targetName, [StringComparison]::OrdinalIgnoreCase)) {
                $state.RecentTargets.RemoveAt($index)
            }
        }
        $state.RecentTargets.Insert(0, [pscustomobject]@{ Name = $targetName; UsedAt = [datetime]::Now })
        while ($state.RecentTargets.Count -gt 8) { $state.RecentTargets.RemoveAt($state.RecentTargets.Count - 1) }
    }
    $getEndpointInventory = {
        $kind = & $selectedTag $controls.EndpointInventoryKindComboBox
        $filterValues = @()
        if ($endpointKindsUsing.Filter -contains $kind) {
            $filterValues = @(
                ([string]$controls.EndpointFilterTextBox.Text -split ',') |
                    ForEach-Object { ([string]$_).Trim() } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                    Select-Object -Unique
            )
            if ($filterValues.Count -gt 50) {
                & $failInput $controls.EndpointFilterTextBox 'The endpoint inventory filter accepts at most 50 comma-separated values.'
            }
            foreach ($filterValue in $filterValues) {
                if ($filterValue.Length -gt 128) {
                    & $failInput $controls.EndpointFilterTextBox 'Each endpoint inventory filter value must be 128 characters or fewer.'
                }
            }
            if ($kind -eq 'LogonEvent') {
                $allowedEventTypes = @('SuccessfulLogon','FailedLogon','Logoff','UserInitiatedLogoff','ExplicitCredential','SessionDisconnected')
                foreach ($eventType in $filterValues) {
                    if ($allowedEventTypes -notcontains $eventType) {
                        & $failInput $controls.EndpointFilterTextBox "Unsupported logon event type: $eventType. Use $($allowedEventTypes -join ', ')."
                    }
                }
            }
            if ($kind -eq 'WindowsUpdateEvent') {
                foreach ($eventIdText in $filterValues) {
                    $eventId = 0
                    if (-not [int]::TryParse($eventIdText, [ref]$eventId) -or $eventId -lt 0) {
                        & $failInput $controls.EndpointFilterTextBox "Windows Update event IDs must be nonnegative whole numbers: $eventIdText"
                    }
                }
            }
        }
        $limitText = [string]$controls.EndpointResultLimitComboBox.SelectedItem.Tag
        $limit = 0
        if (-not [int]::TryParse($limitText, [ref]$limit) -or $limit -lt 1 -or $limit -gt 500) {
            & $failInput $controls.EndpointResultLimitComboBox 'Select a valid endpoint result limit.'
        }
        $lookbackDays = 7
        if ($endpointKindsUsing.Days -contains $kind) {
            if (-not [int]::TryParse([string]$controls.EndpointLookbackDaysTextBox.Text, [ref]$lookbackDays) -or
                $lookbackDays -lt 1 -or $lookbackDays -gt 365) {
                & $failInput $controls.EndpointLookbackDaysTextBox 'Endpoint event lookback days must be a whole number from 1 through 365.'
            }
        }
        return [pscustomobject]@{
            Kind                    = $kind
            FilterValues            = $filterValues
            Protocol                = [string]$controls.EndpointProtocolComboBox.SelectedItem.Tag
            ResultLimit             = $limit
            LookbackDays            = $lookbackDays
            IncludeOwner            = [bool]$controls.EndpointIncludeOwnerCheckBox.IsChecked
            IncludeCommandLine      = [bool]$controls.EndpointIncludeCommandLineCheckBox.IsChecked
            IncludeUpdates          = [bool]$controls.EndpointIncludeUpdatesCheckBox.IsChecked
            IncludeSystemComponents = [bool]$controls.EndpointIncludeSystemComponentsCheckBox.IsChecked
            AutomaticNotRunning     = [bool]$controls.EndpointAutomaticNotRunningCheckBox.IsChecked
            InteractiveOnly         = [bool]$controls.EndpointInteractiveOnlyCheckBox.IsChecked
        }
    }
    $getHealthRequest = {
        $target = [string]$controls.TargetTextBox.Text
        if ([string]::IsNullOrWhiteSpace($target)) {
            & $failInput $controls.TargetTextBox 'Enter one target computer for the health assessment.'
        }
        $kind = & $selectedTag $controls.HealthAssessmentKindComboBox
        $diskWarning = 15
        $diskCritical = 5
        if ($healthKindsUsing.Disk -contains $kind) {
            if (-not [int]::TryParse([string]$controls.HealthDiskWarningTextBox.Text, [ref]$diskWarning) -or
                $diskWarning -lt 1 -or $diskWarning -gt 100) {
                & $failInput $controls.HealthDiskWarningTextBox 'Disk warning percent must be a whole number from 1 through 100.'
            }
            if (-not [int]::TryParse([string]$controls.HealthDiskCriticalTextBox.Text, [ref]$diskCritical) -or
                $diskCritical -lt 0 -or $diskCritical -gt 99) {
                & $failInput $controls.HealthDiskCriticalTextBox 'Disk critical percent must be a whole number from 0 through 99.'
            }
            if ($diskCritical -ge $diskWarning) {
                & $failInput $controls.HealthDiskCriticalTextBox 'Disk critical percent must be less than disk warning percent.'
            }
        }
        $maximumHotFixes = 10
        if ($healthKindsUsing.HotFixes -contains $kind) {
            if (-not [int]::TryParse([string]$controls.HealthMaximumHotFixesTextBox.Text, [ref]$maximumHotFixes) -or
                $maximumHotFixes -lt 1 -or $maximumHotFixes -gt 100) {
                & $failInput $controls.HealthMaximumHotFixesTextBox 'Maximum hot fixes must be a whole number from 1 through 100.'
            }
        }
        return [pscustomobject]@{
            Target                               = $target.Trim()
            Kind                                 = $kind
            DiskWarningFreePercent               = $diskWarning
            DiskCriticalFreePercent              = $diskCritical
            MaximumHotFixes                      = $maximumHotFixes
            IncludeTaniumServerNames             = [bool]$controls.HealthIncludeTaniumServerCheckBox.IsChecked
            IncludeSecurityManagementServerNames = [bool]$controls.HealthIncludeSecurityServerCheckBox.IsChecked
        }
    }
    $getHealthReportRequest = {
        if ($state.LastHealthResults.Count -eq 0) {
            & $failInput $controls.HealthAssessmentButton 'Run a successful health assessment before writing a health report.'
        }
        $path = [string]$controls.HealthReportPathTextBox.Text
        if ([string]::IsNullOrWhiteSpace($path)) {
            & $failInput $controls.HealthReportPathTextBox 'Enter an absolute local CSV or JSON health report path.'
        }
        return [pscustomobject]@{
            Path            = $path.Trim()
            Format          = [string]$controls.HealthReportFormatComboBox.SelectedItem.Tag
            CreateDirectory = [bool]$controls.HealthCreateDirectoryCheckBox.IsChecked
            Force           = [bool]$controls.HealthOverwriteCheckBox.IsChecked
        }
    }
    $getDirectorySearch = {
        $query = [string]$controls.DirectoryQueryTextBox.Text
        $objectType = [string]$controls.DirectoryObjectTypeComboBox.SelectedItem.Tag
        $readText = {
            param ([object]$Control)
            $text = [string]$Control.Text
            if ([string]::IsNullOrWhiteSpace($text)) { return $null }
            return $text.Trim()
        }
        $userCriteria = [ordered]@{
            SamAccountName = $null; GivenName = $null; Surname = $null; Organization = $null; Rank = $null
        }
        if ($objectType -eq 'User') {
            $userCriteria.SamAccountName = & $readText $controls.DirectoryDodIdTextBox
            $userCriteria.GivenName = & $readText $controls.DirectoryGivenNameTextBox
            $userCriteria.Surname = & $readText $controls.DirectorySurnameTextBox
            $userCriteria.Organization = & $readText $controls.DirectoryOrganizationTextBox
            $rankTag = [string]$controls.DirectoryRankComboBox.SelectedItem.Tag
            if (-not [string]::IsNullOrWhiteSpace($rankTag)) { $userCriteria.Rank = $rankTag }
            if ($null -ne $userCriteria.SamAccountName -and $userCriteria.SamAccountName -notmatch '^[A-Za-z0-9._-]{1,64}$') {
                & $failInput $controls.DirectoryDodIdTextBox 'A DoD ID or account name can contain only letters, digits, periods, hyphens, and underscores.'
            }
        }
        $hasUserCriteria = @($userCriteria.Values | Where-Object { $null -ne $_ }).Count -gt 0
        if ([string]::IsNullOrWhiteSpace($query) -and -not $hasUserCriteria) {
            if ($objectType -eq 'User') {
                & $failInput $controls.DirectoryQueryTextBox 'Enter a display name, or fill in at least one of DoD ID, first name, last name, organization, or rank.'
            }
            & $failInput $controls.DirectoryQueryTextBox 'Enter a bounded directory name query.'
        }
        $matchMode = [string]$controls.DirectoryMatchModeComboBox.SelectedItem.Tag
        $limitText = [string]$controls.DirectoryResultLimitComboBox.SelectedItem.Tag
        $limit = 0
        if (-not [int]::TryParse($limitText, [ref]$limit) -or $limit -lt 1 -or $limit -gt 500) {
            & $failInput $controls.DirectoryResultLimitComboBox 'Select a valid directory result limit.'
        }
        return [pscustomobject]@{
            Query      = $(if ([string]::IsNullOrWhiteSpace($query)) { $null } else { $query.Trim() })
            ObjectType = $objectType
            MatchMode  = $matchMode
            ResultLimit = $limit
            UserCriteria = [pscustomobject]$userCriteria
            GroupCategory = [string]$controls.DirectoryGroupCategoryComboBox.SelectedItem.Tag
            ResolveIPAddress = [bool]$controls.DirectoryResolveIPCheckBox.IsChecked
            DomainProfile = (& $getDirectoryDomain)
        }
    }
    $getDirectoryTool = {
        $identity = [string]$controls.DirectoryIdentityTextBox.Text
        if ([string]::IsNullOrWhiteSpace($identity)) {
            & $failInput $controls.DirectoryIdentityTextBox 'Enter a user, computer, or group identity.'
        }
        $differenceIdentity = [string]$controls.DirectoryDifferenceIdentityTextBox.Text
        if ([string]::IsNullOrWhiteSpace($differenceIdentity)) {
            $differenceIdentity = $null
        }
        else {
            $differenceIdentity = $differenceIdentity.Trim()
        }
        $limitText = [string]$controls.DirectoryToolResultLimitComboBox.SelectedItem.Tag
        $limit = 0
        if (-not [int]::TryParse($limitText, [ref]$limit) -or $limit -lt 1 -or $limit -gt 500) {
            & $failInput $controls.DirectoryToolResultLimitComboBox 'Select a valid directory tool result limit.'
        }
        return [pscustomobject]@{
            Identity           = $identity.Trim()
            DifferenceIdentity = $differenceIdentity
            ObjectType        = [string]$controls.DirectoryToolObjectTypeComboBox.SelectedItem.Tag
            DetailLevel       = [string]$controls.DirectoryDetailLevelComboBox.SelectedItem.Tag
            MembershipMode    = [string]$controls.DirectoryMembershipModeComboBox.SelectedItem.Tag
            ResultLimit       = $limit
            DomainProfile     = (& $getDirectoryDomain)
        }
    }
    $getDirectoryReport = {
        $reportKind = [string]$controls.DirectoryReportKindComboBox.SelectedItem.Tag
        $query = $null
        if ($reportKindsUsing.Query -contains $reportKind) {
            $query = [string]$controls.DirectoryReportQueryTextBox.Text
            if ([string]::IsNullOrWhiteSpace($query)) { $query = $null } else { $query = $query.Trim() }
        }
        $limitText = [string]$controls.DirectoryReportResultLimitComboBox.SelectedItem.Tag
        $limit = 0
        if (-not [int]::TryParse($limitText, [ref]$limit) -or $limit -lt 1 -or $limit -gt 500) {
            & $failInput $controls.DirectoryReportResultLimitComboBox 'Select a valid directory report result limit.'
        }
        $inactiveDays = 90
        if ($reportKind -eq 'StaleAccount') {
            $inactiveDaysText = [string]$controls.DirectoryInactiveDaysTextBox.Text
            if (-not [int]::TryParse($inactiveDaysText, [ref]$inactiveDays) -or $inactiveDays -lt 1 -or $inactiveDays -gt 3650) {
                & $failInput $controls.DirectoryInactiveDaysTextBox 'Inactive days must be a whole number from 1 through 3650.'
            }
        }
        return [pscustomobject]@{
            ReportKind          = $reportKind
            ObjectType         = [string]$controls.DirectoryReportObjectTypeComboBox.SelectedItem.Tag
            Query              = $query
            MatchMode          = [string]$controls.DirectoryReportMatchModeComboBox.SelectedItem.Tag
            ResultLimit        = $limit
            InactiveDays       = $inactiveDays
            IncludeNeverLoggedOn = [bool]$controls.DirectoryIncludeNeverLoggedOnCheckBox.IsChecked
            IncludeDisabled    = [bool]$controls.DirectoryIncludeDisabledCheckBox.IsChecked
            DomainProfile      = (& $getDirectoryDomain)
        }
    }
    $getDraQuery = {
        $identity = [string]$controls.DRAQueryIdentityTextBox.Text
        if ([string]::IsNullOrWhiteSpace($identity)) {
            & $failInput $controls.DRAQueryIdentityTextBox 'Enter the DRA object identifier.'
        }
        $domain = [string]$controls.DRAQueryDomainTextBox.Text
        if ([string]::IsNullOrWhiteSpace($domain)) {
            & $failInput $controls.DRAQueryDomainTextBox 'Enter the managed DNS domain for the DRA query.'
        }
        $attributes = @(
            ([string]$controls.DRAQueryAttributesTextBox.Text -split ',') |
                ForEach-Object { ([string]$_).Trim() } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                Select-Object -Unique
        )
        if ($attributes.Count -gt 100) {
            & $failInput $controls.DRAQueryAttributesTextBox 'The DRA query accepts at most 100 comma-separated attributes.'
        }
        foreach ($attribute in $attributes) {
            if ($attribute -notmatch '^[A-Za-z][A-Za-z0-9_.-]{0,127}$') {
                & $failInput $controls.DRAQueryAttributesTextBox "DRA attribute name '$attribute' is invalid."
            }
        }
        $timeout = 0
        if (-not [int]::TryParse([string]$controls.DRAQueryTimeoutTextBox.Text, [ref]$timeout) -or
            $timeout -lt 1 -or $timeout -gt 300) {
            & $failInput $controls.DRAQueryTimeoutTextBox 'DRA query timeout must be a whole number from 1 through 300 seconds.'
        }
        $restServer = [string]$controls.DRARestServerTextBox.Text
        if ([string]::IsNullOrWhiteSpace($restServer)) { $restServer = $null } else { $restServer = $restServer.Trim() }
        return [pscustomobject]@{
            ObjectType           = [string]$controls.DRAQueryObjectTypeComboBox.SelectedItem.Tag
            Identity             = $identity.Trim()
            Domain               = $domain.Trim()
            Attribute            = $attributes
            DRARestServer        = $restServer
            TimeoutSeconds       = $timeout
            VisiblePropertiesOnly = [bool]$controls.DRAVisiblePropertiesOnlyCheckBox.IsChecked
        }
    }
    $getDraRequest = {
        $requestType = [string]$controls.DRARequestTypeComboBox.SelectedItem
        if ([string]::IsNullOrWhiteSpace($requestType)) {
            & $failInput $controls.DRARequestTypeComboBox 'No DRA request type is available in the effective configuration.'
        }
        $targetIdentity = [string]$controls.DRATargetIdentityTextBox.Text
        if ([string]::IsNullOrWhiteSpace($targetIdentity)) {
            & $failInput $controls.DRATargetIdentityTextBox 'Enter the target identity for the DRA handoff artifact.'
        }
        $summary = [string]$controls.DRASummaryTextBox.Text
        if ([string]::IsNullOrWhiteSpace($summary)) { $summary = $null } else { $summary = $summary.Trim() }
        $requestRoot = [string]$controls.DRARequestRootTextBox.Text
        if ([string]::IsNullOrWhiteSpace($requestRoot)) { $requestRoot = $null } else { $requestRoot = $requestRoot.Trim() }
        $parameters = $null
        try {
            $parameters = ConvertFrom-KNATGuiDRAParameters -Json ([string]$controls.DRAParametersTextBox.Text)
        }
        catch {
            & $failInput $controls.DRAParametersTextBox $_.Exception.Message
        }
        return [pscustomobject]@{
            RequestType      = $requestType
            TargetObjectType = [string]$controls.DRATargetObjectTypeComboBox.SelectedItem.Tag
            TargetIdentity   = $targetIdentity.Trim()
            Summary          = $summary
            Parameters       = $parameters
            RequestRoot      = $requestRoot
        }
    }
    # The GUI group-move workflow requires a change ticket and a reason. Validation always
    # passes both, so they replace per-row CSV values and a cleared box can never fall back
    # to a value from an earlier validation.
    $getDraGroupMoveJustification = {
        $ticketText = [string]$controls.DRAGroupMoveTicketTextBox.Text
        if ([string]::IsNullOrWhiteSpace($ticketText)) {
            & $failInput $controls.DRAGroupMoveTicketTextBox 'Enter the change ticket for this group-move plan.'
        }
        $reasonText = [string]$controls.DRAGroupMoveReasonTextBox.Text
        if ([string]::IsNullOrWhiteSpace($reasonText)) {
            & $failInput $controls.DRAGroupMoveReasonTextBox 'Enter the reason for this group-move plan.'
        }
        return [pscustomobject]@{ Ticket = $ticketText.Trim(); Reason = $reasonText.Trim() }
    }

    $actionButtons = @(
        $controls.SummaryButton, $controls.EndpointInventoryButton,
        $controls.EndpointUninstallButton, $controls.EndpointKbInstallSelectedButton, $controls.EndpointKbInstallFileButton,
        $controls.EndpointScriptRunButton, $controls.EndpointCopyFileButton,
        $controls.EndpointKbSearchButton, $controls.EndpointScriptBrowseButton, $controls.EndpointScriptListButton,
        $controls.RsatStatusButton, $controls.RsatInstallButton,
        $controls.EndpointPackageDeployButton, $controls.EndpointProfilePreviewButton, $controls.EndpointProfileRemoveButton,
        $controls.EndpointStorageScanButton,
        $controls.EndpointPackageBrowseButton,
        $controls.EndpointToolsTileButton, $controls.EndpointRdpButton, $controls.EndpointCompMgmtButton,
        $controls.EndpointEventViewerButton, $controls.EndpointServicesConsoleButton, $controls.EndpointAdminShareButton,
        $controls.EndpointGpResultButton, $controls.EndpointBitLockerKeyButton,
        $controls.EndpointConnectButton, $controls.EndpointElevateButton, $controls.EndpointSessionsRefreshButton,
        $controls.EndpointConsoleTileButton, $controls.EndpointPowerTileButton, $controls.EndpointPolicyTileButton,
        $controls.EndpointQuickFixTileButton, $controls.EndpointQuickDnsButton, $controls.EndpointQuickGroupPolicyButton,
        $controls.EndpointQuickPrintClearButton, $controls.EndpointQuickSpoolerButton,
        $controls.EndpointQuickMachinePolicyButton, $controls.EndpointQuickTaniumButton,
        $controls.EndpointRestartButton, $controls.EndpointShutdownButton, $controls.EndpointLogOffButton,
        $controls.EndpointGroupPolicyButton, $controls.EndpointCcmMachinePolicyButton,
        $controls.EndpointCcmHardwareInventoryButton, $controls.EndpointCcmSoftwareInventoryButton,
        $controls.EndpointCcmUpdateScanButton, $controls.EndpointCcmUpdateEvaluationButton,
        $controls.EndpointCcmApplicationEvaluationButton, $controls.EndpointTaniumRestartButton,
        $controls.EndpointSoftwareListButton, $controls.EndpointUpdateStatusButton,
        $controls.EndpointPendingRestartButton, $controls.EndpointUpdateEventsButton,
        $controls.EndpointServiceListButton, $controls.EndpointServiceStartButton,
        $controls.EndpointServiceStopButton, $controls.EndpointServiceRestartButton,
        $controls.EndpointProcessListButton, $controls.EndpointProcessEndButton,
        $controls.EndpointPrinterListButton, $controls.EndpointPrintClearButton, $controls.EndpointDnsFlushButton,
        $controls.HealthAssessmentButton, $controls.HealthReportButton,
        $controls.DirectorySearchButton,
        $controls.DirectoryDetailButton, $controls.DirectoryMembershipButton, $controls.DirectoryCompareButton,
        $controls.DirectoryReportButton, $controls.DiagnosticSnapshotButton, $controls.SupportBundleButton,
        $controls.DRACheckModuleButton, $controls.DRAInstallModuleButton,
        $controls.DRAQueryButton, $controls.DRACreateButton,
        $controls.DRAGroupMoveBrowseButton,
        $controls.DRAGroupMoveImportButton, $controls.DRAGroupMoveOfflineValidateButton,
        $controls.DRAGroupMoveOnlineValidateButton, $controls.DRAGroupMoveWhatIfButton,
        $controls.DRAGroupMoveExecuteButton, $controls.DRAGroupMoveRefreshOperationButton,
        $controls.OperationsRefreshButton, $controls.OperationsDetailButton,
        $controls.OperationsProgressButton, $controls.OperationsProgressHistoryButton,
        $controls.OperationsResultsButton,
        $controls.TaniumSaveServerButton, $controls.TaniumSearchButton, $controls.TaniumLoadSensorsButton,
        $controls.TaniumTestConnectionButton, $controls.TaniumForgetTokenButton,
        $controls.TaniumFindCertificatesButton, $controls.TaniumEndpointButton,
        $controls.TaniumInstalledApplicationsButton, $controls.TaniumGroupsButton,
        $controls.TaniumGroupMembershipButton, $controls.TaniumQuestionButton
    )

    # $runAction starts an action on the background worker and returns at once.
    # -Action      the work body. It runs in the worker, in the KNAT module scope, and sees
    #              only the -Variables passed to it plus $ActionPayload (a hashtable it can fill
    #              for -OnComplete). It must not touch $controls or $state.
    # -OnComplete  runs once on the window thread after the outcome is shown (also when showing
    #              it failed), with the outcome and -Context. Use it for state that depends on
    #              the result.
    # -NotCancellable  for actions that write or submit; Cancel and Esc are unavailable and the
    #              window cannot be closed until they finish.
    $actionTimer = New-Object Windows.Threading.DispatcherTimer
    $actionTimer.Interval = [TimeSpan]::FromMilliseconds(150)
    $setBusy = {
        param([bool]$Busy)
        foreach ($button in $actionButtons) { $button.IsEnabled = (-not $Busy) }
        $controls.ExportButton.IsEnabled = $false
        $controls.ClearButton.IsEnabled = (-not $Busy)
        $controls.ActionProgressBar.IsIndeterminate = $Busy
        $controls.ActionProgressBar.Visibility = if ($Busy) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        $controls.CancelActionButton.Visibility = if ($Busy -and $state.ActionCancellable) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        $controls.CancelActionButton.IsEnabled = ($Busy -and $state.ActionCancellable)
        $window.Cursor = if ($Busy) { [Windows.Input.Cursors]::AppStarting } else { $null }
        # The workspace tab that started the action shows a busy dot (ItemStatus "Running").
        if ($null -ne $state.BusyTab) {
            $state.BusyTab.ClearValue([Windows.Automation.AutomationProperties]::ItemStatusProperty)
            $state.BusyTab = $null
        }
        if ($Busy -and $null -ne $controls.WorkspaceTabControl.SelectedItem) {
            $state.BusyTab = $controls.WorkspaceTabControl.SelectedItem
            [Windows.Automation.AutomationProperties]::SetItemStatus($state.BusyTab, 'Running')
        }
        if (-not $Busy) {
            $controls.DRACreateButton.IsEnabled = ($draEnabled -and $controls.DRARequestTypeComboBox.Items.Count -gt 0)
            $controls.DRACheckModuleButton.IsEnabled = $draEnabled
            $controls.DRAInstallModuleButton.IsEnabled = $draInstallPromptAllowed
            $controls.DRAQueryButton.IsEnabled = $false
            if ($null -ne $state.DRAProvider) { & $updateDraProviderStatus -Provider $state.DRAProvider }
            & $refreshDraGroupMoveControls
            & $refreshOperationControls
            & $refreshTaniumControls
            & $refreshEndpointControls
            $controls.HealthReportButton.IsEnabled = ($state.LastHealthResults.Count -gt 0)
            $controls.ExportButton.IsEnabled = ($state.LastResults.Count -gt 0)
        }
    }
    # Shows an outcome, applies it, and always leaves the busy state. The run is marked finished
    # first, so a failure while showing the result cannot leave the window refusing new actions.
    # Showing and applying are guarded separately: OnComplete runs once even when showing the
    # result fails, because it holds state such as a submitted group-move batch. Every error is
    # reported in the status bar instead of escaping the WPF handler (an escaping error would
    # end ShowDialog and the whole session).
    $completeAction = {
        param([Parameter(Mandatory)][object]$Outcome)
        $actionTimer.Stop()
        $actionName = [string]$state.ActionName
        $onComplete = $state.ActionOnComplete
        $context = $state.ActionContext
        $startedAt = $state.ActionStartedAt
        $state.ActionRunning = $false
        $state.ActionOnComplete = $null
        $state.ActionContext = $null
        $state.CancelRequested = $false
        $state.ActionCount++
        $state.LastAction = $actionName
        try {
            $durationText = & $formatDuration (([datetimeoffset]::Now - $startedAt).TotalMilliseconds)
            $timeText = [datetime]::Now.ToString('HH:mm:ss')
            switch ([string]$Outcome.Status) {
                'Completed' {
                    $results = @($Outcome.Results)
                    $notice = [string]$Outcome.Notice
                    $summary = '{0}{1}{2} row(s){1}{3}{1}{4}' -f $actionName, $separator, $results.Count, $timeText, $durationText
                    if ($results.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($notice)) { $summary = "$summary$($separator)see notice" }
                    & $setResults -Value $results -DisplayRows @($Outcome.DisplayRows) -JsonText ([string]$Outcome.JsonText) -Summary $summary -Lead $actionName
                    $historyMessage = if ([string]::IsNullOrWhiteSpace($notice)) { 'Action completed.' } else { "Action completed. $notice" }
                    & $addHistory -Action $actionName -Status 'Completed' -RecordCount $results.Count -Message $historyMessage -Duration $durationText
                    $statusMessage = "$actionName completed with $($results.Count) result(s) in $durationText."
                    # A notice (warnings, truncation, incomplete results) marks the outcome Warn.
                    $completedTone = 'Ok'
                    if (-not [string]::IsNullOrWhiteSpace($notice)) {
                        $statusMessage = "$statusMessage $notice"
                        $completedTone = 'Warn'
                    }
                    & $writeStatus $statusMessage -Tone $completedTone -Lead $actionName
                }
                'Cancelled' {
                    $message = [string]$Outcome.ErrorMessage
                    & $addHistory -Action $actionName -Status 'Cancelled' -RecordCount 0 -Message $message -Duration $durationText
                    $statusMessage = "$actionName was cancelled after $durationText. The previous results are still shown."
                    if ($message -ne 'The action was cancelled.') { $statusMessage = "$statusMessage $message" }
                    & $writeStatus $statusMessage -Tone Warn -Lead $actionName
                }
                default {
                    $message = [string]$Outcome.ErrorMessage
                    # Outcomes built outside the worker (it could not start, it failed, or its
                    # result could not be read) carry no Results property.
                    $errorRows = @()
                    $resultsProperty = $Outcome.PSObject.Properties['Results']
                    if ($null -ne $resultsProperty -and $null -ne $resultsProperty.Value) {
                        $errorRows = @($resultsProperty.Value | Where-Object { $null -ne $_ })
                    }
                    if ($errorRows.Count -eq 0) {
                        $errorRows = @([pscustomobject]@{ Action = $actionName; Status = 'Failed'; ErrorType = 'KNAT.GuiWorker'; ErrorMessage = $message })
                    }
                    & $setResults -Value $errorRows -Summary ('{0}{1}failed{1}{2}' -f $actionName, $separator, $timeText) -Lead $actionName
                    $controls.ExportButton.IsEnabled = $false
                    $state.LastResults = @()
                    & $addHistory -Action $actionName -Status 'Failed' -RecordCount 0 -Message $message -Duration $durationText
                    & $writeStatus "$actionName failed: $message" -Tone Bad -Lead $actionName
                }
            }
        }
        catch {
            # Nothing is thrown from here, so OnComplete and the finally below always run.
            $showMessage = "$actionName finished, but the window could not show the result: $($_.Exception.Message)"
            try { & $writeStatus $showMessage -Tone Bad -Lead $actionName } catch { $null = $_ }
        }
        try {
            if ($null -ne $onComplete) {
                & $onComplete $Outcome $context
            }
        }
        catch {
            $applyMessage = "$actionName finished, but the window could not apply the result: $($_.Exception.Message)"
            try { & $writeStatus $applyMessage -Tone Bad -Lead $actionName } catch { $null = $_ }
        }
        finally {
            & $setBusy $false
        }
        # A follow-up action that OnComplete queued (the wait after a live question) starts
        # only now, after the busy state was left, so the finally above cannot release it.
        $chainedAction = $state['ChainedAction']
        if ($null -ne $chainedAction) {
            $state['ChainedAction'] = $null
            try {
                & $chainedAction
            }
            catch {
                $chainMessage = "$actionName finished, but the follow-up action could not start: $($_.Exception.Message)"
                try { & $writeStatus $chainMessage -Tone Bad -Lead $actionName } catch { $null = $_ }
            }
        }
    }
    $runAction = {
        param(
            [Parameter(Mandatory)][string]$ActionName,
            [Parameter(Mandatory)][scriptblock]$Action,
            [ValidateRange(0, 5000)][int]$DisplayLimit = 0,
            [AllowNull()][hashtable]$Variables,
            [AllowNull()][scriptblock]$OnComplete,
            [AllowNull()][hashtable]$Context,
            [switch]$NotCancellable
        )
        if ($state.ActionRunning) {
            & $writeStatus "$($state.ActionName) is still running. Wait for it to finish or cancel it first." -Lead ([string]$state.ActionName)
            return
        }
        & $clearAllInvalid
        $state.ActionRunning = $true
        $state.ActionName = $ActionName
        $state.ActionCancellable = (-not $NotCancellable)
        $state.ActionStartedAt = [datetimeoffset]::Now
        $state.ActionOnComplete = $OnComplete
        $state.ActionContext = $Context
        $state.ActionLastSecond = -1
        $state.CancelRequested = $false
        & $setBusy $true
        $firstUse = ($null -eq $state.Worker)
        $hint = if ($NotCancellable) { 'This action cannot be cancelled midway.' } else { 'Press Esc or Cancel to stop it.' }
        $preparing = if ($firstUse) { ' Preparing the background worker.' } else { '' }
        & $writeStatus "$ActionName is running. The window stays available. $hint$preparing" -Lead $ActionName
        try {
            if ($firstUse) {
                $state.Worker = New-KNATGuiActionWorker -ModuleManifestPath $moduleManifestPath
            }
            Start-KNATGuiAction -Worker $state.Worker -ActionName $ActionName -Work $Action -Variables $Variables -DisplayLimit $DisplayLimit
        }
        catch {
            $startMessage = $_.Exception.Message
            Close-KNATGuiActionWorker -Worker $state.Worker
            $state.Worker = $null
            & $completeAction ([pscustomobject]@{ ActionName = $ActionName; Status = 'Failed'; ErrorMessage = "The background worker could not start: $startMessage" })
            return
        }
        $actionTimer.Start()
    }
    $requestCancel = {
        if (-not $state.ActionRunning -or -not $state.ActionCancellable -or $state.CancelRequested) { return }
        $state.CancelRequested = $true
        $controls.CancelActionButton.IsEnabled = $false
        $null = Stop-KNATGuiAction -Worker $state.Worker
        & $writeStatus "Cancelling $($state.ActionName)..."
    }
    $actionTimer.Add_Tick({
        if (-not $state.ActionRunning -or $null -eq $state.Worker) {
            $actionTimer.Stop()
            return
        }
        $worker = $state.Worker
        if ($null -ne $worker.AsyncResult -and $worker.AsyncResult.IsCompleted) {
            $outcome = $null
            try {
                $outcome = Receive-KNATGuiAction -Worker $worker
            }
            catch {
                $outcome = [pscustomobject]@{ ActionName = $state.ActionName; Status = 'Failed'; ErrorMessage = "The background worker result could not be read: $($_.Exception.Message)" }
                Close-KNATGuiActionWorker -Worker $worker
                $state.Worker = $null
            }
            & $completeAction $outcome
            return
        }
        if ($state.CancelRequested -and $null -ne $worker.StopRequestedAt -and
            ([datetimeoffset]::Now - $worker.StopRequestedAt).TotalSeconds -ge 5) {
            # The pipeline did not stop (for example, a blocked remote call). Stop waiting,
            # release the worker in the background, and use a new worker next time.
            Close-KNATGuiActionWorker -Worker $worker
            $state.Worker = $null
            & $completeAction ([pscustomobject]@{ ActionName = $state.ActionName; Status = 'Cancelled'; ErrorMessage = 'The action did not stop within 5 seconds, so KNAT stopped waiting for it. A blocked remote call may still finish in the background; its result is discarded.' })
            return
        }
        $seconds = [int][Math]::Floor(([datetimeoffset]::Now - $state.ActionStartedAt).TotalSeconds)
        if ($seconds -ne $state.ActionLastSecond -and -not $state.CancelRequested) {
            $state.ActionLastSecond = $seconds
            if ($seconds -ge 1) {
                $hint = if ($state.ActionCancellable) { 'Press Esc or Cancel to stop it.' } else { 'This action cannot be cancelled midway.' }
                & $writeStatus "$($state.ActionName) is running ($seconds s). The window stays available. $hint" -Lead ([string]$state.ActionName)
            }
        }
    })
    $controls.CancelActionButton.Add_Click({ & $requestCancel })

    # ---- Endpoint page (0.23.0) -------------------------------------------------------------
    # Admin features (Remote PowerShell and every fix) need an admin account (a name ending in
    # one of Identity.administrativeAccountSuffixes) that runs KNAT elevated. The identity is
    # read once at startup; a failure to read it leaves the admin features off.
    $readIdentityFlag = {
        param([AllowNull()][object]$Identity, [Parameter(Mandatory)][string]$Name)
        if ($null -eq $Identity) { return $false }
        $property = $Identity.PSObject.Properties[$Name]
        return ($null -ne $property -and $property.Value -is [bool] -and $property.Value)
    }
    $identityContext = $null
    try { $identityContext = Get-KNATIdentityContext -Configuration $Configuration } catch { $identityContext = $null }
    $state.AdminAvailable = [bool](& $readIdentityFlag $identityContext 'AdministrativeFeaturesAvailable')
    $state.ElevationRecommended = [bool](& $readIdentityFlag $identityContext 'ElevationRecommended')
    $adminSuffixText = '.adw or .adf'
    $configuredSuffixes = @()
    if ($effectiveConfiguration.Identity -is [System.Collections.IDictionary]) {
        $configuredSuffixes = @($effectiveConfiguration.Identity['administrativeAccountSuffixes'] | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    }
    if ($configuredSuffixes.Count -gt 0) { $adminSuffixText = $configuredSuffixes -join ' or ' }

    $adminOnlyControls = @(
        $controls.EndpointPackageDeployButton, $controls.EndpointProfilePreviewButton, $controls.EndpointProfileRemoveButton,
        $controls.EndpointStorageScanButton,
        $controls.EndpointUninstallButton, $controls.EndpointKbInstallSelectedButton, $controls.EndpointKbInstallFileButton,
        $controls.EndpointScriptRunButton, $controls.EndpointCopyFileButton,
        $controls.EndpointToolsTileButton, $controls.EndpointRdpButton, $controls.EndpointCompMgmtButton,
        $controls.EndpointEventViewerButton, $controls.EndpointServicesConsoleButton, $controls.EndpointAdminShareButton,
        $controls.EndpointGpResultButton, $controls.EndpointBitLockerKeyButton,
        $controls.EndpointConsoleTileButton, $controls.EndpointPowerTileButton, $controls.EndpointPolicyTileButton,
        $controls.EndpointQuickFixTileButton, $controls.EndpointQuickDnsButton, $controls.EndpointQuickGroupPolicyButton,
        $controls.EndpointQuickPrintClearButton, $controls.EndpointQuickSpoolerButton,
        $controls.EndpointQuickMachinePolicyButton, $controls.EndpointQuickTaniumButton,
        $controls.EndpointRestartButton, $controls.EndpointShutdownButton, $controls.EndpointLogOffButton,
        $controls.EndpointGroupPolicyButton, $controls.EndpointCcmMachinePolicyButton,
        $controls.EndpointCcmHardwareInventoryButton, $controls.EndpointCcmSoftwareInventoryButton,
        $controls.EndpointCcmUpdateScanButton, $controls.EndpointCcmUpdateEvaluationButton,
        $controls.EndpointCcmApplicationEvaluationButton, $controls.EndpointTaniumRestartButton,
        $controls.EndpointServiceStartButton, $controls.EndpointServiceStopButton, $controls.EndpointServiceRestartButton,
        $controls.EndpointProcessEndButton, $controls.EndpointPrintClearButton, $controls.EndpointDnsFlushButton
    )
    if (-not $state.AdminAvailable) {
        $adminReason = if ($state.ElevationRecommended) {
            'Relaunch KNAT as administrator to use this.'
        }
        else {
            "Requires an admin account ($adminSuffixText) with KNAT run as administrator."
        }
        foreach ($adminControl in $adminOnlyControls) {
            $adminControl.ToolTip = $adminReason
            [Windows.Controls.ToolTipService]::SetShowOnDisabled($adminControl, $true)
        }
        $ui.EndpointAdminNoticeText.Text = if ($state.ElevationRecommended) {
            'KNAT is not running as administrator, so Remote PowerShell and the fixes are greyed out.'
        }
        else {
            "Remote PowerShell and the fixes need an admin account ($adminSuffixText). The read-only views work on this account."
        }
        $ui.EndpointAdminNotice.Visibility = [Windows.Visibility]::Visible
        if ($state.ElevationRecommended) { $controls.EndpointElevateButton.Visibility = [Windows.Visibility]::Visible }
    }
    # Runs after every action (from $setBusy) and at startup: admin-only controls stay off
    # without an admin session, and Log off needs a listed user.
    $refreshEndpointControls = {
        $idle = -not $state.ActionRunning
        foreach ($adminControl in $adminOnlyControls) { $adminControl.IsEnabled = ($idle -and $state.AdminAvailable) }
        $controls.EndpointLogOffButton.IsEnabled = ($idle -and $state.AdminAvailable -and $controls.EndpointSessionComboBox.Items.Count -gt 0)
        $controls.EndpointElevateButton.IsEnabled = $idle
    }

    # The page is a set of views: Home (the tiles) and one view per tile. Only one is visible.
    $endpointViews = [ordered]@{
        Home      = @{ Element = $ui.EndpointHomeView; Title = ''; Tile = $null; First = $controls.EndpointQuickFixTileButton }
        QuickFix  = @{ Element = $ui.EndpointQuickFixView; Title = 'Quick fixes'; Tile = $controls.EndpointQuickFixTileButton; First = $controls.EndpointQuickDnsButton }
        Power     = @{ Element = $ui.EndpointPowerView; Title = 'Restart / log off'; Tile = $controls.EndpointPowerTileButton; First = $controls.EndpointSessionsRefreshButton }
        Policy    = @{ Element = $ui.EndpointPolicyView; Title = 'Policy and client refresh'; Tile = $controls.EndpointPolicyTileButton; First = $controls.EndpointGroupPolicyButton }
        Software  = @{ Element = $ui.EndpointSoftwareView; Title = 'Software and updates'; Tile = $controls.EndpointSoftwareTileButton; First = $controls.EndpointSoftwareListButton }
        Inventory = @{ Element = $ui.EndpointInventoryView; Title = 'Inventory'; Tile = $controls.EndpointInventoryTileButton; First = $controls.EndpointInventoryKindComboBox }
        Health    = @{ Element = $ui.EndpointHealthView; Title = 'Health checks'; Tile = $controls.EndpointHealthTileButton; First = $controls.HealthAssessmentKindComboBox }
        Service   = @{ Element = $ui.EndpointServiceView; Title = 'Services'; Tile = $controls.EndpointServiceTileButton; First = $controls.EndpointServiceNameTextBox }
        Process   = @{ Element = $ui.EndpointProcessView; Title = 'Processes and printing'; Tile = $controls.EndpointProcessTileButton; First = $controls.EndpointProcessTextBox }
        Tools     = @{ Element = $ui.EndpointToolsView; Title = 'Remote tools'; Tile = $controls.EndpointToolsTileButton; First = $controls.EndpointRdpButton }
    }
    $showEndpointView = {
        param([Parameter(Mandatory)][string]$Name, [switch]$NoFocus)
        if (-not $endpointViews.Contains($Name)) { return }
        $previous = [string]$state.EndpointView
        foreach ($viewName in $endpointViews.Keys) {
            $endpointViews[$viewName].Element.Visibility = if ($viewName -eq $Name) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        }
        $ui.EndpointViewHeader.Visibility = if ($Name -eq 'Home') { [Windows.Visibility]::Collapsed } else { [Windows.Visibility]::Visible }
        $ui.EndpointViewTitleText.Text = [string]$endpointViews[$Name].Title
        $state.EndpointView = $Name
        if ($NoFocus) { return }
        # Into a view: its first control. Back home: the tile the view was opened from.
        $focusTarget = $endpointViews[$Name].First
        if ($Name -eq 'Home' -and $endpointViews.Contains($previous) -and $null -ne $endpointViews[$previous].Tile) {
            $focusTarget = $endpointViews[$previous].Tile
        }
        if ($null -ne $focusTarget -and $focusTarget.IsEnabled) { & $focusLater $focusTarget }
    }
    $controls.EndpointQuickFixTileButton.Add_Click({ & $showEndpointView 'QuickFix' })
    $controls.EndpointPowerTileButton.Add_Click({ & $showEndpointView 'Power' })
    $controls.EndpointPolicyTileButton.Add_Click({ & $showEndpointView 'Policy' })
    $controls.EndpointSoftwareTileButton.Add_Click({ & $showEndpointView 'Software' })
    $controls.EndpointInventoryTileButton.Add_Click({ & $showEndpointView 'Inventory' })
    $controls.EndpointHealthTileButton.Add_Click({ & $showEndpointView 'Health' })
    $controls.EndpointServiceTileButton.Add_Click({ & $showEndpointView 'Service' })
    $controls.EndpointProcessTileButton.Add_Click({ & $showEndpointView 'Process' })
    $controls.EndpointToolsTileButton.Add_Click({ & $showEndpointView 'Tools' })
    $controls.EndpointBackButton.Add_Click({ & $showEndpointView 'Home' })

    # Gauges: uptime and signed-in users of the connected computer, then the row count and the
    # most common status values of the result on show. Ring colours follow the chart series.
    $statusToneWords = @{
        Ok   = @('Running', 'Completed', 'OK', 'Available', 'Healthy', 'Succeeded', 'Success', 'Passed', 'Found', 'Online', 'Active', 'Responded', 'True')
        Warn = @('StopPending', 'StartPending', 'ContinuePending', 'PausePending', 'Stop Pending', 'Start Pending', 'Pending', 'Warning',
                 'AttentionRequired', 'Rejected', 'Incomplete', 'CompletedWithErrors', 'Interrupted', 'CancellationRequested', 'Cancelling',
                 'SucceededWithWarnings', 'Disconnected', 'Paused', 'NoResponse', 'Cancelled')
        Bad  = @('Failed', 'Critical', 'Error', 'Stopped', 'NotFound', 'AccessDenied', 'TimedOut', 'Offline', 'False')
    }
    $getStatusTone = {
        param([AllowNull()][string]$Word)
        foreach ($toneName in @('Ok', 'Warn', 'Bad')) {
            if ($statusToneWords[$toneName] -contains $Word) { return $toneName }
        }
        return ''
    }
    $newGauge = {
        param([string]$Label, [string]$Value, [string]$Tone, [int]$Series, [double]$Fraction)
        $bounded = [Math]::Max(0.0, [Math]::Min(1.0, $Fraction))
        # The ring is an ellipse 48 wide with a 5 px stroke: 27.018 stroke widths around.
        [pscustomobject]@{
            Label  = $Label
            Value  = $Value
            Tone   = $Tone
            Series = $Series
            Dash   = ('{0} 100' -f (27.018 * $bounded).ToString('0.###', [Globalization.CultureInfo]::InvariantCulture))
            HasArc = ($bounded -gt 0)
        }
    }
    # The column a result is grouped and counted by: the first of these that the rows have with
    # 2 to 8 different values. A column where every row has the same value says nothing, so it
    # is skipped (services all have Status OK; their State is what differs).
    $getStatusColumn = {
        param([AllowNull()][object[]]$Rows)
        $rowList = @($Rows | Where-Object { $null -ne $_ })
        if ($rowList.Count -lt 2) { return $null }
        foreach ($candidate in @('Status', 'State', 'Severity', 'IsMember', 'Result')) {
            if ($null -eq $rowList[0].PSObject.Properties[$candidate]) { continue }
            $values = @($rowList | ForEach-Object { [string]$_.$candidate } | Select-Object -Unique)
            if ($values.Count -ge 2 -and $values.Count -le 8) { return $candidate }
        }
        return $null
    }
    $updateGauges = {
        $gauges = New-Object 'System.Collections.Generic.List[object]'
        $overview = $state.EndpointOverview
        $onEndpointTab = [object]::ReferenceEquals($controls.WorkspaceTabControl.SelectedItem, $ui.EndpointWorkspaceTabItem)
        if ($onEndpointTab -and $null -ne $overview) {
            $uptimeDays = 0.0
            if ($overview.Uptime -is [timespan]) { $uptimeDays = $overview.Uptime.TotalDays }
            $uptimeTone = if ($uptimeDays -ge 14) { 'Warn' } else { 'Accent' }
            $uptimeText = [string]$overview.UptimeText
            if ([string]::IsNullOrWhiteSpace($uptimeText)) { $uptimeText = 'Unknown' }
            $gauges.Add((& $newGauge 'Uptime' $uptimeText $uptimeTone 1 ($uptimeDays / 30.0)))
            $signedIn = [int]$overview.SignedInCount
            $signedInTone = if ($signedIn -gt 0) { 'Ok' } else { '' }
            $gauges.Add((& $newGauge 'Signed in' ([string]$signedIn) $signedInTone 2 $(if ($signedIn -gt 0) { 1.0 } else { 0.0 })))
        }
        $rows = @($state.LastDisplayRows)
        if ($rows.Count -gt 0) {
            $gauges.Add((& $newGauge 'Rows' ([string]$rows.Count) 'Accent' 1 1.0))
            $statusColumn = [string]$state.LastStatusColumn
            if (-not [string]::IsNullOrEmpty($statusColumn)) {
                $series = 2
                $room = 5 - $gauges.Count
                foreach ($group in @($rows | Group-Object -Property { [string]$_.$statusColumn } | Sort-Object -Property Count -Descending | Select-Object -First ([Math]::Max(0, $room)))) {
                    $word = [string]$group.Name
                    if ([string]::IsNullOrEmpty($word)) { $word = '(blank)' }
                    $gauges.Add((& $newGauge $word ([string]$group.Count) (& $getStatusTone $word) $series ($group.Count / [double]$rows.Count)))
                    $series = if ($series -ge 4) { 2 } else { $series + 1 }
                }
            }
        }
        $ui.GaugeItemsControl.ItemsSource = $gauges.ToArray()
    }
    $controls.WorkspaceTabControl.Add_SelectionChanged({
        if ([object]::ReferenceEquals($args[1].OriginalSource, $controls.WorkspaceTabControl)) { & $updateGauges }
    })

    # Shows what Connect found: state, who is signed in (with the Active Directory name), the
    # system, and the uptime gauge. A failed Connect shows the computer as not reached.
    $describeSession = {
        param([Parameter(Mandatory)][object]$Session)
        # Each value is read through PSObject.Properties: a session row may lack one of them.
        $read = {
            param([string]$Name)
            $property = $Session.PSObject.Properties[$Name]
            if ($null -eq $property -or $null -eq $property.Value) { return '' }
            return ([string]$property.Value).Trim()
        }
        $userName = & $read 'UserName'
        $directoryName = & $read 'DisplayName'
        $title = & $read 'Title'
        # The Active Directory display name, then the title when the name does not already say it.
        if ($title -ne '' -and $directoryName.IndexOf($title, [StringComparison]::OrdinalIgnoreCase) -lt 0) {
            $directoryName = if ($directoryName -eq '') { $title } else { '{0}, {1}' -f $directoryName, $title }
        }
        $label = if ($directoryName -eq '') { $userName } else { '{0} ({1})' -f $userName, $directoryName }
        $sessionState = & $read 'State'
        if (-not [string]::IsNullOrWhiteSpace($sessionState)) { $label = '{0} - {1}' -f $label, $sessionState }
        return $label
    }
    $applySessions = {
        param([AllowNull()][object[]]$Sessions)
        $sessionItems = @(foreach ($session in @($Sessions | Where-Object { $null -ne $_ })) {
            [pscustomobject]@{ Label = (& $describeSession $session); SessionId = $session.SessionId; UserName = [string]$session.UserName }
        })
        $controls.EndpointSessionComboBox.ItemsSource = $sessionItems
        if ($sessionItems.Count -gt 0) { $controls.EndpointSessionComboBox.SelectedIndex = 0 }
        & $refreshEndpointControls
        return $sessionItems
    }
    $setEndpointState = {
        param([string]$Text, [string]$Tone)
        $ui.EndpointStateText.Text = $Text
        $brushKey = switch ($Tone) { 'Ok' { 'OkBrush' } 'Warn' { 'WarnBrush' } 'Bad' { 'BadBrush' } default { 'FaintBrush' } }
        $ui.EndpointStateDot.SetResourceReference([Windows.Shapes.Shape]::FillProperty, $brushKey)
    }
    $applyEndpointOverview = {
        param([Parameter(Mandatory)][object]$Outcome, [AllowNull()][hashtable]$Context)
        $targetName = if ($null -ne $Context) { [string]$Context['Target'] } else { '' }
        $overview = $null
        if ([string]$Outcome.Status -eq 'Completed') {
            foreach ($rawResult in @($Outcome.RawResults)) {
                if ($null -eq $rawResult) { continue }
                $dataProperty = $rawResult.PSObject.Properties['Data']
                $succeededProperty = $rawResult.PSObject.Properties['Succeeded']
                if ($null -ne $dataProperty -and $null -ne $dataProperty.Value -and ($null -eq $succeededProperty -or [bool]$succeededProperty.Value)) {
                    $overview = $dataProperty.Value
                    break
                }
            }
        }
        $reachable = ($null -ne $overview -and ($null -eq $overview.PSObject.Properties['Reachable'] -or [bool]$overview.Reachable))
        if (-not $reachable) {
            $state.EndpointOverview = $null
            & $setEndpointState ('{0} was not reached' -f $targetName) 'Bad'
            $ui.EndpointUserText.Text = 'Check the name and that the computer is on the network.'
            $ui.EndpointUserText.ToolTip = $null
            $ui.EndpointSystemText.Text = ''
            $null = & $applySessions @()
            & $updateGauges
            # Tanium may still know a computer that is off or off the network.
            & $queueEndpointTaniumLookup $targetName
            return
        }
        $state.EndpointOverview = $overview
        $computerName = [string]$overview.ComputerName
        if ([string]::IsNullOrWhiteSpace($computerName)) { $computerName = $targetName }
        & $setEndpointState ('{0} is online' -f $computerName) 'Ok'
        $sessionItems = @(& $applySessions @($overview.SignedInUsers))
        $ui.EndpointUserText.Text = if ($sessionItems.Count -eq 0) {
            'Nobody is signed in.'
        }
        elseif ($sessionItems.Count -eq 1) {
            'Signed in: {0}' -f $sessionItems[0].Label
        }
        else {
            'Signed in: {0} and {1} more' -f $sessionItems[0].Label, ($sessionItems.Count - 1)
        }
        $ui.EndpointUserText.ToolTip = (@($sessionItems | ForEach-Object { $_.Label }) -join "`n")
        $systemParts = New-Object 'System.Collections.Generic.List[string]'
        foreach ($systemValue in @([string]$overview.OperatingSystem, [string]$overview.Model)) {
            if (-not [string]::IsNullOrWhiteSpace($systemValue)) { $systemParts.Add($systemValue.Trim()) }
        }
        if ($overview.PendingRestart -is [bool] -and $overview.PendingRestart) { $systemParts.Add('restart pending') }
        $ui.EndpointSystemText.Text = $systemParts.ToArray() -join $separator
        & $updateGauges
    }
    $controls.EndpointConnectButton.Add_Click({
        $target = & $prepareInput 'Connect' { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        & $setEndpointState ('Connecting to {0}...' -f $target) ''
        & $runAction 'Connect' {
            @(Get-KNATEndpointOverview -InputObject @($target))
        } -Variables @{ target = $target } -Context @{ Target = $target } -OnComplete {
            param($Outcome, $Context)
            & $applyEndpointOverview $Outcome $Context
        }
    })
    # A changed target is a different computer: what Connect showed no longer applies.
    $controls.TargetTextBox.Add_TextChanged({
        if ($null -eq $state.EndpointOverview -and [string]$ui.EndpointStateText.Text -eq 'Not connected') { return }
        $state.EndpointOverview = $null
        & $setEndpointState 'Not connected' ''
        $ui.EndpointUserText.Text = 'Press Enter or Connect to see who is signed in.'
        $ui.EndpointUserText.ToolTip = $null
        $ui.EndpointSystemText.Text = ''
        $null = & $applySessions @()
        & $updateGauges
    })
    $controls.EndpointSessionsRefreshButton.Add_Click({
        $target = & $prepareInput 'Signed-in users' { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        & $runAction 'Signed-in users' {
            $report = Get-KNATSignedInUser -ComputerName $target
            $ActionPayload['Sessions'] = @($report.Sessions)
            @($report.Sessions)
        } -Variables @{ target = $target } -OnComplete {
            param($Outcome, $Context)
            if ([string]$Outcome.Status -ne 'Completed') { return }
            $payloadProperty = $Outcome.PSObject.Properties['Payload']
            $sessions = @()
            if ($null -ne $payloadProperty -and $payloadProperty.Value -is [hashtable] -and $payloadProperty.Value.ContainsKey('Sessions')) {
                $sessions = @($payloadProperty.Value['Sessions'])
            }
            $null = & $applySessions $sessions
        }
    })

    # Read-only shortcuts on the tile pages run the existing inventory and assessment actions
    # with the view chosen for the operator.
    $selectComboTag = {
        param([Parameter(Mandatory)][object]$ComboBox, [Parameter(Mandatory)][string]$Tag)
        foreach ($comboItem in $ComboBox.Items) {
            if ([string]$comboItem.Tag -eq $Tag) { $ComboBox.SelectedItem = $comboItem; return $true }
        }
        return $false
    }
    $pressButton = {
        param([Parameter(Mandatory)][object]$Button)
        if ($Button.IsEnabled) { $Button.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
    }
    $runInventoryKind = {
        param([Parameter(Mandatory)][string]$Kind, [AllowNull()][string]$Filter)
        if ($state.ActionRunning) { return }
        if (-not (& $selectComboTag $controls.EndpointInventoryKindComboBox $Kind)) { return }
        if ($null -ne $Filter) { $controls.EndpointFilterTextBox.Text = $Filter }
        & $pressButton $controls.EndpointInventoryButton
    }
    $controls.EndpointSoftwareListButton.Add_Click({ & $runInventoryKind 'InstalledSoftware' $null })
    $controls.EndpointPendingRestartButton.Add_Click({ & $runInventoryKind 'PendingRestart' $null })
    $controls.EndpointUpdateEventsButton.Add_Click({ & $runInventoryKind 'WindowsUpdateEvent' '' })
    $controls.EndpointUpdateStatusButton.Add_Click({
        if ($state.ActionRunning) { return }
        if (& $selectComboTag $controls.HealthAssessmentKindComboBox 'WindowsUpdate') { & $pressButton $controls.HealthAssessmentButton }
    })
    $controls.EndpointServiceListButton.Add_Click({ & $runInventoryKind 'Service' ([string]$controls.EndpointServiceNameTextBox.Text).Trim() })
    $controls.EndpointPrinterListButton.Add_Click({ & $runInventoryKind 'PrintJob' '' })
    $controls.EndpointProcessListButton.Add_Click({
        # A number is a process ID, which the inventory filter does not take, so list every process.
        $processText = ([string]$controls.EndpointProcessTextBox.Text).Trim()
        $processId = 0
        if ([int]::TryParse($processText, [ref]$processId)) { $processText = '' }
        & $runInventoryKind 'Process' $processText
    })

    # Fixes. Every fix runs Invoke-KNATEndpointAction in the worker and cannot be cancelled.
    # A disruptive fix (restart, shut down, log off, end process) first reads who is signed in:
    # with nobody signed in it goes ahead; otherwise the operator sees the users and decides.
    $endpointActionCatalog = @{}
    foreach ($definition in @(Get-KNATEndpointActionDefinition)) { $endpointActionCatalog[[string]$definition.Name] = $definition }
    $startEndpointAction = {
        param([Parameter(Mandatory)][hashtable]$Request)
        $actionLabel = [string]$Request['Label']
        & $runAction $actionLabel {
            $parameters = @{
                ComputerName = $request['Target']
                Action       = $request['Action']
                Force        = $true
                Confirm      = $false
            }
            foreach ($optional in @('Name', 'SessionId', 'ProcessId')) {
                if ($request.ContainsKey($optional) -and $null -ne $request[$optional]) { $parameters[$optional] = $request[$optional] }
            }
            @(Invoke-KNATEndpointAction @parameters)
        } -Variables @{ request = $Request } -NotCancellable
    }
    $startPendingEndpointAction = {
        $pendingRequest = $state.EndpointPendingRequest
        $state.EndpointPendingRequest = $null
        if ($null -ne $pendingRequest) { & $startEndpointAction $pendingRequest }
    }
    $getEndpointConfirmationText = {
        param([Parameter(Mandatory)][hashtable]$Request, [AllowNull()][object[]]$Sessions, [bool]$CheckFailed)
        $lines = New-Object 'System.Collections.Generic.List[string]'
        $lines.Add(('{0} on {1}?' -f [string]$Request['Label'], [string]$Request['Target']))
        $lines.Add('')
        if ($CheckFailed) {
            $lines.Add('KNAT could not tell whether anyone is signed in, so someone may be.')
        }
        elseif (@($Sessions).Count -eq 0) {
            $lines.Add('Nobody else was found signed in.')
        }
        else {
            $lines.Add('Signed in on this computer:')
            foreach ($session in @($Sessions)) { $lines.Add(('  {0}' -f (& $describeSession $session))) }
        }
        $lines.Add('')
        $lines.Add('They may lose unsaved work. This cannot be cancelled once it starts.')
        return ($lines.ToArray() -join [Environment]::NewLine)
    }
    # The question shown before a disruptive fix. Its default answer is No.
    $askEndpointConfirmation = {
        param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][string]$Title)
        $answer = [Windows.MessageBox]::Show(
            $window, $Text, $Title, [Windows.MessageBoxButton]::YesNo, [Windows.MessageBoxImage]::Warning, [Windows.MessageBoxResult]::No)
        return ($answer -eq [Windows.MessageBoxResult]::Yes)
    }
    # Runs when the signed-in check of a disruptive fix has finished. Nobody signed in: the fix
    # is queued without a question. Somebody signed in, a check that could not tell, or a log
    # off: the operator is asked first. A cancelled check starts nothing.
    $continueEndpointFix = {
        param([Parameter(Mandatory)][object]$Outcome, [Parameter(Mandatory)][hashtable]$Context)
        $pendingRequest = $Context['Request']
        if ([string]$Outcome.Status -eq 'Cancelled') { return }
        $sessions = @()
        $checkFailed = ([string]$Outcome.Status -ne 'Completed')
        $payloadProperty = $Outcome.PSObject.Properties['Payload']
        if (-not $checkFailed -and $null -ne $payloadProperty -and $payloadProperty.Value -is [hashtable]) {
            if ($payloadProperty.Value.ContainsKey('Sessions')) { $sessions = @($payloadProperty.Value['Sessions'] | Where-Object { $null -ne $_ }) }
            if ($payloadProperty.Value.ContainsKey('Reachable') -and -not [bool]$payloadProperty.Value['Reachable']) { $checkFailed = $true }
        }
        if (-not $checkFailed) { $null = & $applySessions $sessions }
        if ($checkFailed -or $sessions.Count -gt 0 -or [bool]$Context['AlwaysConfirm']) {
            $question = & $getEndpointConfirmationText $pendingRequest $sessions $checkFailed
            if (-not (& $askEndpointConfirmation $question ([string]$pendingRequest['Label']))) {
                & $writeStatus ('{0} was not started.' -f [string]$pendingRequest['Label']) -Lead ([string]$pendingRequest['Label'])
                return
            }
        }
        # The fix starts after the busy state is left (see $completeAction).
        $state.EndpointPendingRequest = $pendingRequest
        $state.ChainedAction = $startPendingEndpointAction
    }
    $runEndpointFix = {
        param([Parameter(Mandatory)][string]$Action, [Parameter(Mandatory)][string]$Label, [hashtable]$Extra, [switch]$AlwaysConfirm)
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $target = & $prepareInput $Label { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        $request = @{ Target = $target; Action = $Action; Label = $Label }
        if ($null -ne $Extra) { foreach ($extraKey in $Extra.Keys) { $request[$extraKey] = $Extra[$extraKey] } }
        $definition = $endpointActionCatalog[$Action]
        $disruptive = ($null -ne $definition -and [bool]$definition.Disruptive)
        if (-not $disruptive) {
            & $startEndpointAction $request
            return
        }
        & $runAction ('Check who is signed in on {0}' -f $target) {
            $report = Get-KNATSignedInUser -ComputerName $target
            $ActionPayload['Sessions'] = @($report.Sessions)
            $ActionPayload['Reachable'] = ($null -eq $report.PSObject.Properties['Reachable'] -or [bool]$report.Reachable)
            @($report.Sessions)
        } -Variables @{ target = $target } -Context @{ Request = $request; AlwaysConfirm = [bool]$AlwaysConfirm } -OnComplete {
            param($Outcome, $Context)
            & $continueEndpointFix $Outcome $Context
        }
    }
    $getServiceName = {
        $serviceName = ([string]$controls.EndpointServiceNameTextBox.Text).Trim()
        if ([string]::IsNullOrWhiteSpace($serviceName)) { & $failInput $controls.EndpointServiceNameTextBox 'Enter the service name, for example Spooler.' }
        if ($serviceName.Length -gt 256 -or $serviceName -match '[\\/\[\]:;|=,+*?<>"]') {
            & $failInput $controls.EndpointServiceNameTextBox 'Enter the short service name, such as Spooler, without wildcards.'
        }
        return $serviceName
    }
    $runServiceFix = {
        param([Parameter(Mandatory)][string]$Action, [Parameter(Mandatory)][string]$Verb)
        $serviceName = & $prepareInput "$Verb service" { & $getServiceName }
        if ($null -eq $serviceName) { return }
        & $runEndpointFix -Action $Action -Label ('{0} service {1}' -f $Verb, $serviceName) -Extra @{ Name = $serviceName }
    }
    $controls.EndpointServiceStartButton.Add_Click({ & $runServiceFix 'StartService' 'Start' })
    $controls.EndpointServiceStopButton.Add_Click({ & $runServiceFix 'StopService' 'Stop' })
    $controls.EndpointServiceRestartButton.Add_Click({ & $runServiceFix 'RestartService' 'Restart' })
    $controls.EndpointRestartButton.Add_Click({ & $runEndpointFix -Action 'RestartComputer' -Label 'Restart computer' })
    $controls.EndpointShutdownButton.Add_Click({ & $runEndpointFix -Action 'ShutDownComputer' -Label 'Shut down computer' })
    $controls.EndpointLogOffButton.Add_Click({
        $sessionRequest = & $prepareInput 'Log off user' {
            $selectedSession = $controls.EndpointSessionComboBox.SelectedItem
            if ($null -eq $selectedSession) {
                & $failInput $controls.EndpointSessionComboBox 'Refresh the users and choose who to log off.'
            }
            $sessionId = 0
            if ($null -eq $selectedSession.SessionId -or -not [int]::TryParse([string]$selectedSession.SessionId, [ref]$sessionId) -or $sessionId -lt 1) {
                & $failInput $controls.EndpointSessionComboBox 'This session has no ID that can be logged off. Refresh the users and choose again.'
            }
            [pscustomobject]@{ SessionId = $sessionId; UserName = [string]$selectedSession.UserName }
        }
        if ($null -eq $sessionRequest) { return }
        & $runEndpointFix -Action 'LogOffSession' -Label ('Log off {0}' -f $sessionRequest.UserName) -Extra @{ SessionId = [int]$sessionRequest.SessionId } -AlwaysConfirm
    })
    $controls.EndpointProcessEndButton.Add_Click({
        $processText = & $prepareInput 'End process' {
            $typed = ([string]$controls.EndpointProcessTextBox.Text).Trim()
            if ([string]::IsNullOrWhiteSpace($typed)) { & $failInput $controls.EndpointProcessTextBox 'Enter a process name such as notepad.exe, or a process ID.' }
            if ($typed.Length -gt 260 -or $typed -match '[\\/:*?"<>|]') { & $failInput $controls.EndpointProcessTextBox 'Enter an image name such as notepad.exe, or a process ID.' }
            $typed
        }
        if ($null -eq $processText) { return }
        $processId = 0
        if ([int]::TryParse($processText, [ref]$processId)) {
            & $runEndpointFix -Action 'StopProcess' -Label ('End process {0}' -f $processId) -Extra @{ ProcessId = $processId }
        }
        else {
            & $runEndpointFix -Action 'StopProcess' -Label ('End process {0}' -f $processText) -Extra @{ Name = $processText }
        }
    })
    $controls.EndpointPrintClearButton.Add_Click({ & $runEndpointFix -Action 'ClearPrintQueue' -Label 'Clear print queue' })
    $controls.EndpointDnsFlushButton.Add_Click({ & $runEndpointFix -Action 'ClearDnsCache' -Label 'Flush DNS cache' })
    $controls.EndpointGroupPolicyButton.Add_Click({ & $runEndpointFix -Action 'UpdateGroupPolicy' -Label 'Update Group Policy' })
    $controls.EndpointCcmMachinePolicyButton.Add_Click({ & $runEndpointFix -Action 'ConfigMgrMachinePolicy' -Label 'ConfigMgr machine policy' })
    $controls.EndpointCcmHardwareInventoryButton.Add_Click({ & $runEndpointFix -Action 'ConfigMgrHardwareInventory' -Label 'ConfigMgr hardware inventory' })
    $controls.EndpointCcmSoftwareInventoryButton.Add_Click({ & $runEndpointFix -Action 'ConfigMgrSoftwareInventory' -Label 'ConfigMgr software inventory' })
    $controls.EndpointCcmUpdateScanButton.Add_Click({ & $runEndpointFix -Action 'ConfigMgrSoftwareUpdateScan' -Label 'ConfigMgr update scan' })
    $controls.EndpointCcmUpdateEvaluationButton.Add_Click({ & $runEndpointFix -Action 'ConfigMgrSoftwareUpdateEvaluation' -Label 'ConfigMgr update deployment evaluation' })
    $controls.EndpointCcmApplicationEvaluationButton.Add_Click({ & $runEndpointFix -Action 'ConfigMgrApplicationEvaluation' -Label 'ConfigMgr application evaluation' })
    $controls.EndpointTaniumRestartButton.Add_Click({ & $runEndpointFix -Action 'RestartTaniumClient' -Label 'Restart Tanium client' })
    # Quick fixes: the same actions as the buttons in their own views.
    $controls.EndpointQuickDnsButton.Add_Click({ & $runEndpointFix -Action 'ClearDnsCache' -Label 'Flush DNS cache' })
    $controls.EndpointQuickGroupPolicyButton.Add_Click({ & $runEndpointFix -Action 'UpdateGroupPolicy' -Label 'Update Group Policy' })
    $controls.EndpointQuickPrintClearButton.Add_Click({ & $runEndpointFix -Action 'ClearPrintQueue' -Label 'Clear print queue' })
    $controls.EndpointQuickSpoolerButton.Add_Click({ & $runEndpointFix -Action 'RestartService' -Label 'Restart print spooler' -Extra @{ Name = 'Spooler' } })
    $controls.EndpointQuickMachinePolicyButton.Add_Click({ & $runEndpointFix -Action 'ConfigMgrMachinePolicy' -Label 'ConfigMgr machine policy' })
    $controls.EndpointQuickTaniumButton.Add_Click({ & $runEndpointFix -Action 'RestartTaniumClient' -Label 'Restart Tanium client' })

    # Remote PowerShell opens a separate console window connected to the computer. It starts on
    # the window thread: nothing is queried, so there is no wait.
    $controls.EndpointConsoleTileButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $target = & $prepareInput 'Remote PowerShell' { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        try {
            $console = Start-KNATRemoteConsole -ComputerName $target -Configuration $Configuration -PassThru -Confirm:$false
            $state.ActionCount++
            $state.LastAction = 'Remote PowerShell'
            & $addHistory -Action 'Remote PowerShell' -Status 'Started' -RecordCount 1 -Message ('Opened a PowerShell window for {0}.' -f $target)
            & $writeStatus ('Remote PowerShell opened a console window for {0}.' -f $target) -Tone Ok -Lead 'Remote PowerShell'
            $null = $console
        }
        catch {
            & $addHistory -Action 'Remote PowerShell' -Status 'Failed' -RecordCount 0 -Message $_.Exception.Message
            & $writeStatus ('Remote PowerShell failed: {0}' -f $_.Exception.Message) -Tone Bad -Lead 'Remote PowerShell'
        }
    })

    # Remote tools: Windows tools that open in their own window, started on the window thread
    # like Remote PowerShell. The GPResult report and the recovery keys run in the background.
    $openRemoteTool = {
        param([Parameter(Mandatory)][string]$Tool, [Parameter(Mandatory)][string]$Label)
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $target = & $prepareInput $Label { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        try {
            $null = Start-KNATRemoteTool -ComputerName $target -Tool $Tool -Configuration $Configuration -Confirm:$false
            $state.ActionCount++
            $state.LastAction = $Label
            & $addHistory -Action $Label -Status 'Started' -RecordCount 1 -Message ('Opened {0} for {1}.' -f $Label, $target)
            & $writeStatus ('{0} opened for {1}.' -f $Label, $target) -Tone Ok -Lead $Label
        }
        catch {
            & $addHistory -Action $Label -Status 'Failed' -RecordCount 0 -Message $_.Exception.Message
            & $writeStatus ('{0} failed: {1}' -f $Label, $_.Exception.Message) -Tone Bad -Lead $Label
        }
    }
    $controls.EndpointRdpButton.Add_Click({ & $openRemoteTool 'RemoteDesktop' 'Remote Desktop' })
    $controls.EndpointCompMgmtButton.Add_Click({ & $openRemoteTool 'ComputerManagement' 'Computer Management' })
    $controls.EndpointEventViewerButton.Add_Click({ & $openRemoteTool 'EventViewer' 'Event Viewer' })
    $controls.EndpointServicesConsoleButton.Add_Click({ & $openRemoteTool 'Services' 'Services console' })
    $controls.EndpointAdminShareButton.Add_Click({ & $openRemoteTool 'AdminShare' 'C$ share' })
    $controls.EndpointGpResultButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $target = & $prepareInput 'Group Policy report' { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        & $runAction 'Group Policy report' {
            $report = Export-KNATGroupPolicyReport -ComputerName $target -Configuration $Configuration
            if ($report.Succeeded) { Invoke-Item -LiteralPath $report.Path }
            @($report)
        } -Variables @{ target = $target; Configuration = $Configuration }
    })
    $controls.EndpointBitLockerKeyButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $target = & $prepareInput 'BitLocker recovery key' { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        & $runAction 'BitLocker recovery key' {
            @(Get-KNATBitLockerRecoveryKey -ComputerName $target -Configuration $Configuration)
        } -Variables @{ target = $target; Configuration = $Configuration }
    })

    # Software and updates: uninstall, catalog search, and update install. Each change asks first.
    $selectedResultValue = {
        param([Parameter(Mandatory)][string]$Name)
        $item = $controls.ResultDataGrid.SelectedItem
        if ($null -eq $item -or $null -eq $item.PSObject.Properties[$Name]) { return $null }
        $value = [string]$item.PSObject.Properties[$Name].Value
        if ([string]::IsNullOrWhiteSpace($value)) { return $null }
        return $value.Trim()
    }
    $controls.EndpointUninstallButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $request = & $prepareInput 'Uninstall software' {
            $target = & $getTarget
            $programText = ([string]$controls.EndpointUninstallNameTextBox.Text).Trim()
            if ([string]::IsNullOrWhiteSpace($programText)) {
                $programText = & $selectedResultValue 'ProductCode'
                if ([string]::IsNullOrWhiteSpace($programText)) { $programText = & $selectedResultValue 'DisplayName' }
                if (-not [string]::IsNullOrWhiteSpace($programText)) { $controls.EndpointUninstallNameTextBox.Text = $programText }
            }
            if ([string]::IsNullOrWhiteSpace($programText)) {
                & $failInput $controls.EndpointUninstallNameTextBox 'Enter the program''s exact name or product code, or select it in the Installed software results.'
            }
            [pscustomobject]@{ Target = $target; Program = $programText; IsProductCode = ($programText -match '^\{[0-9A-Fa-f-]{36}\}$') }
        }
        if ($null -eq $request) { return }
        $question = 'Uninstall {0} from {1}?{2}{2}It is removed silently and the computer is not restarted. The signed-in user is not asked.' -f $request.Program, $request.Target, [Environment]::NewLine
        if (-not (& $askEndpointConfirmation $question 'Uninstall software')) { return }
        & $rememberTarget $request.Target
        & $runAction ('Uninstall {0}' -f $request.Program) {
            if ($request.IsProductCode) { @(Uninstall-KNATSoftware -ComputerName $request.Target -ProductCode $request.Program -Configuration $Configuration -Confirm:$false) }
            else { @(Uninstall-KNATSoftware -ComputerName $request.Target -DisplayName $request.Program -Configuration $Configuration -Confirm:$false) }
        } -Variables @{ request = $request; Configuration = $Configuration } -NotCancellable
    })
    $controls.EndpointKbSearchButton.Add_Click({
        $kb = & $prepareInput 'Find update' {
            $kbText = ([string]$controls.EndpointKbTextBox.Text).Trim()
            if ($kbText -notmatch '^(?i)(KB)?\d{6,8}$') { & $failInput $controls.EndpointKbTextBox 'Enter a KB number, for example KB5034441.' }
            $kbText
        }
        if ($null -eq $kb) { return }
        & $runAction ('Find {0} in the Update Catalog' -f $kb) {
            @(Find-KNATUpdateCatalog -KB $kb)
        } -Variables @{ kb = $kb }
    })
    $installUpdate = {
        param([Parameter(Mandatory)][string]$Target, [string]$PackagePath, [string]$UpdateId, [Parameter(Mandatory)][string]$Label)
        $question = 'Install {0} on {1}?{2}{2}It installs silently and the computer is not restarted; the result says when a restart is needed.' -f $Label, $Target, [Environment]::NewLine
        if (-not (& $askEndpointConfirmation $question 'Install update')) { return }
        & $rememberTarget $Target
        & $runAction ('Install {0}' -f $Label) {
            $packages = if (-not [string]::IsNullOrWhiteSpace($packagePath)) { @($packagePath) }
            else { @(Save-KNATUpdateCatalogFile -UpdateId $updateId | ForEach-Object { $_.Path }) }
            foreach ($package in $packages) {
                Install-KNATUpdatePackage -ComputerName $target -Path $package -Configuration $Configuration -Confirm:$false
            }
        } -Variables @{ target = $Target; packagePath = $PackagePath; updateId = $UpdateId; Configuration = $Configuration } -NotCancellable
    }
    $controls.EndpointKbInstallSelectedButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $request = & $prepareInput 'Install selected update' {
            $target = & $getTarget
            $updateId = & $selectedResultValue 'UpdateId'
            if ([string]::IsNullOrWhiteSpace($updateId)) {
                & $failInput $controls.EndpointKbTextBox 'Select an update in the results of Find in catalog first.'
            }
            $title = & $selectedResultValue 'Title'
            [pscustomobject]@{ Target = $target; UpdateId = $updateId; Label = $(if ($title) { $title } else { $updateId }) }
        }
        if ($null -eq $request) { return }
        & $installUpdate -Target $request.Target -UpdateId $request.UpdateId -Label $request.Label
    })
    $controls.EndpointKbInstallFileButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $target = & $prepareInput 'Install update file' { & $getTarget }
        if ($null -eq $target) { return }
        $dialog = New-Object Microsoft.Win32.OpenFileDialog
        $dialog.Title = 'Select an update package'
        $dialog.Filter = 'Update package (*.msu;*.cab)|*.msu;*.cab'
        $dialog.Multiselect = $false
        if ($dialog.ShowDialog($window) -ne $true) { return }
        & $installUpdate -Target $target -PackagePath $dialog.FileName -Label ([IO.Path]::GetFileName($dialog.FileName))
    })

    # Your scripts: a folder of .ps1 files (KNAT remembers the last one), run on the computer
    # or on this PC. Listing only reads the files.
    $scriptFolderFile = $null
    try { $scriptFolderFile = Join-Path (Join-Path (Get-KNATDataRoot) 'Config') 'script-folder.txt' } catch { $scriptFolderFile = $null }
    $initialScriptFolder = $null
    if ($null -ne $scriptFolderFile -and (Test-Path -LiteralPath $scriptFolderFile -PathType Leaf)) {
        try { $initialScriptFolder = ([IO.File]::ReadAllText($scriptFolderFile)).Trim() } catch { $initialScriptFolder = $null }
    }
    if ([string]::IsNullOrWhiteSpace($initialScriptFolder)) {
        $effectiveTools = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration.Tools } else { $Configuration.Tools }
        $configuredFolders = @($effectiveTools.repositories | Where-Object { $_ -is [string] -and -not [string]::IsNullOrWhiteSpace($_) })
        if ($configuredFolders.Count -gt 0) { $initialScriptFolder = [string]$configuredFolders[0] }
    }
    if (-not [string]::IsNullOrWhiteSpace($initialScriptFolder)) { $controls.EndpointScriptFolderTextBox.Text = $initialScriptFolder }
    $controls.EndpointScriptBrowseButton.Add_Click({
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description = 'Select the folder with your PowerShell scripts'
        $dialog.ShowNewFolderButton = $false
        $current = ([string]$controls.EndpointScriptFolderTextBox.Text).Trim()
        if (-not [string]::IsNullOrWhiteSpace($current) -and (Test-Path -LiteralPath $current -PathType Container)) { $dialog.SelectedPath = $current }
        if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $controls.EndpointScriptFolderTextBox.Text = $dialog.SelectedPath
            & $pressButton $controls.EndpointScriptListButton
        }
    })
    $controls.EndpointScriptListButton.Add_Click({
        $folder = & $prepareInput 'List scripts' {
            $folderText = ([string]$controls.EndpointScriptFolderTextBox.Text).Trim()
            if ([string]::IsNullOrWhiteSpace($folderText)) { & $failInput $controls.EndpointScriptFolderTextBox 'Enter or browse to the folder with your scripts.' }
            $folderText
        }
        if ($null -eq $folder) { return }
        if ($null -ne $scriptFolderFile) {
            try {
                $configFolder = Split-Path -Path $scriptFolderFile -Parent
                if (-not (Test-Path -LiteralPath $configFolder -PathType Container)) { $null = New-Item -Path $configFolder -ItemType Directory -Force }
                [IO.File]::WriteAllText($scriptFolderFile, $folder)
            }
            catch { }
        }
        & $runAction 'List scripts' {
            $entries = @(Get-KNATScriptCatalog -Path $folder -Configuration $Configuration)
            $ActionPayload['Scripts'] = $entries
            $entries
        } -Variables @{ folder = $folder; Configuration = $Configuration } -OnComplete {
            param($Outcome, $Context)
            $scripts = @()
            if ($null -ne $Outcome.Payload -and $Outcome.Payload.ContainsKey('Scripts')) { $scripts = @($Outcome.Payload['Scripts']) }
            $choices = @($scripts | Where-Object { $_.Runnable } | ForEach-Object {
                    $label = if ([string]::IsNullOrWhiteSpace([string]$_.Synopsis)) { [string]$_.Name } else { '{0}  -  {1}' -f $_.Name, $_.Synopsis }
                    [pscustomobject]@{ Label = $label; Path = [string]$_.Path; Name = [string]$_.Name }
                })
            $controls.EndpointScriptComboBox.ItemsSource = $choices
            if ($choices.Count -gt 0) { $controls.EndpointScriptComboBox.SelectedIndex = 0 }
        }
    })
    $controls.EndpointScriptRunButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $request = & $prepareInput 'Run script' {
            $target = & $getTarget
            $script = $controls.EndpointScriptComboBox.SelectedItem
            if ($null -eq $script) { & $failInput $controls.EndpointScriptComboBox 'List the scripts in your folder and select one.' }
            [pscustomobject]@{ Target = $target; Path = [string]$script.Path; Name = [string]$script.Name; RunOn = [string]$controls.EndpointScriptRunOnComboBox.SelectedItem.Tag }
        }
        if ($null -eq $request) { return }
        $where = if ($request.RunOn -eq 'Target') { 'on ' + $request.Target } else { 'on this PC, for ' + $request.Target }
        $question = 'Run {0} {1}?{2}{2}It runs with your admin account and can change the computer.' -f $request.Name, $where, [Environment]::NewLine
        if (-not (& $askEndpointConfirmation $question 'Run script')) { return }
        & $rememberTarget $request.Target
        & $runAction ('Run {0}' -f $request.Name) {
            @(Invoke-KNATScript -ComputerName $request.Target -Path $request.Path -RunOn $request.RunOn -Configuration $Configuration -Confirm:$false)
        } -Variables @{ request = $request; Configuration = $Configuration } -NotCancellable
    })
    $controls.EndpointCopyFileButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $request = & $prepareInput 'Copy file' {
            $target = & $getTarget
            $destination = ([string]$controls.EndpointCopyDestinationTextBox.Text).Trim()
            if ($destination -notmatch '^[A-Za-z]:\\') { & $failInput $controls.EndpointCopyDestinationTextBox 'Enter a folder on the computer, such as C:\Users\Public\Desktop.' }
            [pscustomobject]@{ Target = $target; Destination = $destination }
        }
        if ($null -eq $request) { return }
        $dialog = New-Object Microsoft.Win32.OpenFileDialog
        $dialog.Title = 'Select the file to copy'
        $dialog.Multiselect = $false
        if ($dialog.ShowDialog($window) -ne $true) { return }
        $file = $dialog.FileName
        & $rememberTarget $request.Target
        & $runAction ('Copy {0}' -f [IO.Path]::GetFileName($file)) {
            @(Copy-KNATFileToComputer -ComputerName $request.Target -Path $file -Destination $request.Destination -Configuration $Configuration -Confirm:$false)
        } -Variables @{ request = $request; file = $file; Configuration = $Configuration } -NotCancellable
    })

    # Package deployment (PSAppDeployToolkit) and profile cleanup (the operator's script).
    $controls.EndpointPackageBrowseButton.Add_Click({
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description = 'Select the PSAppDeployToolkit package folder'
        $dialog.ShowNewFolderButton = $false
        $current = ([string]$controls.EndpointPackagePathTextBox.Text).Trim()
        if (-not [string]::IsNullOrWhiteSpace($current) -and (Test-Path -LiteralPath $current -PathType Container)) { $dialog.SelectedPath = $current }
        if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $controls.EndpointPackagePathTextBox.Text = $dialog.SelectedPath }
    })
    $controls.EndpointPackageDeployButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $request = & $prepareInput 'Deploy package' {
            $target = & $getTarget
            $folder = ([string]$controls.EndpointPackagePathTextBox.Text).Trim()
            if ([string]::IsNullOrWhiteSpace($folder)) { & $failInput $controls.EndpointPackagePathTextBox 'Enter or browse to the package folder.' }
            if (-not (Test-Path -LiteralPath $folder -PathType Container)) { & $failInput $controls.EndpointPackagePathTextBox 'The package folder was not found or cannot be opened.' }
            $hasScript = (Test-Path -LiteralPath (Join-Path $folder 'Deploy-Application.ps1') -PathType Leaf) -or (Test-Path -LiteralPath (Join-Path $folder 'Invoke-AppDeployToolkit.ps1') -PathType Leaf)
            if (-not $hasScript) { & $failInput $controls.EndpointPackagePathTextBox 'This folder has no Deploy-Application.ps1 or Invoke-AppDeployToolkit.ps1.' }
            [pscustomobject]@{ Target = $target; Folder = $folder; Type = [string]$controls.EndpointPackageTypeComboBox.SelectedItem.Tag }
        }
        if ($null -eq $request) { return }
        $question = '{0} {1} on {2}?{3}{3}The package is copied to the computer and runs as SYSTEM without showing anything to the user. The computer is not restarted.' -f $request.Type, (Split-Path -Path $request.Folder -Leaf), $request.Target, [Environment]::NewLine
        if (-not (& $askEndpointConfirmation $question 'Deploy package')) { return }
        & $rememberTarget $request.Target
        & $runAction ('{0} {1}' -f $request.Type, (Split-Path -Path $request.Folder -Leaf)) {
            @(Invoke-KNATPackageDeployment -ComputerName $request.Target -PackagePath $request.Folder -DeploymentType $request.Type -Configuration $Configuration -Confirm:$false)
        } -Variables @{ request = $request; Configuration = $Configuration } -NotCancellable
    })
    $getProfileDays = {
        $daysText = ([string]$controls.EndpointProfileDaysTextBox.Text).Trim()
        $days = 0
        if (-not [int]::TryParse($daysText, [ref]$days) -or $days -lt 1 -or $days -gt 3650) {
            & $failInput $controls.EndpointProfileDaysTextBox 'Days unused must be a whole number from 1 through 3650.'
        }
        return $days
    }
    $runProfileCleanup = {
        param([switch]$Live)
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $request = & $prepareInput 'Profile cleanup' {
            [pscustomobject]@{ Target = (& $getTarget); Days = (& $getProfileDays) }
        }
        if ($null -eq $request) { return }
        if ($Live) {
            $question = 'Remove the user profiles on {0} that have not been used for {1} days?{2}{2}Loaded, special, roaming and excluded profiles are never removed. Removed profiles cannot be restored. Run Preview cleanup first to see the list.' -f $request.Target, $request.Days, [Environment]::NewLine
            if (-not (& $askEndpointConfirmation $question 'Remove old profiles')) { return }
        }
        & $rememberTarget $request.Target
        $label = if ($Live) { 'Remove old profiles' } else { 'Preview profile cleanup' }
        & $runAction $label {
            if ($live) { @(Remove-KNATUserProfile -ComputerName $request.Target -InactiveDays $request.Days -Configuration $Configuration -Confirm:$false) }
            else { @(Remove-KNATUserProfile -ComputerName $request.Target -InactiveDays $request.Days -Preview -Configuration $Configuration) }
        } -Variables @{ request = $request; live = [bool]$Live; Configuration = $Configuration } -NotCancellable:([bool]$Live)
    }
    $controls.EndpointProfilePreviewButton.Add_Click({ & $runProfileCleanup })
    $controls.EndpointProfileRemoveButton.Add_Click({ & $runProfileCleanup -Live })

    # Storage map: the scan runs on the computer (read-only); the map opens in its own window,
    # which stays open beside this one. A new scan replaces the open map.
    $storageMapXamlPath = Join-Path -Path (Split-Path -Path $XamlPath -Parent) -ChildPath 'StorageMapWindow.xaml'
    $showStorageMap = {
        if ($null -eq $state.StorageMap) { return }
        try {
            if ($null -ne $state.StorageMapWindow) {
                try { $state.StorageMapWindow.Close() } catch { $null = $_ }
                $state.StorageMapWindow = $null
            }
            $state.StorageMapWindow = Show-KNATGuiStorageMapWindow -Map $state.StorageMap -XamlPath $storageMapXamlPath -Owner $window
        }
        catch {
            & $writeStatus ('The storage map could not be shown: {0} The largest folders are in the results.' -f $_.Exception.Message) -Tone Warn -Lead 'Storage map'
        }
    }
    $controls.EndpointStorageScanButton.Add_Click({
        if ($state.ActionRunning -or -not $state.AdminAvailable) { return }
        $request = & $prepareInput 'Storage map' {
            $target = & $getTarget
            $driveText = ([string]$controls.EndpointStorageDriveTextBox.Text).Trim()
            if ($driveText -notmatch '^[A-Za-z]:?\\?$') { & $failInput $controls.EndpointStorageDriveTextBox 'Enter a drive letter, such as C.' }
            [pscustomobject]@{ Target = $target; Drive = $driveText.Substring(0, 1).ToUpperInvariant() }
        }
        if ($null -eq $request) { return }
        & $rememberTarget $request.Target
        & $runAction ('Scan drive {0}:' -f $request.Drive) {
            $map = Get-KNATStorageMap -ComputerName $request.Target -Drive $request.Drive -Configuration $Configuration
            $ActionPayload['StorageMap'] = $map
            # The results list what is at the top of the drive, largest first.
            $used = [double]$map.UsedBytes
            @($map.Nodes | Where-Object { $_.ParentId -eq 0 } | Sort-Object -Property SizeBytes -Descending | ForEach-Object {
                    [pscustomobject]@{
                        ComputerName     = $map.ComputerName
                        Path             = $_.Path
                        Kind             = $_.Kind
                        SizeBytes        = $_.SizeBytes
                        UsedSpacePercent = $(if ($used -gt 0) { [math]::Round(100.0 * $_.SizeBytes / $used, 1) } else { $null })
                        FileCount        = $_.FileCount
                    }
                })
        } -Variables @{ request = $request; Configuration = $Configuration } -OnComplete {
            param($Outcome, $Context)
            $map = $null
            if ($null -ne $Outcome.Payload -and $Outcome.Payload.ContainsKey('StorageMap')) { $map = $Outcome.Payload['StorageMap'] }
            if ($null -eq $map) { return }
            $state.StorageMap = $map
            $controls.EndpointStorageShowButton.IsEnabled = $true
            $tone = if ([bool]$map.Truncated) { 'Warn' } else { 'Ok' }
            & $writeStatus ([string]$map.Message) -Tone $tone -Lead ('Drive {0}' -f [string]$map.Drive)
            & $showStorageMap
        }
    })
    $controls.EndpointStorageShowButton.Add_Click({ & $showStorageMap })

    # Relaunch elevated: offered on an admin account that is not elevated. The new process is
    # started through the same launcher; this window closes only when it started.
    $relaunchElevated = {
        if ($state.ActionRunning) { return }
        try {
            $null = Start-KNATElevatedRelaunch
            $window.Close()
        }
        catch {
            & $writeStatus ('KNAT was not relaunched as administrator: {0}' -f $_.Exception.Message) -Tone Warn
        }
    }
    $controls.EndpointElevateButton.Add_Click({ & $relaunchElevated })
    & $showEndpointView 'Home' -NoFocus
    & $refreshEndpointControls

    $controls.SummaryButton.Add_Click({
        $target = & $prepareInput 'Computer Summary' { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        & $runAction 'Computer Summary' {
            @(Get-KNATComputerSummary -InputObject @($target) -MaximumTargets 1)
        } -Variables @{ target = $target }
    })
    $controls.HealthAssessmentButton.Add_Click({
        $request = & $prepareInput 'Health Assessment' { & $getHealthRequest }
        if ($null -eq $request) { return }
        & $rememberTarget ([string]$request.Target)
        $state.LastHealthResults = @()
        & $runAction 'Health Assessment' {
            $baseParameters = @{ InputObject=@($request.Target); MaximumTargets=1 }
            $healthResults = @(switch ($request.Kind) {
                'Endpoint' {
                    $baseParameters.DiskWarningFreePercent = $request.DiskWarningFreePercent
                    $baseParameters.DiskCriticalFreePercent = $request.DiskCriticalFreePercent
                    Get-KNATEndpointHealth @baseParameters
                }
                'ConfigMgr' { Get-KNATConfigMgrClientHealth @baseParameters }
                'Tanium' {
                    if ($request.IncludeTaniumServerNames) { $baseParameters.IncludeServerNames = $true }
                    Get-KNATTaniumClientHealth @baseParameters
                }
                'WindowsUpdate' {
                    $baseParameters.MaximumHotFixes = $request.MaximumHotFixes
                    Get-KNATWindowsUpdateStatus @baseParameters
                }
                'EndpointSecurity' {
                    if ($request.IncludeSecurityManagementServerNames) { $baseParameters.IncludeManagementServerNames = $true }
                    Get-KNATEndpointSecurityHealth @baseParameters
                }
                'WindowsBaseline' { Get-KNATWindowsBaseline @baseParameters }
                'Consolidated' {
                    $baseParameters.DiskWarningFreePercent = $request.DiskWarningFreePercent
                    $baseParameters.DiskCriticalFreePercent = $request.DiskCriticalFreePercent
                    $baseParameters.MaximumHotFixes = $request.MaximumHotFixes
                    if ($request.IncludeTaniumServerNames) { $baseParameters.IncludeTaniumServerNames = $true }
                    if ($request.IncludeSecurityManagementServerNames) { $baseParameters.IncludeSecurityManagementServerNames = $true }
                    Get-KNATHealthAssessment @baseParameters
                }
                default { throw "Unsupported health assessment kind: $($request.Kind)" }
            })
            $healthResults
        } -Variables @{ request = $request } -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed') {
                $state.LastHealthResults = @($Outcome.RawResults | Where-Object {
                    $null -eq $_.PSObject.Properties['Succeeded'] -or [bool]$_.Succeeded
                })
            }
        }
    })
    $controls.HealthReportButton.Add_Click({
        $report = & $prepareInput 'Write Health Report' { & $getHealthReportRequest }
        if ($null -eq $report) { return }
        & $runAction 'Write Health Report' {
            $parameters = @{
                InputObject = $healthResults
                Path        = $report.Path
                Format      = $report.Format
            }
            if ($report.CreateDirectory) { $parameters.CreateDirectory = $true }
            if ($report.Force) { $parameters.Force = $true }
            @(Export-KNATHealthReport @parameters)
        } -Variables @{ report = $report; healthResults = @($state.LastHealthResults) } -NotCancellable -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed' -and $state.LastResults.Count -gt 0) { $state.ExportCount++ }
        }
    })
    $controls.EndpointInventoryButton.Add_Click({
        $request = & $prepareInput 'Endpoint Inventory' { & $getEndpointInventory }
        if ($null -eq $request) { return }
        $target = & $prepareInput 'Endpoint Inventory' { & $getTarget }
        if ($null -eq $target) { return }
        & $rememberTarget $target
        $inventoryLabel = [string]$controls.EndpointInventoryKindComboBox.SelectedItem.Content
        if ([string]::IsNullOrWhiteSpace($inventoryLabel)) { $inventoryLabel = 'Endpoint Inventory' }
        & $runAction $inventoryLabel {
            $baseParameters = @{ InputObject=@($target); MaximumTargets=1 }
            switch ($request.Kind) {
                'OperatingSystem' { @(Get-KNATOperatingSystemInventory @baseParameters) }
                'Hardware' { @(Get-KNATHardwareInventory @baseParameters) }
                'Network' { @(Get-KNATNetworkInventory @baseParameters) }
                'Session' { @(Get-KNATSession @baseParameters) }
                'PendingRestart' { @(Test-KNATPendingRestart @baseParameters) }
                'InstalledSoftware' {
                    if ($request.IncludeUpdates) { $baseParameters.IncludeUpdates = $true }
                    if ($request.IncludeSystemComponents) { $baseParameters.IncludeSystemComponents = $true }
                    @(Get-KNATInstalledSoftware @baseParameters)
                }
                'Process' {
                    if ($request.FilterValues.Count -gt 0) { $baseParameters.Name = $request.FilterValues }
                    if ($request.IncludeOwner) { $baseParameters.IncludeOwner = $true }
                    if ($request.IncludeCommandLine) { $baseParameters.IncludeCommandLine = $true }
                    @(Get-KNATProcess @baseParameters)
                }
                'Service' {
                    if ($request.FilterValues.Count -gt 0) { $baseParameters.Name = $request.FilterValues }
                    if ($request.AutomaticNotRunning) { $baseParameters.AutomaticNotRunning = $true }
                    @(Get-KNATService @baseParameters)
                }
                'NetworkConnection' {
                    $baseParameters.Protocol = $request.Protocol
                    $baseParameters.MaxRecords = $request.ResultLimit
                    if ($request.IncludeOwner) { $baseParameters.IncludeOwner = $true }
                    @(Get-KNATNetworkConnection @baseParameters)
                }
                'Printer' {
                    if ($request.FilterValues.Count -gt 0) { $baseParameters.Name = $request.FilterValues }
                    @(Get-KNATPrinter @baseParameters)
                }
                'PrintJob' {
                    if ($request.FilterValues.Count -gt 0) { $baseParameters.PrinterName = $request.FilterValues }
                    @(Get-KNATPrintJob @baseParameters)
                }
                'BitLocker' { @(Get-KNATBitLockerStatus @baseParameters) }
                'UserProfile' { @(Get-KNATUserProfile @baseParameters) }
                'LogonEvent' {
                    $baseParameters.StartTime = [datetime]::Now.AddDays(-1 * $request.LookbackDays)
                    $baseParameters.EndTime = [datetime]::Now
                    $baseParameters.MaxEvents = $request.ResultLimit
                    if ($request.FilterValues.Count -gt 0) { $baseParameters.EventType = $request.FilterValues }
                    if ($request.InteractiveOnly) { $baseParameters.InteractiveOnly = $true }
                    @(Get-KNATLogonEvent @baseParameters)
                }
                'WindowsUpdateEvent' {
                    $eventIds = New-Object 'System.Collections.Generic.List[int]'
                    foreach ($eventIdText in $request.FilterValues) {
                        $eventIds.Add([int]$eventIdText)
                    }
                    $baseParameters.StartTime = [datetime]::Now.AddDays(-1 * $request.LookbackDays)
                    $baseParameters.EndTime = [datetime]::Now
                    $baseParameters.MaxEvents = $request.ResultLimit
                    if ($eventIds.Count -gt 0) { $baseParameters.Id = $eventIds.ToArray() }
                    @(Get-KNATWindowsUpdateEvent @baseParameters)
                }
                default { throw "Unsupported endpoint inventory view: $($request.Kind)" }
            }
        } -DisplayLimit $request.ResultLimit -Variables @{ request = $request; target = $target }
    })
    $controls.DirectorySearchButton.Add_Click({
        $search = & $prepareInput 'Directory Search' { & $getDirectorySearch }
        if ($null -eq $search) { return }
        & $runAction 'Directory Search' {
            $parameters = @{ MatchMode = $search.MatchMode; ResultLimit = $search.ResultLimit; Configuration = $Configuration }
            if (-not [string]::IsNullOrWhiteSpace($search.DomainProfile)) { $parameters.DomainProfile = $search.DomainProfile }
            switch ($search.ObjectType) {
                'User' {
                    if ($null -ne $search.Query) { $parameters.DisplayName = $search.Query }
                    foreach ($criterion in $search.UserCriteria.PSObject.Properties) {
                        if ($null -ne $criterion.Value) { $parameters[$criterion.Name] = $criterion.Value }
                    }
                    @(Find-KNATADUser @parameters)
                }
                'Computer' {
                    $parameters.Name = $search.Query
                    if ($search.ResolveIPAddress) { $parameters.ResolveIPAddress = $true }
                    @(Find-KNATADComputer @parameters)
                }
                'Group' {
                    $parameters.Name = $search.Query
                    $parameters.Category = $search.GroupCategory
                    @(Find-KNATADGroup @parameters)
                }
                'OrganizationalMailbox' {
                    $parameters.DisplayName = $search.Query
                    @(Find-KNATADOrganizationalMailbox @parameters)
                }
                default {
                    throw "Unsupported directory object type: $($search.ObjectType)"
                }
            }
        } -Variables @{ search = $search; Configuration = $Configuration }
    })

    $controls.DirectoryDetailButton.Add_Click({
        $tool = & $prepareInput 'Directory Object Detail' { & $getDirectoryTool }
        if ($null -eq $tool) { return }
        & $runAction 'Directory Object Detail' {
            switch ($tool.ObjectType) {
                'User' {
                    @(Get-KNATADUserDetail -Identity $tool.Identity -DetailLevel $tool.DetailLevel -DomainProfile $tool.DomainProfile -Configuration $Configuration)
                }
                'Computer' {
                    @(Get-KNATADComputerDetail -Identity $tool.Identity -DetailLevel $tool.DetailLevel -DomainProfile $tool.DomainProfile -Configuration $Configuration)
                }
                'Group' {
                    @(Get-KNATADGroupDetail -Identity $tool.Identity -DetailLevel $tool.DetailLevel -DomainProfile $tool.DomainProfile -Configuration $Configuration)
                }
                default {
                    throw "Unsupported directory object type: $($tool.ObjectType)"
                }
            }
        } -Variables @{ tool = $tool; Configuration = $Configuration }
    })
    $controls.DirectoryMembershipButton.Add_Click({
        $tool = & $prepareInput 'Directory Membership' {
            $membershipTool = & $getDirectoryTool
            if ($membershipTool.ObjectType -eq 'Group' -and $membershipTool.MembershipMode -eq 'Both') {
                & $failInput $controls.DirectoryMembershipModeComboBox 'Group member enumeration supports Direct or Transitive mode, not Both.'
            }
            $membershipTool
        }
        if ($null -eq $tool) { return }
        & $runAction 'Directory Membership' {
            if ($tool.ObjectType -eq 'Group') {
                @(Get-KNATADGroupMember -Identity $tool.Identity -MembershipMode $tool.MembershipMode -ResultLimit $tool.ResultLimit -DomainProfile $tool.DomainProfile -Configuration $Configuration)
            }
            else {
                @(Get-KNATADGroupMembership -Identity $tool.Identity -ObjectType $tool.ObjectType -MembershipMode $tool.MembershipMode -ResultLimit $tool.ResultLimit -DomainProfile $tool.DomainProfile -Configuration $Configuration)
            }
        } -Variables @{ tool = $tool; Configuration = $Configuration }
    })
    $controls.DirectoryCompareButton.Add_Click({
        $tool = & $prepareInput 'Directory Membership Comparison' {
            $compareTool = & $getDirectoryTool
            if ($compareTool.ObjectType -eq 'Group') {
                & $failInput $controls.DirectoryToolObjectTypeComboBox 'Group membership comparison is not supported. Select User or Computer.'
            }
            if ([string]::IsNullOrWhiteSpace($compareTool.DifferenceIdentity)) {
                & $failInput $controls.DirectoryDifferenceIdentityTextBox 'Enter a comparison identity for membership comparison.'
            }
            $compareTool
        }
        if ($null -eq $tool) { return }
        & $runAction 'Directory Membership Comparison' {
            @(Compare-KNATADGroupMembership `
                -ReferenceIdentity $tool.Identity `
                -DifferenceIdentity $tool.DifferenceIdentity `
                -ObjectType $tool.ObjectType `
                -MembershipMode $tool.MembershipMode `
                -ResultLimit $tool.ResultLimit `
                -DomainProfile $tool.DomainProfile `
                -Configuration $Configuration)
        } -Variables @{ tool = $tool; Configuration = $Configuration }
    })
    $controls.DirectoryReportButton.Add_Click({
        $report = & $prepareInput 'Directory Report' { & $getDirectoryReport }
        if ($null -eq $report) { return }
        & $runAction 'Directory Report' {
            switch ($report.ReportKind) {
                'OrganizationalUnit' {
                    $parameters = @{ MatchMode=$report.MatchMode; ResultLimit=$report.ResultLimit; DomainProfile=$report.DomainProfile; Configuration=$Configuration }
                    if ($null -ne $report.Query) { $parameters.Name = $report.Query }
                    @(Get-KNATADOrganizationalUnit @parameters)
                }
                'DisabledAccount' {
                    @(Get-KNATADAccountReport -ObjectType $report.ObjectType -ReportType Disabled -ResultLimit $report.ResultLimit -DomainProfile $report.DomainProfile -Configuration $Configuration)
                }
                'StaleAccount' {
                    $parameters = @{
                        ObjectType=$report.ObjectType; ReportType='Stale'; InactiveDays=$report.InactiveDays
                        ResultLimit=$report.ResultLimit; DomainProfile=$report.DomainProfile; Configuration=$Configuration
                    }
                    if ($report.IncludeNeverLoggedOn) { $parameters.IncludeNeverLoggedOn = $true }
                    if ($report.IncludeDisabled) { $parameters.IncludeDisabled = $true }
                    @(Get-KNATADAccountReport @parameters)
                }
                'AdministrativeAccount' {
                    $parameters = @{ DetectionMode='Either'; MatchMode=$report.MatchMode; ResultLimit=$report.ResultLimit; DomainProfile=$report.DomainProfile; Configuration=$Configuration }
                    if ($null -ne $report.Query) { $parameters.SearchText = $report.Query }
                    @(Find-KNATADAdministrativeAccount @parameters)
                }
                'OrganizationalMailbox' {
                    $parameters = @{ MatchMode=$report.MatchMode; ResultLimit=$report.ResultLimit; DomainProfile=$report.DomainProfile; Configuration=$Configuration }
                    if ($null -ne $report.Query) { $parameters.DisplayName = $report.Query }
                    @(Find-KNATADOrganizationalMailbox @parameters)
                }
                default {
                    throw "Unsupported directory report kind: $($report.ReportKind)"
                }
            }
        } -Variables @{ report = $report; Configuration = $Configuration }
    })
    $controls.RsatStatusButton.Add_Click({
        & $runAction 'RSAT status' { @(Get-KNATRsatStatus) }
    })
    $controls.RsatInstallButton.Add_Click({
        if ($state.ActionRunning) { return }
        $answer = [Windows.MessageBox]::Show($window, 'Install the recommended RSAT tools that are missing on this PC? Windows may download them, which can take several minutes.', 'Install RSAT', [Windows.MessageBoxButton]::YesNo, [Windows.MessageBoxImage]::Question, [Windows.MessageBoxResult]::No)
        if ($answer -ne [Windows.MessageBoxResult]::Yes) { return }
        & $runAction 'Install RSAT' {
            @(Install-KNATRsat -Configuration $Configuration -Confirm:$false)
        } -Variables @{ Configuration = $Configuration }
    })
    $controls.DiagnosticSnapshotButton.Add_Click({
        & $runAction 'Local Diagnostics' {
            @(Get-KNATDiagnosticSnapshot -Configuration $Configuration)
        } -Variables @{ Configuration = $Configuration } -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed') {
                $controls.DiagnosticStatusText.Text = "Last snapshot at $([datetime]::Now.ToString('HH:mm:ss')). The snapshot is in the Table and JSON views below."
            }
        }
    })
    $controls.SupportBundleButton.Add_Click({
        $bundlePath = & $prepareInput 'Create Support Bundle' {
            $bundlePathText = [string]$controls.SupportBundlePathTextBox.Text
            if ([string]::IsNullOrWhiteSpace($bundlePathText)) {
                & $failInput $controls.SupportBundlePathTextBox 'Enter a local support-bundle ZIP path.'
            }
            $bundlePathText.Trim()
        }
        if ($null -eq $bundlePath) { return }
        & $runAction 'Create Support Bundle' {
            $parameters = @{
                Path          = $bundlePath
                Configuration = $Configuration
                Confirm       = $false
            }
            if ($includeLogs) { $parameters.IncludeLogs = $true }
            if ($includeConfiguration) { $parameters.IncludeConfiguration = $true }
            if ($createDirectory) { $parameters.CreateDirectory = $true }
            if ($overwrite) { $parameters.Force = $true }
            @(Export-KNATSupportBundle @parameters)
        } -Variables @{
            bundlePath           = $bundlePath
            Configuration        = $Configuration
            includeLogs          = [bool]$controls.SupportIncludeLogsCheckBox.IsChecked
            includeConfiguration = [bool]$controls.SupportIncludeConfigurationCheckBox.IsChecked
            createDirectory      = [bool]$controls.SupportCreateDirectoryCheckBox.IsChecked
            overwrite            = [bool]$controls.SupportOverwriteCheckBox.IsChecked
        } -NotCancellable -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed' -and $state.LastResults.Count -gt 0) { $state.ExportCount++ }
        }
    })
    # The SupportIncludeLogsCheckBox and SupportIncludeConfigurationCheckBox opt-ins are read
    # above when the bundle starts; nothing is included unless the operator ticks them.

    $getOperationListRequest = {
        ConvertFrom-KNATGuiOperationRequest `
            -OperationRootText ([string]$controls.OperationsRootTextBox.Text) `
            -TailText ([string]$controls.OperationsTailTextBox.Text) `
            -FunctionText ([string]$controls.OperationsFunctionTextBox.Text) `
            -StatusText ([string]$controls.OperationsStatusComboBox.SelectedItem.Tag)
    }
    $getSelectedOperationRequest = {
        ConvertFrom-KNATGuiOperationRequest `
            -OperationRootText ([string]$controls.OperationsRootTextBox.Text) `
            -TailText ([string]$controls.OperationsTailTextBox.Text) `
            -OperationIdText ([string]$controls.OperationsOperationIdTextBox.Text) `
            -RequireOperationId
    }
    # Maps an Operations request message to the field it is about.
    $operationsInputControl = {
        param([string]$Message)
        if ($Message -match 'Row limit') { return $controls.OperationsTailTextBox }
        if ($Message -match 'Function filter') { return $controls.OperationsFunctionTextBox }
        if ($Message -match 'Status filter') { return $controls.OperationsStatusComboBox }
        if ($Message -match 'Operation ID|Select an operation') { return $controls.OperationsOperationIdTextBox }
        return $controls.OperationsRootTextBox
    }
    $prepareOperationsRequest = {
        param([Parameter(Mandatory)][string]$ActionName, [Parameter(Mandatory)][scriptblock]$Build)
        & $prepareInput $ActionName {
            try {
                & $Build
            }
            catch {
                $operationsMessage = $_.Exception.Message
                & $failInput (& $operationsInputControl $operationsMessage) $operationsMessage
            }
        }
    }
    $controls.OperationsRefreshButton.Add_Click({
        $operationListRequest = & $prepareOperationsRequest 'List Operations' $getOperationListRequest
        if ($null -eq $operationListRequest) { return }
        & $runAction 'List Operations' {
            $operationList = Get-KNATGuiOperationList -Request $operationListRequest
            $ActionPayload.OperationList = $operationList
            $operationList
        } -DisplayLimit $operationListRequest.Tail -Variables @{ operationListRequest = $operationListRequest } -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -ne 'Completed') {
                if ($Outcome.Status -eq 'Failed') {
                    $state.OperationRows = @()
                    $controls.OperationsDataGrid.ItemsSource = $null
                    $controls.OperationsStatusText.Text = 'The operation list could not be read. See the status bar and the Table view.'
                }
                return
            }
            $operationList = $Outcome.Payload['OperationList']
            $state.OperationRows = @($operationList.Items)
            $controls.OperationsDataGrid.ItemsSource = $null
            $controls.OperationsDataGrid.ItemsSource = @($state.OperationRows)
            $truncatedText = if ([bool]$operationList.Truncated) { ' The row limit was reached; older records are not listed.' } else { '' }
            $controls.OperationsStatusText.Text = "Listed $($state.OperationRows.Count) operation(s) from $($operationList.OperationRoot).$truncatedText Select a row, then choose Show Detail, Current Progress, Progress History, or Target Results to read it."
        }
    })
    $controls.OperationsDataGrid.Add_SelectionChanged({
        $selectedOperation = $controls.OperationsDataGrid.SelectedItem
        if ($null -eq $selectedOperation -or $null -eq $selectedOperation.PSObject.Properties['OperationId']) {
            return
        }
        $controls.OperationsOperationIdTextBox.Text = [string]$selectedOperation.OperationId
        & $refreshOperationControls
        $controls.OperationsStatusText.Text = "Selected operation $([string]$selectedOperation.OperationId). Choose Show Detail, Current Progress, Progress History, or Target Results to read it."
    })
    $controls.OperationsOperationIdTextBox.Add_TextChanged({ & $refreshOperationControls })
    $controls.OperationsDetailButton.Add_Click({
        $selectedOperationRequest = & $prepareOperationsRequest 'Operation Detail' $getSelectedOperationRequest
        if ($null -eq $selectedOperationRequest) { return }
        & $runAction 'Operation Detail' {
            @(Get-KNATGuiOperationDetail -Request $selectedOperationRequest)
        } -Variables @{ selectedOperationRequest = $selectedOperationRequest }
    })
    $controls.OperationsProgressButton.Add_Click({
        $selectedOperationRequest = & $prepareOperationsRequest 'Operation Progress' $getSelectedOperationRequest
        if ($null -eq $selectedOperationRequest) { return }
        & $runAction 'Operation Progress' {
            @(Get-KNATGuiOperationProgress -Request $selectedOperationRequest)
        } -Variables @{ selectedOperationRequest = $selectedOperationRequest }
    })
    $controls.OperationsProgressHistoryButton.Add_Click({
        $selectedOperationRequest = & $prepareOperationsRequest 'Operation Progress History' $getSelectedOperationRequest
        if ($null -eq $selectedOperationRequest) { return }
        & $runAction 'Operation Progress History' {
            @(Get-KNATGuiOperationProgress -Request $selectedOperationRequest -History)
        } -DisplayLimit $selectedOperationRequest.Tail -Variables @{ selectedOperationRequest = $selectedOperationRequest }
    })
    $controls.OperationsResultsButton.Add_Click({
        $selectedOperationRequest = & $prepareOperationsRequest 'Operation Target Results' $getSelectedOperationRequest
        if ($null -eq $selectedOperationRequest) { return }
        & $runAction 'Operation Target Results' {
            @(Get-KNATGuiOperationResult -Request $selectedOperationRequest)
        } -DisplayLimit $selectedOperationRequest.Tail -Variables @{ selectedOperationRequest = $selectedOperationRequest }
    })

    # DRA provider checks and queries run in the worker, so the vendor module is imported in
    # the same runspace that later queries it. The installer prompt stays on the window thread.
    $applyDraProviderOutcome = {
        param($Outcome, $Context)
        if ($Outcome.Status -ne 'Completed' -or -not $Outcome.Payload.ContainsKey('Provider')) { return }
        $provider = $Outcome.Payload['Provider']
        & $updateDraProviderStatus -Provider $provider
        if ($provider.Ready) {
            if ($Context.Action -eq 'Check') {
                & $writeStatus 'DRA PowerShell Extensions are ready for read-only queries.'
            }
        }
        elseif ($provider.InstallerRequired) {
            & $promptDraInstall
        }
        else {
            & $writeStatus $provider.Reason
        }
    }
    $controls.DRACheckModuleButton.Add_Click({
        & $runAction 'Check DRA Module' {
            $provider = Get-KNATDRAProvider -Import
            $ActionPayload.Provider = $provider
            @($provider)
        } -OnComplete $applyDraProviderOutcome -Context @{ Action = 'Check' }
    })
    $controls.DRAInstallModuleButton.Add_Click({
        & $promptDraInstall
    })
    $controls.DRAQueryButton.Add_Click({
        $request = & $prepareInput 'DRA Read-only Query' { & $getDraQuery }
        if ($null -eq $request) { return }
        & $runAction 'DRA Read-only Query' {
            $provider = Get-KNATDRAProvider -Import
            $ActionPayload.Provider = $provider
            if (-not $provider.Ready) {
                return
            }
            $parameters = @{
                ObjectType=$request.ObjectType; Identity=$request.Identity; Domain=$request.Domain
                Attribute=$request.Attribute; TimeoutSeconds=$request.TimeoutSeconds
                VisiblePropertiesOnly=$request.VisiblePropertiesOnly; Configuration=$Configuration
            }
            if ($null -ne $request.DRARestServer) { $parameters.DRARestServer = $request.DRARestServer }
            @(Get-KNATDRAObject @parameters)
        } -Variables @{ request = $request; Configuration = $Configuration } -OnComplete $applyDraProviderOutcome -Context @{ Action = 'Query' }
    })

    # Group-move readiness is invalidated by any change to path, ticket, or reason. Because
    # validation now runs in the background, every change also advances a generation counter;
    # a validation that finishes after an edit leaves the plan marked dirty. A changed path
    # also unbinds the plan ($draPlanMatchesPath), so only a new import makes it usable again.
    $invalidateDraGroupMoveValidation = {
        param([string]$Message)
        $state.DRAGroupMoveInputGeneration++
        if ($null -ne $state.DRAGroupMovePlan) {
            $state.DRAGroupMoveInputsDirty = $true
            $controls.DRAGroupMoveConfirmationTextBox.Text = ''
            $controls.DRAGroupMoveStatusText.Text = $Message
            & $refreshDraGroupMoveControls
        }
    }
    $controls.DRAGroupMovePathTextBox.Add_TextChanged({
        & $invalidateDraGroupMoveValidation 'The plan path changed after import or validation. Re-import the plan before preview or execution.'
    })
    $controls.DRAGroupMoveTicketTextBox.Add_TextChanged({ & $invalidateDraGroupMoveValidation 'Ticket or reason changed. Re-run validation before preview or execution.' })
    $controls.DRAGroupMoveReasonTextBox.Add_TextChanged({ & $invalidateDraGroupMoveValidation 'Ticket or reason changed. Re-run validation before preview or execution.' })
    $applyDraValidationGeneration = {
        param($Context)
        if ($state.DRAGroupMoveInputGeneration -ne [int]$Context.Generation) {
            $state.DRAGroupMoveInputsDirty = $true
            $controls.DRAGroupMoveConfirmationTextBox.Text = ''
            $controls.DRAGroupMoveStatusText.Text = if (& $draPlanMatchesPath) {
                'The plan path, ticket, or reason changed while validation was running. Re-run validation before preview or execution.'
            }
            else {
                'The plan path changed while the action was running. Select Import to re-import the plan.'
            }
            return $false
        }
        $state.DRAGroupMoveInputsDirty = $false
        return $true
    }
    $controls.DRAGroupMoveBrowseButton.Add_Click({
        if ($state.ActionRunning) {
            & $writeStatus "$($state.ActionName) is still running. Wait for it to finish or cancel it first." -Lead ([string]$state.ActionName)
            return
        }
        $dialog = New-Object Microsoft.Win32.OpenFileDialog
        $dialog.Title = 'Select DRA group-move CSV plan'
        $dialog.Filter = 'CSV document (*.csv)|*.csv'
        $dialog.Multiselect = $false
        if ($dialog.ShowDialog($window) -eq $true) {
            $controls.DRAGroupMovePathTextBox.Text = $dialog.FileName
            & $writeStatus 'Selected a local DRA group-move CSV plan. Select Import to perform offline structural validation.'
        }
    })
    $controls.DRAGroupMoveImportButton.Add_Click({
        # Checked before anything is reset, so a refused import keeps the current plan and
        # operation ID.
        if ($state.ActionRunning) {
            & $writeStatus "$($state.ActionName) is still running. Wait for it to finish or cancel it first." -Lead ([string]$state.ActionName)
            return
        }
        $path = & $prepareInput 'Import DRA Group-Move Plan' {
            $planPathText = [string]$controls.DRAGroupMovePathTextBox.Text
            if ([string]::IsNullOrWhiteSpace($planPathText)) {
                & $failInput $controls.DRAGroupMovePathTextBox 'Select a local DRA group-move CSV plan.'
            }
            $planPathText.Trim()
        }
        $state.DRAGroupMovePlan = $null
        $state.DRAGroupMovePlanPathText = $null
        $state.DRAGroupMoveImportedPlan = $null
        $state.DRAGroupMoveExecuted = $false
        $state.DRAGroupMoveInputsDirty = $false
        $state.DRAGroupMoveOperationId = $null
        $controls.DRAGroupMoveOperationIdTextBox.Text = ''
        $controls.DRAGroupMoveConfirmationTextBox.Text = ''
        if ($null -eq $path) {
            & $refreshDraGroupMoveControls
            return
        }
        & $runAction 'Import DRA Group-Move Plan' {
            $plan = Import-KNATDRAGroupMovePlan -Path $path
            $ActionPayload.Plan = $plan
            @(ConvertTo-KNATGuiDRAGroupMovePlanRow -Plan $plan)
        } -Variables @{ path = $path } -Context @{ Generation = $state.DRAGroupMoveInputGeneration; PathText = $path } -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed' -and $Outcome.Payload.ContainsKey('Plan')) {
                if (([string]$controls.DRAGroupMovePathTextBox.Text).Trim() -cne [string]$Context.PathText) {
                    $controls.DRAGroupMoveStatusText.Text = 'The plan path changed while the plan was importing. Select Import again.'
                }
                else {
                    $state.DRAGroupMovePlan = $Outcome.Payload['Plan']
                    $state.DRAGroupMoveImportedPlan = $Outcome.Payload['Plan']
                    $state.DRAGroupMovePlanPathText = [string]$Context.PathText
                    $controls.DRAGroupMoveStatusText.Text = "Imported plan $($state.DRAGroupMovePlan.PlanId): $($state.DRAGroupMovePlan.RowCount) row(s), $($state.DRAGroupMovePlan.InvalidCount) invalid, $($state.DRAGroupMovePlan.NoOpCount) no-op."
                    $null = & $applyDraValidationGeneration $Context
                }
            }
            & $refreshDraGroupMoveControls
        }
    })
    # Plan-level validation errors (DRA disabled, provider not ready, too many rows) belong to no
    # row, so the group-move status shows them.
    $getDraPlanErrorText = {
        param([AllowNull()][object]$Plan)
        if ($null -eq $Plan) { return '' }
        $errorsProperty = $Plan.PSObject.Properties['ValidationErrors']
        if ($null -eq $errorsProperty -or $null -eq $errorsProperty.Value) { return '' }
        return ((@($errorsProperty.Value) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() }) -join ' ')
    }
    # Both validations start from the imported plan, never from an earlier validation, so the
    # CSV values and import-time errors are the only carry-over.
    $controls.DRAGroupMoveOfflineValidateButton.Add_Click({
        if (-not (& $draPlanMatchesPath)) { & $writeStatus 'Import the DRA group-move plan shown in the path box first.' -Tone Warn; return }
        $justification = & $prepareInput 'Validate DRA Group-Move Plan Offline' $getDraGroupMoveJustification
        if ($null -eq $justification) { return }
        & $runAction 'Validate DRA Group-Move Plan Offline' {
            $validatedPlan = Test-KNATDRAGroupMovePlan -Plan $plan -Ticket $ticket -Reason $reason -Configuration $Configuration
            $ActionPayload.Plan = $validatedPlan
            @(ConvertTo-KNATGuiDRAGroupMovePlanRow -Plan $validatedPlan)
        } -Variables @{
            plan = $state.DRAGroupMoveImportedPlan; Configuration = $Configuration
            ticket = [string]$justification.Ticket; reason = [string]$justification.Reason
        } -Context @{ Generation = $state.DRAGroupMoveInputGeneration } -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed' -and $Outcome.Payload.ContainsKey('Plan')) {
                $state.DRAGroupMovePlan = $Outcome.Payload['Plan']
                if (& $applyDraValidationGeneration $Context) {
                    $statusText = "Offline validation complete: $($state.DRAGroupMovePlan.ValidCount) valid, $($state.DRAGroupMovePlan.InvalidCount) invalid, $($state.DRAGroupMovePlan.EligibleCount) eligible. Online validation is still required for execution."
                    $planErrorText = & $getDraPlanErrorText $state.DRAGroupMovePlan
                    if (-not [string]::IsNullOrWhiteSpace($planErrorText)) { $statusText = "$statusText Plan-level errors: $planErrorText" }
                    $controls.DRAGroupMoveStatusText.Text = $statusText
                }
            }
            & $refreshDraGroupMoveControls
        }
    })
    $controls.DRAGroupMoveOnlineValidateButton.Add_Click({
        if (-not (& $draPlanMatchesPath)) { & $writeStatus 'Import the DRA group-move plan shown in the path box first.' -Tone Warn; return }
        $justification = & $prepareInput 'Validate DRA Group-Move Plan Online' $getDraGroupMoveJustification
        if ($null -eq $justification) { return }
        & $runAction 'Validate DRA Group-Move Plan Online' {
            $validatedPlan = Test-KNATDRAGroupMovePlan -Plan $plan -Online -Ticket $ticket -Reason $reason -Configuration $Configuration
            $ActionPayload.Plan = $validatedPlan
            @(ConvertTo-KNATGuiDRAGroupMovePlanRow -Plan $validatedPlan)
        } -Variables @{
            plan = $state.DRAGroupMoveImportedPlan; Configuration = $Configuration
            ticket = [string]$justification.Ticket; reason = [string]$justification.Reason
        } -Context @{ Generation = $state.DRAGroupMoveInputGeneration } -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed' -and $Outcome.Payload.ContainsKey('Plan')) {
                $state.DRAGroupMovePlan = $Outcome.Payload['Plan']
                if (& $applyDraValidationGeneration $Context) {
                    if ([bool]$state.DRAGroupMovePlan.ReadyForExecution) {
                        $phrase = Get-KNATGuiDRAGroupMoveConfirmationText -Plan $state.DRAGroupMovePlan
                        $controls.DRAGroupMoveStatusText.Text = "Online validation passed for $($state.DRAGroupMovePlan.EligibleCount) move(s). For actual execution, type exactly: $phrase"
                    }
                    else {
                        $planErrorText = & $getDraPlanErrorText $state.DRAGroupMovePlan
                        $reasonText = if ([string]::IsNullOrWhiteSpace($planErrorText)) { 'Review the row validation errors.' } else { "Plan-level reasons: $planErrorText" }
                        $statusText = "Online validation did not authorize execution. Invalid rows: $($state.DRAGroupMovePlan.InvalidCount). $reasonText"
                        $controls.DRAGroupMoveStatusText.Text = $statusText
                        & $writeStatus $statusText -Tone Warn
                    }
                }
            }
            & $refreshDraGroupMoveControls
        }
    })
    $controls.DRAGroupMoveWhatIfButton.Add_Click({
        if (-not (& $draPlanReadyForExecution)) { & $writeStatus 'A current online-validated plan with unchanged path, ticket, and reason is required.'; return }
        & $runAction 'Preview DRA Group Moves (-WhatIf)' {
            @(Invoke-KNATDRAGroupMove -Plan $plan -Configuration $Configuration -WhatIf -Confirm:$false)
        } -Variables @{ plan = $state.DRAGroupMovePlan; Configuration = $Configuration } -NotCancellable -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed' -and $state.LastResults.Count -gt 0) {
                $controls.DRAGroupMoveStatusText.Text = 'WhatIf preview completed. No group move was submitted. Re-run online validation if the plan, ticket, reason, configuration, or DRA environment changes.'
            }
            else {
                $controls.DRAGroupMoveStatusText.Text = 'WhatIf preview did not complete. Review the failure status and re-run online validation before retrying.'
            }
            & $refreshDraGroupMoveControls
        }
    })
    $controls.DRAGroupMoveExecuteButton.Add_Click({
        if ($state.DRAGroupMoveExecuted) { & $writeStatus 'This plan was already submitted for execution. Import and validate the plan again before another execution.' -Tone Warn; return }
        if (-not (& $draPlanReadyForExecution)) { & $writeStatus 'A current online-validated plan with unchanged path, ticket, and reason is required.'; return }
        if (-not (Test-KNATGuiDRAGroupMoveConfirmation -Plan $state.DRAGroupMovePlan -ConfirmationText ([string]$controls.DRAGroupMoveConfirmationTextBox.Text))) {
            $expected = Get-KNATGuiDRAGroupMoveConfirmationText -Plan $state.DRAGroupMovePlan
            & $writeStatus "Execution blocked. Type the exact case-sensitive confirmation phrase: $expected" -Tone Warn
            return
        }
        $confirmation = [Windows.MessageBox]::Show(
            $window,
            "Submit $($state.DRAGroupMovePlan.EligibleCount) DRA group move(s)? KNAT will execute sequentially, will not retry a submitted move, and will not automatically roll back. Continue?",
            'Confirm DRA Group Moves',
            [Windows.MessageBoxButton]::YesNo,
            [Windows.MessageBoxImage]::Warning
        )
        if ($confirmation -ne [Windows.MessageBoxResult]::Yes) { & $writeStatus 'DRA group-move execution canceled. No move was submitted.'; return }
        if ($state.ActionRunning) {
            & $writeStatus "$($state.ActionName) is still running. Wait for it to finish or cancel it first. No move was submitted." -Lead ([string]$state.ActionName)
            return
        }
        # Defence in depth: the plan counts as executed and the typed phrase is cleared as soon
        # as the batch is handed to the worker, not only when OnComplete runs, so Execute cannot
        # come back on for the same plan. Only a new import resets this.
        $state.DRAGroupMoveExecuted = $true
        $controls.DRAGroupMoveConfirmationTextBox.Text = ''
        & $runAction 'Execute DRA Group Moves' {
            $moveResults = @(Invoke-KNATDRAGroupMove -Plan $plan -Configuration $Configuration -Confirm:$false)
            $moveResults
        } -Variables @{ plan = $state.DRAGroupMovePlan; Configuration = $Configuration } -NotCancellable -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -eq 'Completed') {
                $moveResults = @($Outcome.RawResults)
                if ($moveResults.Count -gt 0 -and $null -ne $moveResults[0].OperationId) {
                    $state.DRAGroupMoveOperationId = [guid]$moveResults[0].OperationId
                    $controls.DRAGroupMoveOperationIdTextBox.Text = $state.DRAGroupMoveOperationId.ToString('D')
                }
                $state.DRAGroupMoveExecuted = $true
                $controls.DRAGroupMoveStatusText.Text = 'Execution attempt completed. Review every per-row status. MovedVerificationFailed and SubmissionFailedOrUnknown require operator investigation. After a SubmissionFailedOrUnknown row KNAT submits no further rows and records them as NotSubmitted. KNAT performs no automatic retry or rollback.'
            }
            else {
                $controls.DRAGroupMoveStatusText.Text = 'Execution did not start or complete. Review the failure status; no automatic retry was attempted. Import and validate the plan again before another execution.'
            }
            & $refreshDraGroupMoveControls
        }
    })
    $controls.DRAGroupMoveRefreshOperationButton.Add_Click({
        if ($null -eq $state.DRAGroupMoveOperationId) { & $writeStatus 'No submitted GUI group-move operation is available to refresh.'; return }
        & $runAction 'Refresh DRA Group-Move Operation' {
            # A reader warning (an incomplete final JSONL line it skipped) goes to the GUI
            # notice; in the worker it would otherwise reach no one.
            $operationWarnings = $null
            $progressWarnings = $null
            $resultWarnings = $null
            $operation = @(Get-KNATOperation -OperationId $operationId -WarningVariable operationWarnings -WarningAction SilentlyContinue)
            $progress = @(Get-KNATOperationProgress -OperationId $operationId -WarningVariable progressWarnings -WarningAction SilentlyContinue)
            $operationResults = @(Get-KNATOperationResult -OperationId $operationId -WarningVariable resultWarnings -WarningAction SilentlyContinue)
            $ActionPayload.Warnings = @(@($operationWarnings) + @($progressWarnings) + @($resultWarnings) |
                Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
            @($operation + $progress + $operationResults)
        } -Variables @{ operationId = $state.DRAGroupMoveOperationId } -OnComplete {
            param($Outcome, $Context)
            & $refreshDraGroupMoveControls
        }
    })
    $controls.DRACreateButton.Add_Click({
        $request = & $prepareInput 'Create DRA Handoff Artifact' { & $getDraRequest }
        if ($null -eq $request) { return }
        $confirmation = [Windows.MessageBox]::Show(
            $window,
            'Create a local JSON handoff artifact? This action does not submit a DRA request or modify Active Directory.',
            'Confirm Local DRA Handoff',
            [Windows.MessageBoxButton]::YesNo,
            [Windows.MessageBoxImage]::Warning
        )
        if ($confirmation -ne [Windows.MessageBoxResult]::Yes) {
            & $writeStatus 'DRA handoff creation canceled. No file was written.'
            return
        }
        & $runAction 'Create DRA Handoff Artifact' {
            $parameters = @{
                RequestType=$request.RequestType; TargetObjectType=$request.TargetObjectType
                TargetIdentity=$request.TargetIdentity; Configuration=$Configuration; Confirm=$false
            }
            if ($null -ne $request.Summary) { $parameters.Summary = $request.Summary }
            if ($null -ne $request.Parameters) { $parameters.Parameters = $request.Parameters }
            if ($null -ne $request.RequestRoot) { $parameters.RequestRoot = $request.RequestRoot }
            @(New-KNATDRARequest @parameters)
        } -Variables @{ request = $request; Configuration = $Configuration } -NotCancellable
    })

    # Tanium Gateway. The typed API token leaves the PasswordBox only as a SecureString copy
    # (SecurePassword returns a new copy on every read). Each copy goes to exactly one work body,
    # which disposes it in finally; copies taken for a check on this thread are disposed here.
    # The token is never put in history, status, recent targets, the palette or the clipboard.
    $getTaniumToken = {
        $typedToken = $controls.TaniumApiTokenBox.SecurePassword
        if ($typedToken.Length -eq 0) {
            $typedToken.Dispose()
            return $null
        }
        return $typedToken
    }
    $testTaniumTokenTyped = {
        $typedToken = $controls.TaniumApiTokenBox.SecurePassword
        try { return ($typedToken.Length -gt 0) }
        finally { $typedToken.Dispose() }
    }
    # For Prepare blocks: marks the token box when no token can be used. An empty box is accepted
    # only while a usable saved token exists; a typed token must have the Tanium token format.
    $checkTaniumToken = {
        $typedToken = $controls.TaniumApiTokenBox.SecurePassword
        try {
            if ($typedToken.Length -eq 0) {
                if ([string]$state.TaniumSavedTokenState -ne 'Available') {
                    & $failInput $controls.TaniumApiTokenBox 'Paste your Tanium API key. Select "How to get an API key" for the steps.'
                }
                return
            }
            try {
                $null = Test-KNATTaniumApiTokenFormat -ApiToken $typedToken
            }
            catch {
                & $failInput $controls.TaniumApiTokenBox ([string]$_.Exception.Message)
            }
        }
        finally {
            $typedToken.Dispose()
        }
    }
    $getTaniumCertificate = {
        # Without SmartCard mode no certificate is ever passed on.
        if (-not (& $testTaniumSmartCard)) { return $null }
        $selectedCertificate = $controls.TaniumCertificateComboBox.SelectedItem
        if ($null -ne $selectedCertificate -and $selectedCertificate.Tag -is [Security.Cryptography.X509Certificates.X509Certificate2]) {
            return $selectedCertificate.Tag
        }
        return $null
    }
    # The worker variables every Tanium network action gets: the configuration, a new token copy
    # (or $null for the saved token) and the chosen client certificate (or $null).
    $newTaniumVariables = {
        param([AllowNull()][hashtable]$Values)
        $taniumVariables = @{
            Configuration     = $Configuration
            ApiToken          = (& $getTaniumToken)
            ClientCertificate = (& $getTaniumCertificate)
        }
        if ($null -ne $Values) {
            foreach ($valueName in $Values.Keys) { $taniumVariables[$valueName] = $Values[$valueName] }
        }
        return $taniumVariables
    }
    $getTaniumPayload = {
        param([Parameter(Mandatory)][object]$Outcome)
        $payloadProperty = $Outcome.PSObject.Properties['Payload']
        if ($null -ne $payloadProperty -and $payloadProperty.Value -is [hashtable]) { return $payloadProperty.Value }
        return @{}
    }
    # OnComplete for every Tanium network action: a rejected token is cleared from the box, and
    # a request that got no answer points at Test Connection, which lists where it stops.
    $applyTaniumOutcome = {
        param($Outcome, $Context)
        $taniumPayload = & $getTaniumPayload $Outcome
        if ($taniumPayload.ContainsKey('TaniumTokenRejected') -and [bool]$taniumPayload['TaniumTokenRejected']) {
            $controls.TaniumApiTokenBox.Clear()
            $controls.TaniumConnectionStatusText.Text = 'Tanium rejected the API key, so KNAT cleared the key box. The key may have expired or been deleted, or this PC is not in its trusted IP addresses. Create a new key in the Tanium Console (steps below), then enter it here.'
            & $setTaniumHelpShown $true
        }
        elseif ($taniumPayload.ContainsKey('TaniumNoAnswer') -and [bool]$taniumPayload['TaniumNoAnswer']) {
            $controls.TaniumConnectionStatusText.Text = 'The Tanium Server did not answer. Select Test Connection: it checks the path to the server step by step and says where it stops.'
        }
    }
    # Endpoint page: a computer that Connect could not reach is looked up in Tanium, which keeps
    # what it last knew about it (cached data; the computer itself is not asked anything). The
    # lookup needs a saved server address and a usable key, and starts as the follow-up of
    # Connect. Without them the Endpoint page only says where to set Tanium up.
    $queueEndpointTaniumLookup = {
        param([AllowNull()][string]$Target)
        $state.EndpointTaniumTarget = $null
        if (-not $taniumApiEnabled) { return }
        $lookupName = ([string]$Target).Trim()
        # A computer name only: the local aliases and IP addresses are not Tanium names.
        if ($lookupName -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$' -or $lookupName -match '^(localhost|[0-9.]+)$') { return }
        $serverReady = -not [string]::IsNullOrEmpty([string]$taniumSettings.ServerUrl)
        $keyReady = ([string]$state.TaniumSavedTokenState -eq 'Available') -or [bool](& $testTaniumTokenTyped)
        if (-not $serverReady -or -not $keyReady) {
            $ui.EndpointUserText.Text = 'Check the name and that the computer is on the network. Set up the Tanium tab to see what Tanium last knew about this computer.'
            return
        }
        $state.EndpointTaniumTarget = $lookupName
        $state.ChainedAction = $startEndpointTaniumLookup
    }
    $applyEndpointTaniumLookup = {
        param($Outcome, $Context)
        $lookupName = if ($null -ne $Context) { [string]$Context['Target'] } else { '' }
        # The operator may have typed another computer or connected again meanwhile.
        if ([string]$ui.EndpointStateText.Text -ne ('{0} was not reached' -f $lookupName)) { return }
        $summary = $null
        if ([string]$Outcome.Status -eq 'Completed') {
            $summary = Get-KNATGuiTaniumEndpointSummary -Record @($Outcome.RawResults) -Separator $separator
        }
        if ($null -eq $summary -or [string]$summary.State -eq 'None') {
            $ui.EndpointUserText.Text = 'Check the name and that the computer is on the network. Tanium could not be asked; open the Tanium tab and select Test Connection.'
            return
        }
        $ui.EndpointUserText.Text = [string]$summary.UserText
        $ui.EndpointSystemText.Text = [string]$summary.SystemText
        if ([string]$summary.State -eq 'Found') {
            $ui.EndpointUserText.ToolTip = 'From Tanium, because the computer did not answer. Every field Tanium returned is in the results below.'
        }
    }
    $startEndpointTaniumLookup = {
        $lookupName = [string]$state.EndpointTaniumTarget
        $state.EndpointTaniumTarget = $null
        if ($lookupName.Length -eq 0) { return }
        $ui.EndpointUserText.Text = 'The computer did not answer. Asking Tanium what it last knew about it...'
        & $runAction 'Look Up In Tanium' {
            $taniumWarnings = $null
            try {
                @(Get-KNATTaniumEndpoint -ComputerName @($lookupName) -IncludePrimaryUser -Configuration $Configuration -ApiToken $ApiToken `
                        -ClientCertificate $ClientCertificate -WarningVariable taniumWarnings -WarningAction SilentlyContinue)
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables @{ lookupName = $lookupName }) -Context @{ Target = $lookupName } -OnComplete {
            param($Outcome, $Context)
            & $applyTaniumOutcome $Outcome $Context
            & $applyEndpointTaniumLookup $Outcome $Context
        }
    }
    $refreshTaniumTokenState = {
        if (-not $taniumApiEnabled) { return }
        try {
            $taniumProvider = Get-KNATTaniumProvider -Configuration $Configuration
            $state.TaniumProviderState = $taniumProvider
            $state.TaniumSavedTokenState = [string]$taniumProvider.SavedTokenState
        }
        catch {
            $state.TaniumSavedTokenState = 'Unreadable'
        }
    }
    # The tutorial panel and its button text.
    $setTaniumHelpShown = {
        param([bool]$Shown)
        $controls.TaniumTokenHelpPanel.Visibility = if ($Shown) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        $controls.TaniumTokenHelpButton.Content = if ($Shown) { 'Hide the steps' } else { 'How to get an API key' }
    }
    # The banner says when the saved key expires: green while valid, amber inside the warning
    # days (Tanium.api.tokenExpiryWarningDays), red once expired. No date, no banner.
    $showTaniumExpiry = {
        $taniumProvider = $state.TaniumProviderState
        $expiryState = if ($null -ne $taniumProvider) { [string]$taniumProvider.TokenExpiryState } else { 'Unknown' }
        if (-not $taniumApiEnabled -or $expiryState -eq 'Unknown' -or [string]::IsNullOrEmpty($expiryState)) {
            $controls.TaniumTokenExpiryBanner.Visibility = [Windows.Visibility]::Collapsed
            $controls.TaniumTokenExpiryText.Text = ''
            return
        }
        $tone = switch ($expiryState) { 'Expired' { 'Bad' } 'ExpiringSoon' { 'Warn' } default { 'Ok' } }
        $controls.TaniumTokenExpiryBanner.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, ('{0}BackBrush' -f $tone))
        $controls.TaniumTokenExpiryText.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, ('{0}Brush' -f $tone))
        $controls.TaniumTokenExpiryText.Text = [string]$taniumProvider.TokenExpiryMessage
        $controls.TaniumTokenExpiryBanner.Visibility = [Windows.Visibility]::Visible
    }
    $showTaniumSetupStatus = {
        if (-not $taniumApiEnabled) { return }
        & $showTaniumExpiry
        $setupParts = New-Object 'System.Collections.Generic.List[string]'
        $taniumProvider = $state.TaniumProviderState
        if ($null -ne $taniumProvider -and [string]$taniumProvider.State -eq 'NotConfigured') {
            if ([string]::IsNullOrEmpty([string]$taniumSettings.ServerUrl) -and $null -eq $taniumSettings.ServerUrlProblem) {
                $controls.TaniumConnectionStatusText.Text = 'Start here: type the address of your Tanium Server and select Save Address. Then paste your API key, say when it expires, and select Test Connection.'
                return
            }
            $setupParts.Add(('The Tanium Server address is not usable: {0}' -f [string]$taniumProvider.Reason))
        }
        else {
            $setupParts.Add('Not tested in this session.')
        }
        $setupParts.Add($(switch ([string]$state.TaniumSavedTokenState) {
            'Available' { 'The key saved on this PC is used while the key box is empty.' }
            'OtherServer' { 'The key saved on this PC belongs to another Tanium Server and is ignored.' }
            'IgnoredPersistenceDisabled' { 'A key saved on this PC is ignored because Tanium.api.allowTokenPersistence is off.' }
            'Unreadable' { 'The key saved on this PC cannot be read; forget it and enter it again.' }
            default { 'Paste your API key, say when it expires, and select Test Connection.' }
        }))
        if (& $testTaniumSmartCard) {
            if ([string]::IsNullOrEmpty([string]$taniumSettings.ClientCertificateThumbprint)) {
                $setupParts.Add('Windows asks for the smart-card PIN when the server requests the client certificate.')
            }
            else {
                $setupParts.Add(('Client certificate: pinned by configuration ({0}).' -f $taniumSettings.ClientCertificateThumbprint))
            }
        }
        $controls.TaniumConnectionStatusText.Text = $setupParts -join ' '
    }
    $refreshTaniumControls = {
        $idle = -not $state.ActionRunning
        # Nothing can be asked of Tanium until a server address is saved.
        $taniumServerReady = ($taniumApiEnabled -and -not [string]::IsNullOrEmpty([string]$taniumSettings.ServerUrl))
        foreach ($taniumReadButton in @($controls.TaniumTestConnectionButton, $controls.TaniumEndpointButton,
                $controls.TaniumInstalledApplicationsButton, $controls.TaniumGroupsButton, $controls.TaniumGroupMembershipButton,
                $controls.TaniumSearchButton, $controls.TaniumLoadSensorsButton)) {
            $taniumReadButton.IsEnabled = ($idle -and $taniumServerReady)
        }
        $controls.TaniumSaveServerButton.IsEnabled = ($idle -and $taniumApiEnabled)
        $controls.TaniumFindCertificatesButton.IsEnabled = ($idle -and [bool](& $testTaniumSmartCard))
        $controls.TaniumSmartCardCheckBox.IsEnabled = ($idle -and $taniumApiEnabled)
        $controls.TaniumQuestionButton.IsEnabled = ($idle -and $taniumServerReady -and $taniumLiveQuestionsEnabled -and $controls.TaniumQuestionSensorComboBox.Items.Count -gt 0)
        $savedTokenPresent = ([string]$state.TaniumSavedTokenState -ne 'None')
        $controls.TaniumForgetTokenButton.Visibility = if ($taniumApiEnabled -and ($taniumTokenPersistenceEnabled -or $savedTokenPresent)) {
            [Windows.Visibility]::Visible
        }
        else {
            [Windows.Visibility]::Collapsed
        }
        $controls.TaniumForgetTokenButton.IsEnabled = ($idle -and $taniumApiEnabled -and $savedTokenPresent)
        $controls.TaniumTokenHintText.Visibility = if ($taniumTokenPersistenceEnabled -and [string]$state.TaniumSavedTokenState -eq 'Available') {
            [Windows.Visibility]::Visible
        }
        else {
            [Windows.Visibility]::Collapsed
        }
    }
    # Fills the certificate picker. "Automatic" lets the command choose when exactly one
    # certificate qualifies; with several, the operator picks one.
    $fillTaniumCertificates = {
        param([AllowEmptyCollection()][object[]]$Certificates)
        $certificateCombo = $controls.TaniumCertificateComboBox
        $certificateCombo.Items.Clear()
        $automaticItem = New-Object Windows.Controls.ComboBoxItem
        $automaticItem.Content = 'Automatic: the only eligible certificate'
        $null = $certificateCombo.Items.Add($automaticItem)
        $eligibleCount = 0
        foreach ($certificate in @($Certificates)) {
            if ($certificate -isnot [Security.Cryptography.X509Certificates.X509Certificate2]) { continue }
            $eligibleCount++
            $certificateName = $certificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)
            $certificateItem = New-Object Windows.Controls.ComboBoxItem
            # The issuer tells the certificates of one smart card apart (ID, PIV, e-mail).
            $issuerName = $certificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $true)
            $certificateItem.Content = '{0}{1}{4}{1}expires {2}{1}{3}' -f $certificateName, $separator,
                $certificate.NotAfter.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture), $certificate.Thumbprint.Substring(0, 8), $issuerName
            $certificateItem.ToolTip = 'Subject: {0}{3}Issuer: {1}{3}Thumbprint: {2}' -f $certificate.Subject, $certificate.Issuer, $certificate.Thumbprint, [Environment]::NewLine
            $certificateItem.Tag = $certificate
            $null = $certificateCombo.Items.Add($certificateItem)
        }
        $certificateCombo.SelectedIndex = if ($eligibleCount -eq 1) { 1 } else { 0 }
        return $eligibleCount
    }
    if (& $testTaniumSmartCard) {
        $null = & $fillTaniumCertificates @()
    }
    & $refreshTaniumTokenState
    & $showTaniumSetupStatus
    & $refreshTaniumControls
    if ($taniumApiEnabled) {
        # The tutorial starts open until a key is saved. The address is this PC's IPv4 address
        # (read from the network adapters; nothing is sent) for Tanium's trusted IP addresses.
        & $setTaniumHelpShown ([string]$state.TaniumSavedTokenState -ne 'Available')
        $controls.TaniumHelpAddressTextBox.Text = (@(Get-KNATLocalIPv4Address) -join ', ')
        # A key that is about to expire, or has expired, is reported once at startup.
        $taniumStartupProvider = $state.TaniumProviderState
        if ($null -ne $taniumStartupProvider -and [string]$taniumStartupProvider.TokenExpiryState -in @('ExpiringSoon', 'Expired')) {
            & $addHistory -Action 'Tanium API key' -Status 'Warning' -RecordCount 0 -Message ([string]$taniumStartupProvider.TokenExpiryMessage)
            & $writeStatus ([string]$taniumStartupProvider.TokenExpiryMessage) -Tone Warn -Lead 'Tanium API key'
        }
    }
    $controls.TaniumTokenHelpButton.Add_Click({
        & $setTaniumHelpShown ($controls.TaniumTokenHelpPanel.Visibility -ne [Windows.Visibility]::Visible)
    })
    $controls.TaniumCopyAddressButton.Add_Click({
        $addressText = ([string]$controls.TaniumHelpAddressTextBox.Text).Trim()
        if ($addressText.Length -eq 0) {
            & $writeStatus 'KNAT could not read the IP address of this PC. Run ipconfig, or ask your Tanium administrators which address to trust.' -Tone Warn
            return
        }
        & $copyToClipboard $addressText 'Copied the address of this PC' $addressText
    })
    # Saving the server address writes the user's settings file only. The running window then
    # uses the new address at once: the effective configuration and the Tanium settings object
    # are updated in place, so every later action reads the saved value.
    $controls.TaniumSaveServerButton.Add_Click({
        $change = & $prepareInput 'Save Tanium Server Address' {
            try {
                $saveParameters = @{ ServerUrl = [string]$controls.TaniumServerTextBox.Text; Confirm = $false }
                $userPathProperty = $Configuration.PSObject.Properties['UserConfigurationPath']
                if ($null -ne $userPathProperty -and -not [string]::IsNullOrWhiteSpace([string]$userPathProperty.Value)) {
                    $saveParameters.UserConfigurationPath = [string]$userPathProperty.Value
                }
                Set-KNATTaniumServerUrl @saveParameters
            }
            catch {
                & $failInput $controls.TaniumServerTextBox ([string]$_.Exception.Message)
            }
        }
        if ($null -eq $change) { return }
        $effectiveConfiguration['Tanium']['api']['serverUrl'] = [string]$change.ServerUrl
        $savedSettings = Get-KNATTaniumApiSettings -Configuration $effectiveConfiguration
        foreach ($settingName in @('ServerUrl', 'ServerHost', 'GraphqlUri', 'ServerUrlProblem')) {
            $taniumSettings.$settingName = $savedSettings.$settingName
        }
        $controls.TaniumServerTextBox.Text = [string]$taniumSettings.ServerUrl
        & $refreshTaniumTokenState
        & $showTaniumSetupStatus
        & $refreshTaniumControls
        $savedMessage = if ([string]::IsNullOrEmpty([string]$change.ServerUrl)) { 'The Tanium Server address was removed from your settings.' } else { 'Saved the Tanium Server address {0} in your settings on this PC.' -f [string]$change.ServerUrl }
        & $addHistory -Action 'Save Tanium Server Address' -Status 'Completed' -RecordCount 0 -Message $savedMessage
        & $writeStatus $savedMessage -Tone Ok -Lead 'Save Tanium Server Address'
    })

    # The CAC/PIV switch writes the user's settings file only, like the server address, and the
    # running window uses the new value at once. Nothing is sent to Tanium and no certificate
    # is read until the next request. A change that cannot be saved puts the box back.
    $controls.TaniumSmartCardCheckBox.Add_Click({
        $wantedMode = if ([bool]$controls.TaniumSmartCardCheckBox.IsChecked) { 'SmartCard' } else { 'None' }
        if ($state.ActionRunning) {
            & $showTaniumCertificatePicker
            return
        }
        $change = & $prepareInput 'Save Tanium Certificate Setting' {
            try {
                $saveParameters = @{ Mode = $wantedMode; Confirm = $false }
                $userPathProperty = $Configuration.PSObject.Properties['UserConfigurationPath']
                if ($null -ne $userPathProperty -and -not [string]::IsNullOrWhiteSpace([string]$userPathProperty.Value)) {
                    $saveParameters.UserConfigurationPath = [string]$userPathProperty.Value
                }
                Set-KNATTaniumClientCertificateMode @saveParameters
            }
            catch {
                & $failInput $controls.TaniumSmartCardCheckBox ([string]$_.Exception.Message)
            }
        }
        if ($null -eq $change) {
            & $showTaniumCertificatePicker
            return
        }
        $effectiveConfiguration['Tanium']['api']['clientCertificateMode'] = [string]$change.ClientCertificateMode
        $taniumSettings.ClientCertificateMode = [string]$change.ClientCertificateMode
        # A certificate chosen earlier is dropped; the picker starts again at "Automatic".
        $controls.TaniumCertificateComboBox.Items.Clear()
        if (& $testTaniumSmartCard) {
            $null = & $fillTaniumCertificates @()
        }
        & $showTaniumCertificatePicker
        & $showTaniumSetupStatus
        & $refreshTaniumControls
        $savedMessage = if (& $testTaniumSmartCard) {
            'KNAT now presents your CAC/PIV certificate to the Tanium Server; Windows asks for the PIN. Select Test Connection.'
        }
        else {
            'KNAT no longer presents a certificate to the Tanium Server.'
        }
        & $addHistory -Action 'Save Tanium Certificate Setting' -Status 'Completed' -RecordCount 0 -Message $savedMessage
        & $writeStatus $savedMessage -Tone Ok -Lead 'Save Tanium Certificate Setting'
        # A smart card usually holds several certificates, so the picker is filled at once
        # (Find Certificates reads the certificate store only; no PIN is asked for).
        if ((& $testTaniumSmartCard) -and $controls.TaniumCertificatePanel.Visibility -eq [Windows.Visibility]::Visible) {
            $controls.TaniumFindCertificatesButton.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        }
    })

    # Saving runs only after a successful Test Connection with "Remember on this PC" checked, as
    # the action queued by that test's OnComplete. It writes the local DPAPI file only.
    $startTaniumTokenSave = {
        & $runAction 'Save Tanium API Token' {
            try {
                @(Save-KNATTaniumApiToken -ApiToken $ApiToken -Configuration $Configuration -Confirm:$false)
            }
            finally {
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables @{ Configuration = $Configuration; ApiToken = (& $getTaniumToken) } -NotCancellable -OnComplete {
            param($Outcome, $Context)
            & $refreshTaniumTokenState
            & $showTaniumExpiry
            & $refreshTaniumControls
            if ($Outcome.Status -eq 'Completed') {
                # The typed copy is no longer needed: the saved key is used from here on.
                $controls.TaniumApiTokenBox.Clear()
                & $setTaniumHelpShown $false
                $controls.TaniumConnectionStatusText.Text = 'Connected, and the key is saved on this PC, encrypted for your Windows account. KNAT uses it until you select Forget Saved Key.'
            }
        }
    }
    # The wait after a live question: queued by the Ask action's OnComplete, cancellable. It
    # takes a new copy of the typed token, or uses the saved token when the question did.
    $startTaniumQuestionWait = {
        $pendingWait = $state.TaniumPendingWait
        $state.TaniumPendingWait = $null
        if ($null -eq $pendingWait) { return }
        $waitToken = $null
        if ([string]$pendingWait.TokenSource -ne 'Saved') { $waitToken = & $getTaniumToken }
        & $runAction 'Wait For Tanium Question Answers' {
            $taniumWarnings = $null
            $requestContext = $null
            try {
                $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
                $requestContext = New-KNATTaniumRequestContext -Settings $settings -ApiToken $ApiToken `
                    -ClientCertificate $ClientCertificate -TimeoutSeconds ([int]$settings.RequestTimeoutSeconds)
                $connection = @{
                    Settings        = $settings
                    ApiToken        = $requestContext.Request.ApiToken
                    TimeoutSeconds  = [int]$settings.RequestTimeoutSeconds
                    SavedCredential = ($requestContext.TokenSource -eq 'Saved')
                }
                if ($null -ne $requestContext.ClientCertificate) { $connection['ClientCertificate'] = $requestContext.ClientCertificate }
                @(Wait-KNATTaniumQuestion @connection -State $questionState -WarningVariable taniumWarnings -WarningAction SilentlyContinue)
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                # Wait-KNATTaniumQuestion closes the operation on every path it reaches; when it
                # never ran (no usable token, a stop before it began), close it here.
                if (-not $questionState.Operation.Finalized) {
                    Complete-KNATTaniumOperation -Context $questionState.Operation -Status Failed -BestEffort `
                        -Message 'KNAT could not wait for the answers. The question continues on the Tanium Server until it expires.'
                }
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $requestContext -and [string]$requestContext.TokenSource -eq 'Saved' -and $null -ne $requestContext.Request.ApiToken) {
                    $requestContext.Request.ApiToken.Dispose()
                }
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables @{
            Configuration     = $Configuration
            ApiToken          = $waitToken
            ClientCertificate = $pendingWait.ClientCertificate
            questionState     = $pendingWait.QuestionState
        } -OnComplete {
            param($Outcome, $Context)
            & $applyTaniumOutcome $Outcome $Context
            if ($Outcome.Status -eq 'Cancelled') {
                & $writeStatus 'Wait For Tanium Question Answers was cancelled. KNAT stopped waiting; the question continues on the Tanium Server until it expires.' -Tone Warn -Lead 'Wait For Tanium Question Answers'
            }
        }
    }

    $controls.TaniumFindCertificatesButton.Add_Click({
        & $runAction 'Find Tanium Client Certificates' {
            # Certificates go back through the payload; the rows shown leave the certificate
            # object out, so showing or exporting them never touches a private key.
            $certificateRows = @(Get-KNATTaniumClientCertificate -Configuration $Configuration)
            $ActionPayload.Certificates = @($certificateRows | ForEach-Object { $_.Certificate })
            @($certificateRows | Select-Object -Property Subject, Issuer, Thumbprint, FriendlyName, NotBefore, NotAfter, Eligible, Pinned)
        } -Variables @{ Configuration = $Configuration } -OnComplete {
            param($Outcome, $Context)
            if ($Outcome.Status -ne 'Completed') { return }
            $taniumPayload = & $getTaniumPayload $Outcome
            $foundCertificates = if ($taniumPayload.ContainsKey('Certificates')) { @($taniumPayload['Certificates']) } else { @() }
            $eligibleCount = & $fillTaniumCertificates $foundCertificates
            $controls.TaniumConnectionStatusText.Text = if ($eligibleCount -eq 0) {
                'No eligible client certificate was found. Insert the smart card and try again.'
            }
            elseif ($eligibleCount -eq 1) {
                'One eligible client certificate was found and selected.'
            }
            else {
                '{0} eligible client certificates were found. Choose the one to present to the Tanium Server: the certificate you pick when the Tanium Console opens in a browser.' -f $eligibleCount
            }
        }
    })
    $controls.TaniumTestConnectionButton.Add_Click({
        $request = & $prepareInput 'Test Tanium Connection' {
            & $checkTaniumToken
            $tokenTyped = & $testTaniumTokenTyped
            $rememberToken = ($taniumTokenPersistenceEnabled -and $tokenTyped -and [bool]$controls.TaniumRememberTokenCheckBox.IsChecked)
            # A new key needs its expiry; with the saved key the box may stay empty, or hold a
            # corrected date.
            $expiresOn = $null
            $expiryText = ([string]$controls.TaniumKeyExpiryTextBox.Text).Trim()
            if ($expiryText.Length -eq 0) {
                if ($tokenTyped) {
                    & $failInput $controls.TaniumKeyExpiryTextBox 'Say when this key expires: the number of days you chose in Tanium (7 if you left it empty), or the date.'
                }
            }
            else {
                try {
                    $expiresOn = ConvertTo-KNATTaniumExpiryDate -Text $expiryText
                }
                catch {
                    & $failInput $controls.TaniumKeyExpiryTextBox ([string]$_.Exception.Message)
                }
                if ($expiresOn -lt [datetime]::Now.Date) {
                    & $failInput $controls.TaniumKeyExpiryTextBox 'That date has passed. Enter the date the key you are using now expires.'
                }
            }
            [pscustomobject]@{ RememberToken = $rememberToken; ExpiresOn = $expiresOn }
        }
        if ($null -eq $request) { return }
        & $runAction 'Test Tanium Connection' {
            $taniumWarnings = $null
            try {
                # -Diagnose: when no answer comes back at all, the path to the server is checked
                # step by step (name, proxy, port, secure connection). Those steps become the
                # result rows, so the window says where the request stopped.
                $connectionTest = Test-KNATTaniumConnection -Configuration $Configuration -ApiToken $ApiToken `
                    -ClientCertificate $ClientCertificate -Diagnose -WarningVariable taniumWarnings -WarningAction SilentlyContinue
                if ([string]$connectionTest.State -eq 'TokenRejected') { $ActionPayload.TaniumTokenRejected = $true }
                $ActionPayload.ConnectionTest = $connectionTest
                if (@($connectionTest.NetworkChecks).Count -gt 0) {
                    $connectionTest.NetworkChecks
                }
                else {
                    $connectionTest | Select-Object -Property * -ExcludeProperty NetworkChecks
                }
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables) -Context @{ RememberToken = $request.RememberToken; ExpiresOn = $request.ExpiresOn } -OnComplete {
            param($Outcome, $Context)
            $taniumPayload = & $getTaniumPayload $Outcome
            $connectionTest = if ($taniumPayload.ContainsKey('ConnectionTest')) { $taniumPayload['ConnectionTest'] } else { $null }
            $testedAt = [datetime]::Now.ToString('HH:mm:ss')
            if ($null -ne $connectionTest -and [bool]$connectionTest.Succeeded) {
                $userText = [string]$connectionTest.DisplayName
                if ([string]::IsNullOrWhiteSpace($userText)) { $userText = [string]$connectionTest.UserName }
                $personaText = if ([bool]$connectionTest.DefaultPersona) { 'default persona' } else { 'persona {0}' -f [string]$connectionTest.PersonaName }
                $controls.TaniumConnectionStatusText.Text = 'Connected to {0} as {1} ({2}){3}{4} ms{3}tested {5}' -f [string]$connectionTest.Server, $userText, $personaText, $separator, $connectionTest.LatencyMs, $testedAt
                # The expiry is recorded only for a key that works. It is a date in a local file.
                if ($Context.ExpiresOn -is [datetime]) {
                    try {
                        $null = Set-KNATTaniumApiTokenExpiration -ExpiresOn $Context.ExpiresOn -Configuration $Configuration -Confirm:$false
                        $controls.TaniumKeyExpiryTextBox.Clear()
                    }
                    catch {
                        & $writeStatus ('The connection works, but the expiry date could not be saved: {0}' -f $_.Exception.Message) -Tone Warn -Lead 'Test Tanium Connection'
                    }
                    & $refreshTaniumTokenState
                    & $showTaniumExpiry
                }
                if ([bool]$Context.RememberToken -and [string]$connectionTest.TokenSource -eq 'Parameter' -and (& $testTaniumTokenTyped)) {
                    $state.ChainedAction = $startTaniumTokenSave
                }
            }
            elseif ($null -ne $connectionTest) {
                $networkChecks = @($connectionTest.NetworkChecks)
                if ($networkChecks.Count -gt 0) {
                    # The last step is the plain-words conclusion; it is also selected in the
                    # results so its full text shows in the details.
                    $controls.TaniumConnectionStatusText.Text = 'Not connected ({0}, tested {1}). {2} Each step KNAT checked is listed in the results below.' -f [string]$connectionTest.State, $testedAt, [string]$networkChecks[$networkChecks.Count - 1].Detail
                    if ($controls.ResultDataGrid.Items.Count -eq $networkChecks.Count) {
                        $controls.ResultDataGrid.SelectedIndex = $networkChecks.Count - 1
                    }
                }
                else {
                    $controls.TaniumConnectionStatusText.Text = 'Not connected ({0}, tested {1}): {2}' -f [string]$connectionTest.State, $testedAt, [string]$connectionTest.ErrorMessage
                }
            }
            & $applyTaniumOutcome $Outcome $Context
        }
    })
    $controls.TaniumForgetTokenButton.Add_Click({
        $confirmation = [Windows.MessageBox]::Show(
            $window,
            'Forget the Tanium API key saved on this PC? KNAT deletes the encrypted key file and its expiry date. The key stays valid on the Tanium Server; delete it on the API Tokens page of the Tanium Console if it may be exposed.',
            'Forget Saved Tanium API Token',
            [Windows.MessageBoxButton]::YesNo,
            [Windows.MessageBoxImage]::Warning,
            [Windows.MessageBoxResult]::No
        )
        if ($confirmation -ne [Windows.MessageBoxResult]::Yes) {
            & $writeStatus 'The saved Tanium API token was kept.'
            return
        }
        & $runAction 'Forget Saved Tanium API Token' {
            @(Remove-KNATTaniumApiToken -Confirm:$false)
        } -NotCancellable -OnComplete {
            param($Outcome, $Context)
            & $refreshTaniumTokenState
            & $showTaniumSetupStatus
            & $refreshTaniumControls
        }
    })
    # Find computers (0.24.0): one read of the data Tanium already holds, by an endpoint field or
    # by the stored reading of any sensor. The sensor row is shown only for "Any sensor...".
    $controls.TaniumSearchFieldComboBox.Add_SelectionChanged({
        $selectedField = $controls.TaniumSearchFieldComboBox.SelectedItem
        $isSensor = ($null -ne $selectedField -and [string]$selectedField.Tag -eq 'Sensor')
        $controls.TaniumSearchSensorPanel.Visibility = if ($isSensor) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
    })
    $controls.TaniumSearchSensorComboBox.Add_SelectionChanged({
        $pickedSensor = $controls.TaniumSearchSensorComboBox.SelectedItem
        if ($null -ne $pickedSensor) { $controls.TaniumSearchSensorTextBox.Text = [string]$pickedSensor }
    })
    $controls.TaniumSearchButton.Add_Click({
        $request = & $prepareInput 'Find Tanium Computers' {
            $searchField = [string]$controls.TaniumSearchFieldComboBox.SelectedItem.Tag
            $searchMatch = [string]$controls.TaniumSearchMatchComboBox.SelectedItem.Tag
            $searchSensor = $null
            if ($searchField -eq 'Sensor') {
                $searchSensor = ([string]$controls.TaniumSearchSensorTextBox.Text).Trim()
                if ($searchSensor.Length -eq 0) {
                    & $failInput $controls.TaniumSearchSensorTextBox 'Type the name of the sensor, or select Load Sensor List and pick one.'
                }
                if ($searchSensor -match '[\x00-\x1F\x7F]') {
                    & $failInput $controls.TaniumSearchSensorTextBox 'The sensor name cannot contain control characters.'
                }
            }
            $searchValue = ([string]$controls.TaniumSearchValueTextBox.Text).Trim()
            if ($searchValue.Length -eq 0) {
                & $failInput $controls.TaniumSearchValueTextBox 'Type what to look for.'
            }
            if ($searchValue -match '[\x00-\x1F\x7F]') {
                & $failInput $controls.TaniumSearchValueTextBox 'The text to look for cannot contain control characters.'
            }
            & $checkTaniumToken
            [pscustomobject]@{
                By = $searchField; Match = $searchMatch; Value = $searchValue; Sensor = $searchSensor
                IncludePrimaryUser = [bool]$controls.TaniumIncludePrimaryUserCheckBox.IsChecked
            }
        }
        if ($null -eq $request) { return }
        & $runAction 'Find Tanium Computers' {
            $taniumWarnings = $null
            try {
                $parameters = @{ By = $request.By; Value = $request.Value; Match = $request.Match; Configuration = $Configuration; ApiToken = $ApiToken; ClientCertificate = $ClientCertificate }
                if ($request.By -eq 'Sensor') { $parameters.Sensor = $request.Sensor }
                if ($request.IncludePrimaryUser) { $parameters.IncludePrimaryUser = $true }
                @(Find-KNATTaniumEndpoint @parameters -WarningVariable taniumWarnings -WarningAction SilentlyContinue)
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables @{ request = $request }) -OnComplete $applyTaniumOutcome
    })
    $controls.TaniumLoadSensorsButton.Add_Click({
        $request = & $prepareInput 'List Tanium Sensors' {
            & $checkTaniumToken
            [pscustomobject]@{ Ready = $true }
        }
        if ($null -eq $request) { return }
        & $runAction 'List Tanium Sensors' {
            $taniumWarnings = $null
            try {
                $sensorRows = @(Get-KNATTaniumSensor -Configuration $Configuration -ApiToken $ApiToken -ClientCertificate $ClientCertificate `
                        -WarningVariable taniumWarnings -WarningAction SilentlyContinue)
                # The pick list leaves out hidden sensors; the results table shows every row.
                $ActionPayload.TaniumSensorNames = @($sensorRows | Where-Object { $_.Hidden -isnot [bool] -or -not $_.Hidden } | ForEach-Object { [string]$_.Name })
                $sensorRows
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables) -OnComplete {
            param($Outcome, $Context)
            $taniumPayload = & $getTaniumPayload $Outcome
            if ($taniumPayload.ContainsKey('TaniumSensorNames')) {
                $controls.TaniumSearchSensorComboBox.Items.Clear()
                foreach ($listedSensor in @($taniumPayload['TaniumSensorNames'])) {
                    $null = $controls.TaniumSearchSensorComboBox.Items.Add([string]$listedSensor)
                }
                $controls.TaniumSearchSensorComboBox.IsEnabled = ($controls.TaniumSearchSensorComboBox.Items.Count -gt 0)
            }
            & $applyTaniumOutcome $Outcome $Context
        }
    })
    $controls.TaniumEndpointButton.Add_Click({
        $request = & $prepareInput 'Look Up Tanium Endpoints' {
            $names = ConvertFrom-KNATGuiTaniumInput -Text $controls.TaniumComputerNameTextBox.Text -Kind ComputerList `
                -Maximum $taniumSettings.MaximumLookupNames -LimitName 'Tanium.api.maximumLookupNames' -Field $controls.TaniumComputerNameTextBox
            if (-not $names.Succeeded) { & $failInput $names.Field $names.Message }
            & $checkTaniumToken
            [pscustomobject]@{ Names = $names.Values; IncludePrimaryUser = [bool]$controls.TaniumIncludePrimaryUserCheckBox.IsChecked }
        }
        if ($null -eq $request) { return }
        & $runAction 'Look Up Tanium Endpoints' {
            $taniumWarnings = $null
            try {
                $parameters = @{ ComputerName = $request.Names; Configuration = $Configuration; ApiToken = $ApiToken; ClientCertificate = $ClientCertificate }
                if ($request.IncludePrimaryUser) { $parameters.IncludePrimaryUser = $true }
                @(Get-KNATTaniumEndpoint @parameters -WarningVariable taniumWarnings -WarningAction SilentlyContinue)
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables @{ request = $request }) -OnComplete $applyTaniumOutcome
    })
    $controls.TaniumInstalledApplicationsButton.Add_Click({
        $request = & $prepareInput 'Get Tanium Installed Applications' {
            $computer = ConvertFrom-KNATGuiTaniumInput -Text $controls.TaniumComputerNameTextBox.Text -Kind Computer -Field $controls.TaniumComputerNameTextBox
            if (-not $computer.Succeeded) { & $failInput $computer.Field $computer.Message }
            $filter = ConvertFrom-KNATGuiTaniumInput -Text $controls.TaniumApplicationFilterTextBox.Text -Kind ApplicationFilter -Field $controls.TaniumApplicationFilterTextBox
            if (-not $filter.Succeeded) { & $failInput $filter.Field $filter.Message }
            & $checkTaniumToken
            [pscustomobject]@{ ComputerName = [string]$computer.Value; NameFilter = $filter.Value }
        }
        if ($null -eq $request) { return }
        & $runAction 'Get Tanium Installed Applications' {
            $taniumWarnings = $null
            try {
                $parameters = @{ ComputerName = $request.ComputerName; Configuration = $Configuration; ApiToken = $ApiToken; ClientCertificate = $ClientCertificate }
                if ($null -ne $request.NameFilter) { $parameters.NameFilter = [string]$request.NameFilter }
                @(Get-KNATTaniumInstalledApplication @parameters -WarningVariable taniumWarnings -WarningAction SilentlyContinue)
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables @{ request = $request }) -OnComplete $applyTaniumOutcome
    })
    $controls.TaniumGroupsButton.Add_Click({
        $request = & $prepareInput 'List Tanium Computer Groups' {
            $group = ConvertFrom-KNATGuiTaniumInput -Text $controls.TaniumGroupNameTextBox.Text -Kind GroupName -Field $controls.TaniumGroupNameTextBox
            if (-not $group.Succeeded) { & $failInput $group.Field $group.Message }
            & $checkTaniumToken
            $match = 'Exact'
            if ($null -ne $controls.TaniumGroupNameMatchComboBox.SelectedItem) { $match = [string]$controls.TaniumGroupNameMatchComboBox.SelectedItem.Tag }
            [pscustomobject]@{ Name = $group.Value; NameMatch = $match }
        }
        if ($null -eq $request) { return }
        & $runAction 'List Tanium Computer Groups' {
            $taniumWarnings = $null
            try {
                $parameters = @{ Configuration = $Configuration; ApiToken = $ApiToken; ClientCertificate = $ClientCertificate }
                if ($null -ne $request.Name) {
                    $parameters.Name = [string]$request.Name
                    $parameters.NameMatch = [string]$request.NameMatch
                }
                @(Get-KNATTaniumComputerGroup @parameters -WarningVariable taniumWarnings -WarningAction SilentlyContinue)
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables @{ request = $request }) -OnComplete $applyTaniumOutcome
    })
    $controls.TaniumGroupMembershipButton.Add_Click({
        $request = & $prepareInput 'Get Tanium Groups For Computer' {
            $computer = ConvertFrom-KNATGuiTaniumInput -Text $controls.TaniumComputerNameTextBox.Text -Kind Computer -Field $controls.TaniumComputerNameTextBox
            if (-not $computer.Succeeded) { & $failInput $computer.Field $computer.Message }
            & $checkTaniumToken
            [pscustomobject]@{ ComputerName = [string]$computer.Value }
        }
        if ($null -eq $request) { return }
        & $runAction 'Get Tanium Groups For Computer' {
            $taniumWarnings = $null
            try {
                @(Get-KNATTaniumComputerGroup -ComputerName $request.ComputerName -Configuration $Configuration -ApiToken $ApiToken `
                    -ClientCertificate $ClientCertificate -WarningVariable taniumWarnings -WarningAction SilentlyContinue)
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables @{ request = $request }) -OnComplete $applyTaniumOutcome
    })
    $controls.TaniumQuestionButton.Add_Click({
        $request = & $prepareInput 'Ask Tanium Live Question' {
            $targets = ConvertFrom-KNATGuiTaniumInput -Text $controls.TaniumQuestionTargetsTextBox.Text -Kind ComputerList `
                -Maximum $taniumSettings.LiveQuestionMaximumTargets -LimitName 'Tanium.api.liveQuestion.maximumTargets' -Field $controls.TaniumQuestionTargetsTextBox
            if (-not $targets.Succeeded) { & $failInput $targets.Field $targets.Message }
            $sensor = [string]$controls.TaniumQuestionSensorComboBox.SelectedItem
            if ([string]::IsNullOrWhiteSpace($sensor) -or @($taniumSettings.SensorAllowList) -notcontains $sensor) {
                & $failInput $controls.TaniumQuestionSensorComboBox 'Choose a sensor from the allow-list.'
            }
            & $checkTaniumToken
            [pscustomobject]@{ Targets = $targets.Values; Sensor = $sensor }
        }
        if ($null -eq $request) { return }
        $confirmationText = Get-KNATGuiTaniumQuestionConfirmationText -ComputerName $request.Targets -Sensor $request.Sensor `
            -MaximumWaitSeconds $taniumSettings.MaximumWaitSeconds -ServerHost $taniumSettings.ServerHost
        $confirmation = [Windows.MessageBox]::Show(
            $window,
            $confirmationText,
            'Confirm Live Tanium Question',
            [Windows.MessageBoxButton]::YesNo,
            [Windows.MessageBoxImage]::Warning,
            [Windows.MessageBoxResult]::No
        )
        if ($confirmation -ne [Windows.MessageBoxResult]::Yes) {
            & $writeStatus 'The live Tanium question was not asked. Nothing was sent to the Tanium Server.'
            return
        }
        & $runAction 'Ask Tanium Live Question' {
            $taniumWarnings = $null
            $requestContext = $null
            try {
                $settings = Get-KNATTaniumApiSettings -Configuration $Configuration
                Assert-KNATTaniumApiGate -Settings $settings -LiveQuestion
                $question = Resolve-KNATTaniumQuestionRequest -Settings $settings -ComputerName $request.Targets -Sensor $request.Sensor
                $requestContext = New-KNATTaniumRequestContext -Settings $settings -ApiToken $ApiToken `
                    -ClientCertificate $ClientCertificate -TimeoutSeconds ([int]$settings.RequestTimeoutSeconds)
                $connection = @{
                    Settings        = $settings
                    ApiToken        = $requestContext.Request.ApiToken
                    TimeoutSeconds  = [int]$settings.RequestTimeoutSeconds
                    SavedCredential = ($requestContext.TokenSource -eq 'Saved')
                }
                if ($null -ne $requestContext.ClientCertificate) { $connection['ClientCertificate'] = $requestContext.ClientCertificate }
                $questionState = Start-KNATTaniumQuestion @connection -ComputerName $question.Targets -Sensor $question.Sensor `
                    -StableWaitSeconds $question.StableWaitSeconds -MaximumWaitSeconds $question.MaximumWaitSeconds `
                    -WarningVariable taniumWarnings -WarningAction SilentlyContinue
                $ActionPayload.QuestionState = $questionState
                $ActionPayload.TokenSource = [string]$requestContext.TokenSource
                $ActionPayload.ClientCertificate = $requestContext.ClientCertificate
                [pscustomobject]@{
                    OperationId        = $questionState.OperationId
                    Status             = 'Issued'
                    Sensor             = $questionState.Sensor
                    Computers          = (@($questionState.Targets) -join ', ')
                    Server             = $questionState.ServerHost
                    MaximumWaitSeconds = $questionState.MaximumWaitSeconds
                    Note               = 'The question was issued. KNAT now waits for the answers; the wait can be cancelled, the question cannot.'
                }
            }
            catch {
                if ([string]$_.FullyQualifiedErrorId -like 'KNAT_TANIUM_TOKEN_REJECTED*') { $ActionPayload.TaniumTokenRejected = $true }
                if ([string]$_.FullyQualifiedErrorId -match '^KNAT_TANIUM_(UNREACHABLE|CONNECTION_CLOSED|PROXY|TIMEOUT|TLS_TRUST|TLS_HANDSHAKE)') { $ActionPayload.TaniumNoAnswer = $true }
                throw
            }
            finally {
                $ActionPayload.Warnings = @(@($taniumWarnings) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.Message })
                if ($null -ne $requestContext -and [string]$requestContext.TokenSource -eq 'Saved' -and $null -ne $requestContext.Request.ApiToken) {
                    $requestContext.Request.ApiToken.Dispose()
                }
                if ($null -ne $ApiToken) { $ApiToken.Dispose() }
            }
        } -Variables (& $newTaniumVariables @{ request = $request }) -NotCancellable -OnComplete {
            param($Outcome, $Context)
            & $applyTaniumOutcome $Outcome $Context
            $taniumPayload = & $getTaniumPayload $Outcome
            if ($Outcome.Status -eq 'Completed' -and $taniumPayload.ContainsKey('QuestionState') -and $null -ne $taniumPayload['QuestionState']) {
                $state.TaniumPendingWait = [pscustomobject]@{
                    QuestionState     = $taniumPayload['QuestionState']
                    TokenSource       = [string]$taniumPayload['TokenSource']
                    ClientCertificate = $taniumPayload['ClientCertificate']
                }
                $state.ChainedAction = $startTaniumQuestionWait
            }
        }
    })
    $controls.ExportButton.Add_Click({
        if ($state.ActionRunning) { return }
        if ($state.LastResults.Count -eq 0) {
            & $writeStatus 'There are no successful results to export.'
            return
        }
        try {
            $dialog = New-Object Microsoft.Win32.SaveFileDialog
            $dialog.Title = 'Export KNAT results'
            $dialog.Filter = 'JSON document (*.json)|*.json|CSV document (*.csv)|*.csv'
            $dialog.FilterIndex = 1
            $dialog.DefaultExt = '.json'
            $dialog.AddExtension = $true
            $dialog.OverwritePrompt = $true
            $dialog.InitialDirectory = Get-KNATDataRoot -EnsureExists
            $accepted = $dialog.ShowDialog($window)
            if ($accepted -ne $true) {
                & $writeStatus 'Export canceled.'
                return
            }
            $format = if ([IO.Path]::GetExtension($dialog.FileName) -ieq '.csv') { 'Csv' } else { 'Json' }
            $artifact = Export-KNATGuiResult -InputObject $state.LastResults -Path $dialog.FileName -Format $format
            $state.ActionCount++
            $state.ExportCount++
            $state.LastAction = 'Export Results'
            & $addHistory -Action 'Export Results' -Status 'Completed' -RecordCount $artifact.RecordCount -Message $artifact.Path
            & $writeStatus "Exported $($artifact.RecordCount) result(s) to $($artifact.Path)" -Tone Ok
        }
        catch {
            $message = $_.Exception.Message
            $state.ActionCount++
            $state.LastAction = 'Export Results'
            & $addHistory -Action 'Export Results' -Status 'Failed' -RecordCount 0 -Message $message
            & $writeStatus "Export failed: $message" -Tone Bad
        }
    })
    $controls.ClearButton.Add_Click({
        if ($state.ActionRunning) { return }
        & $setResults -Value @() -Summary 'No results.'
        & $resetEmptyState
        & $clearAllInvalid
        $state.LastHealthResults = @()
        $state.DRAGroupMovePlan = $null
        $state.DRAGroupMovePlanPathText = $null
        $state.DRAGroupMoveImportedPlan = $null
        $state.DRAGroupMoveExecuted = $false
        $state.DRAGroupMoveInputsDirty = $false
        $state.DRAGroupMoveOperationId = $null
        $controls.DRAGroupMoveOperationIdTextBox.Text = ''
        $controls.DRAGroupMoveConfirmationTextBox.Text = ''
        $controls.DRAGroupMoveStatusText.Text = if ($draEnabled) { 'Select or re-import a local DRA group-move CSV plan.' } else { 'DRA integration is parked in effective configuration.' }
        & $refreshDraGroupMoveControls
        $controls.HealthReportButton.IsEnabled = $false
        & $writeStatus 'Results cleared. Session history and the Operations list were kept.'
    })
    # Shared Table: generated columns are capped in width; long text is trimmed with the full
    # value in a tooltip. Status, State and Severity columns (and names ending in State) show
    # their words as pills; names and identifiers use the monospace face.
    $monoColumnNames = @('Name', 'ComputerName', 'SamAccountName', 'DistinguishedName', 'DNSHostName', 'UserPrincipalName',
                         'OperationId', 'ObjectGUID', 'ObjectSid', 'SID')
    $controls.ResultDataGrid.Add_AutoGeneratingColumn({
        $generatedName = [string]$args[1].PropertyName
        # Several rows: only the key columns, unless "All columns" is checked.
        if ($null -ne $state.ResultKeyColumns -and -not $state.ResultKeyColumns.Contains($generatedName)) {
            $args[1].Cancel = $true
            return
        }
        $column = $args[1].Column
        $column.Header = ConvertTo-KNATGuiFriendlyLabel -Name $generatedName
        $column.MaxWidth = 480
        if ($column -is [Windows.Controls.DataGridTextColumn]) {
            $column.ElementStyle = $window.Resources['TrimmedCellText']
            $propertyName = [string]$args[1].PropertyName
            if ($propertyName -match '^(Status|Severity|Outcome)$' -or $propertyName -match 'State$') {
                $column.CellStyle = $window.Resources['StatusCell']
            }
            elseif ($monoColumnNames -contains $propertyName) {
                $column.ElementStyle = $window.Resources['MonoCellText']
            }
        }
    })

    # Keyboard: Enter in a field runs that field's read-only action. Actions that write or
    # submit (health report, support bundle, DRA handoff, group moves) are never mapped.
    $enterActions = @{
        TargetTextBox                      = 'EndpointConnectButton'
        EndpointServiceNameTextBox         = 'EndpointServiceListButton'
        EndpointProcessTextBox             = 'EndpointProcessListButton'
        EndpointFilterTextBox              = 'EndpointInventoryButton'
        EndpointLookbackDaysTextBox        = 'EndpointInventoryButton'
        HealthDiskWarningTextBox           = 'HealthAssessmentButton'
        HealthDiskCriticalTextBox          = 'HealthAssessmentButton'
        HealthMaximumHotFixesTextBox       = 'HealthAssessmentButton'
        DirectoryQueryTextBox              = 'DirectorySearchButton'
        DirectoryDodIdTextBox              = 'DirectorySearchButton'
        DirectoryGivenNameTextBox          = 'DirectorySearchButton'
        DirectorySurnameTextBox            = 'DirectorySearchButton'
        DirectoryOrganizationTextBox       = 'DirectorySearchButton'
        DirectoryIdentityTextBox           = 'DirectoryDetailButton'
        DirectoryDifferenceIdentityTextBox = 'DirectoryCompareButton'
        DirectoryReportQueryTextBox        = 'DirectoryReportButton'
        DirectoryInactiveDaysTextBox       = 'DirectoryReportButton'
        OperationsRootTextBox              = 'OperationsRefreshButton'
        OperationsTailTextBox              = 'OperationsRefreshButton'
        OperationsFunctionTextBox          = 'OperationsRefreshButton'
        OperationsOperationIdTextBox       = 'OperationsDetailButton'
        DRAQueryDomainTextBox              = 'DRAQueryButton'
        DRAQueryIdentityTextBox            = 'DRAQueryButton'
        DRARestServerTextBox               = 'DRAQueryButton'
        DRAQueryAttributesTextBox          = 'DRAQueryButton'
        DRAQueryTimeoutTextBox             = 'DRAQueryButton'
        TaniumSearchValueTextBox           = 'TaniumSearchButton'
        TaniumSearchSensorTextBox          = 'TaniumSearchButton'
        TaniumComputerNameTextBox          = 'TaniumEndpointButton'
        TaniumApplicationFilterTextBox     = 'TaniumInstalledApplicationsButton'
        TaniumGroupNameTextBox             = 'TaniumGroupsButton'
    }
    $invokeEnterAction = {
        param([Parameter(Mandatory)][object]$Source)
        if ($state.ActionRunning) { return $false }
        $buttonName = $enterActions[[string]$Source.Name]
        if ([string]::IsNullOrEmpty($buttonName)) { return $false }
        $button = $controls[$buttonName]
        if (-not $button.IsEnabled) { return $false }
        $button.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        return $true
    }
    foreach ($enterSourceName in @($enterActions.Keys)) {
        $controls[$enterSourceName].Add_KeyDown({
            $keyArgs = $args[1]
            if ($keyArgs.Key -eq [Windows.Input.Key]::Return -and [Windows.Input.Keyboard]::Modifiers -eq [Windows.Input.ModifierKeys]::None) {
                $keyArgs.Handled = [bool](& $invokeEnterAction $args[0])
            }
        })
    }
    # Title bar: KNAT draws its own (WindowChrome), so the caption buttons call the system commands.
    $ui.TitleMinimizeButton.Add_Click({ [Windows.SystemCommands]::MinimizeWindow($window) })
    $ui.TitleMaximizeButton.Add_Click({
        if ($window.WindowState -eq [Windows.WindowState]::Maximized) { [Windows.SystemCommands]::RestoreWindow($window) }
        else { [Windows.SystemCommands]::MaximizeWindow($window) }
    })
    $ui.TitleCloseButton.Add_Click({ [Windows.SystemCommands]::CloseWindow($window) })

    # Moves keyboard focus once pending input and layout are done (after a menu or overlay closes).
    $focusLater = {
        param([Parameter(Mandatory)][object]$Element)
        $state.FocusAfter = $Element
        $null = $window.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Input, [Action]{
            $focusTarget = $state.FocusAfter
            $state.FocusAfter = $null
            if ($null -ne $focusTarget -and $focusTarget.IsVisible -and $focusTarget.IsEnabled) {
                $null = $focusTarget.Focus()
                if ($focusTarget -is [Windows.Controls.TextBox]) { $focusTarget.SelectAll() }
            }
        })
    }

    # Overlays and the toast rise in with their RisePanel style and fade out in 100 ms; with
    # Windows animation effects off they appear and disappear at once.
    $showLayer = {
        param([Parameter(Mandatory)][object]$Layer)
        $Layer.BeginAnimation([Windows.UIElement]::OpacityProperty, $null)
        $Layer.Opacity = 1
        $Layer.IsHitTestVisible = (-not [object]::ReferenceEquals($Layer, $ui.ToastHost))
        $Layer.Visibility = [Windows.Visibility]::Visible
    }
    $hideLayer = {
        param([Parameter(Mandatory)][object]$Layer)
        if ($Layer.Visibility -ne [Windows.Visibility]::Visible) { return }
        $Layer.IsHitTestVisible = $false
        if (-not $animate) {
            $Layer.Visibility = [Windows.Visibility]::Collapsed
            return
        }
        $fade = New-Object Windows.Media.Animation.DoubleAnimation
        $fade.To = 0.0
        $fade.Duration = New-Object Windows.Duration ([TimeSpan]::FromMilliseconds(100))
        $fade.Add_Completed({
            foreach ($fadedLayer in @($ui.CommandPaletteOverlay, $ui.ShortcutSheetOverlay, $ui.ToastHost)) {
                if ($fadedLayer.Visibility -eq [Windows.Visibility]::Visible -and $fadedLayer.Opacity -le 0.01) {
                    $fadedLayer.Visibility = [Windows.Visibility]::Collapsed
                    $fadedLayer.BeginAnimation([Windows.UIElement]::OpacityProperty, $null)
                }
            }
        })
        $Layer.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
    }

    # Toast: a short confirmation above the status bar (for example "Copied CcmExec") that
    # screen readers announce; it hides itself after 2 seconds.
    $toastTimer = New-Object Windows.Threading.DispatcherTimer
    $toastTimer.Interval = [TimeSpan]::FromMilliseconds(2000)
    $toastTimer.Add_Tick({
        $toastTimer.Stop()
        & $hideLayer $ui.ToastHost
    })
    $showToast = {
        param([Parameter(Mandatory)][string]$Text, [AllowNull()][string]$Value)
        $firstLine = ''
        if (-not [string]::IsNullOrEmpty($Value)) { $firstLine = ($Value -split "`r?`n")[0] }
        $ui.ToastText.Text = $Text
        $ui.ToastValueText.Text = $firstLine
        $ui.ToastValueText.Visibility = if ([string]::IsNullOrEmpty($firstLine)) { [Windows.Visibility]::Collapsed } else { [Windows.Visibility]::Visible }
        [Windows.Automation.AutomationProperties]::SetName($ui.ToastText, ('{0} {1}' -f $Text, $firstLine).Trim())
        & $showLayer $ui.ToastHost
        & $announce $ui.ToastText
        $toastTimer.Stop()
        $toastTimer.Start()
    }

    # Results table copy: Copy value and Copy row from the right-click menu (or the Menu key),
    # Copy selected rows with Ctrl+C (the table's own copy). Each is confirmed by a toast.
    $copyToClipboard = {
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][string]$ToastText, [AllowNull()][string]$ToastValue)
        try {
            [Windows.Clipboard]::SetText($Text)
            & $showToast $ToastText $ToastValue
        }
        catch {
            & $writeStatus "Nothing was copied. The clipboard could not be opened: $($_.Exception.Message)" -Tone Warn
        }
    }
    $findCell = {
        param([AllowNull()][object]$Element)
        $node = $Element
        while ($null -ne $node -and -not ($node -is [Windows.Controls.DataGridCell])) {
            if ($node -is [Windows.Media.Visual]) { $node = [Windows.Media.VisualTreeHelper]::GetParent($node) }
            elseif ($node -is [Windows.FrameworkContentElement]) { $node = $node.Parent }
            else { $node = $null }
        }
        return $node
    }
    $getCellText = {
        param([Parameter(Mandatory)][object]$Cell)
        if ($Cell.Content -is [Windows.Controls.TextBlock]) { return [string]$Cell.Content.Text }
        return [string]$Cell.Column.OnCopyingCellClipboardContent($Cell.DataContext)
    }
    $controls.ResultDataGrid.Add_PreviewMouseRightButtonDown({
        # Right-click selects the row under the pointer (unless it is already selected).
        $cell = & $findCell $args[1].OriginalSource
        if ($null -eq $cell) { return }
        $row = [Windows.Controls.DataGridRow]::GetRowContainingElement($cell)
        if ($null -ne $row -and -not $row.IsSelected) {
            $controls.ResultDataGrid.UnselectAll()
            $row.IsSelected = $true
        }
        $null = $cell.Focus()
    })
    # A result row that is a computer (a Tanium endpoint, or an Active Directory computer with
    # a DNS name) can be opened in the Endpoint tab: double-click, or "Open in Endpoint".
    $getResultComputerName = {
        param([AllowNull()][object]$Row)
        if ($null -eq $Row -or $Row -isnot [pscustomobject]) { return $null }
        $rowProperties = $Row.PSObject.Properties
        $candidate = $null
        if ($null -ne $rowProperties['TaniumId'] -and $null -ne $rowProperties['Name']) { $candidate = [string]$rowProperties['Name'].Value }
        elseif ($null -ne $rowProperties['DNSHostName']) { $candidate = [string]$rowProperties['DNSHostName'].Value }
        if ([string]::IsNullOrWhiteSpace($candidate)) { return $null }
        $candidate = $candidate.Trim()
        # Only a plain host name or fully qualified name goes into the target box.
        if ($candidate.Length -gt 255 -or $candidate -notmatch '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$') { return $null }
        return $candidate
    }
    $openResultInEndpoint = {
        param([AllowNull()][object]$Row)
        $computerName = & $getResultComputerName $Row
        if ($null -eq $computerName) { return $false }
        if ($state.ActionRunning) {
            & $writeStatus 'Wait for the running action to finish, then open the computer.' -Tone Warn
            return $true
        }
        # The same steps as choosing a computer in the command list: its page, then connect.
        $controls.WorkspaceTabControl.SelectedItem = $ui.EndpointWorkspaceTabItem
        $controls.TargetTextBox.Text = $computerName
        & $showEndpointView 'Home' -NoFocus
        & $focusLater $controls.TargetTextBox
        if ($controls.EndpointConnectButton.IsEnabled) {
            $controls.EndpointConnectButton.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        }
        return $true
    }
    $controls.ResultDataGrid.Add_MouseDoubleClick({
        # Only a double-click on a cell counts (not on a header, a group, or the scroll bar).
        $cell = & $findCell $args[1].OriginalSource
        if ($null -eq $cell) { return }
        $row = [Windows.Controls.DataGridRow]::GetRowContainingElement($cell)
        if ($null -eq $row) { return }
        if (& $openResultInEndpoint $row.Item) { $args[1].Handled = $true }
    })
    $ui.ResultOpenEndpointMenuItem.Add_Click({
        $null = & $openResultInEndpoint $controls.ResultDataGrid.SelectedItem
    })
    $controls.ResultDataGrid.Add_ContextMenuOpening({
        $menuArgs = $args[1]
        if ($controls.ResultDataGrid.Items.Count -eq 0) {
            $menuArgs.Handled = $true
            return
        }
        $cell = & $findCell $menuArgs.OriginalSource
        if ($null -eq $cell) { $cell = & $findCell ([Windows.Input.Keyboard]::FocusedElement) }
        $state.ContextCell = $cell
        $ui.ResultCopyValueMenuItem.IsEnabled = ($null -ne $cell)
        $ui.ResultCopyRowMenuItem.IsEnabled = ($null -ne $cell)
        $ui.ResultCopyRowsMenuItem.IsEnabled = ($controls.ResultDataGrid.SelectedItems.Count -gt 0)
        $ui.ResultExportMenuItem.IsEnabled = $controls.ExportButton.IsEnabled
        $openable = ($null -ne (& $getResultComputerName $controls.ResultDataGrid.SelectedItem))
        $ui.ResultOpenEndpointMenuItem.Visibility = if ($openable) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
    })
    $ui.ResultCopyValueMenuItem.Add_Click({
        if ($null -eq $state.ContextCell) { return }
        $cellText = & $getCellText $state.ContextCell
        if ([string]::IsNullOrEmpty($cellText)) { & $copyToClipboard '' 'Copied an empty value' $null }
        else { & $copyToClipboard $cellText 'Copied' $cellText }
    })
    $ui.ResultCopyRowMenuItem.Add_Click({
        if ($null -eq $state.ContextCell) { return }
        $row = [Windows.Controls.DataGridRow]::GetRowContainingElement($state.ContextCell)
        if ($null -eq $row) { return }
        # One "Column: value" line per column, in the order shown.
        $rowLines = New-Object 'System.Collections.Generic.List[string]'
        $firstValue = $null
        foreach ($column in @($controls.ResultDataGrid.Columns | Sort-Object -Property DisplayIndex)) {
            $cellContent = $column.GetCellContent($row)
            $cellText = ''
            if ($cellContent -is [Windows.Controls.TextBlock]) { $cellText = [string]$cellContent.Text }
            if ($null -eq $firstValue) { $firstValue = $cellText }
            $rowLines.Add(('{0}: {1}' -f [string]$column.Header, $cellText))
        }
        & $copyToClipboard ($rowLines -join [Environment]::NewLine) 'Copied row' $firstValue
    })
    $ui.ResultCopyRowsMenuItem.Add_Click({
        try {
            [Windows.Input.ApplicationCommands]::Copy.Execute($null, $controls.ResultDataGrid)
        }
        catch {
            & $writeStatus "Nothing was copied. The clipboard could not be opened: $($_.Exception.Message)" -Tone Warn
        }
    })
    $controls.ResultDataGrid.AddHandler([Windows.Input.CommandManager]::ExecutedEvent, [Windows.Input.ExecutedRoutedEventHandler]{
        param($commandSender, $commandArgs)
        if ([object]::ReferenceEquals($commandArgs.Command, [Windows.Input.ApplicationCommands]::Copy)) {
            $rowCount = $controls.ResultDataGrid.SelectedItems.Count
            $rowWord = if ($rowCount -eq 1) { 'row' } else { 'rows' }
            & $showToast ('Copied {0} {1}' -f $rowCount, $rowWord) $null
        }
    }, $true)
    $ui.ResultExportMenuItem.Add_Click({
        if ($controls.ExportButton.IsEnabled) {
            $controls.ExportButton.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        }
    })

    # Recent computers menu: the Recent button beside Target, or Alt+Down in the target field.
    $recentMenu = New-Object Windows.Controls.ContextMenu
    $recentMenu.Placement = [Windows.Controls.Primitives.PlacementMode]::Bottom
    $ui.TargetRecentButton.ContextMenu = $recentMenu
    $useRecentTarget = {
        param([Parameter(Mandatory)][string]$Name)
        $targetBox = $state.RecentMenuTarget
        if ($null -eq $targetBox) { $targetBox = $controls.TargetTextBox }
        $targetBox.Text = $Name
        & $focusLater $targetBox
    }
    $fillRecentMenu = {
        param([Parameter(Mandatory)][object]$TargetBox)
        $state.RecentMenuTarget = $TargetBox
        $recentMenu.PlacementTarget = $TargetBox
        $recentMenu.Items.Clear()
        if ($state.RecentTargets.Count -eq 0) {
            $emptyItem = New-Object Windows.Controls.MenuItem
            $emptyItem.Header = 'No computers used in this session yet'
            $emptyItem.IsEnabled = $false
            $null = $recentMenu.Items.Add($emptyItem)
        }
        foreach ($recent in $state.RecentTargets) {
            $nameText = New-Object Windows.Controls.TextBlock
            $nameText.Text = [string]$recent.Name
            $nameText.FontFamily = $window.Resources['MonoFont']
            # The menu grows up to its maximum width; a longer name ends in an ellipsis and the
            # full name is in the tooltip.
            $nameText.TextTrimming = [Windows.TextTrimming]::CharacterEllipsis
            $recentItem = New-Object Windows.Controls.MenuItem
            $recentItem.Header = $nameText
            $recentItem.ToolTip = [string]$recent.Name
            $recentItem.InputGestureText = 'last used {0}' -f $recent.UsedAt.ToString('HH:mm')
            $recentItem.Tag = [string]$recent.Name
            [Windows.Automation.AutomationProperties]::SetName($recentItem, [string]$recent.Name)
            $recentItem.Add_Click({ & $useRecentTarget ([string]$args[0].Tag) })
            $null = $recentMenu.Items.Add($recentItem)
        }
    }
    $recentMenu.Add_Opened({
        foreach ($menuEntry in $recentMenu.Items) {
            if ($menuEntry -is [Windows.Controls.MenuItem] -and $menuEntry.IsEnabled) {
                $null = $menuEntry.Focus()
                break
            }
        }
    })
    $ui.TargetRecentButton.Add_ContextMenuOpening({ & $fillRecentMenu $controls.TargetTextBox })
    $ui.TargetRecentButton.Add_Click({
        & $fillRecentMenu $controls.TargetTextBox
        $recentMenu.IsOpen = $true
    })
    foreach ($recentBox in @($controls.TargetTextBox)) {
        $recentBox.Add_PreviewKeyDown({
            $keyArgs = $args[1]
            if ($keyArgs.Key -eq [Windows.Input.Key]::System -and $keyArgs.SystemKey -eq [Windows.Input.Key]::Down) {
                & $fillRecentMenu $args[0]
                $recentMenu.IsOpen = $true
                $keyArgs.Handled = $true
            }
        })
    }

    # Ctrl+K command palette and F1 shortcut sheet. While one is open, Esc closes it, Tab stays
    # inside it, Alt shortcuts cannot press buttons behind it, and focus returns where it was.
    $openOverlay = {
        param([Parameter(Mandatory)][object]$Overlay)
        if ($null -eq $state.OpenOverlay) {
            $state.OverlayReturnFocus = [Windows.Input.Keyboard]::FocusedElement
        }
        elseif (-not [object]::ReferenceEquals($state.OpenOverlay, $Overlay)) {
            & $hideLayer $state.OpenOverlay
        }
        $state.OpenOverlay = $Overlay
        & $showLayer $Overlay
        $Overlay.UpdateLayout()
    }
    $closeOverlay = {
        $openLayer = $state.OpenOverlay
        if ($null -eq $openLayer) { return }
        $returnFocus = $state.OverlayReturnFocus
        $state.OpenOverlay = $null
        $state.OverlayReturnFocus = $null
        & $hideLayer $openLayer
        # The command bar is emptied when its list closes.
        if ([object]::ReferenceEquals($openLayer, $ui.CommandPaletteOverlay)) { $ui.CommandPaletteTextBox.Text = '' }
        if ([object]::ReferenceEquals($returnFocus, $ui.CommandPaletteTextBox)) { $returnFocus = $null }
        if ($returnFocus -is [Windows.UIElement] -and $returnFocus.IsVisible -and $returnFocus.IsEnabled) {
            $null = $returnFocus.Focus()
        }
        elseif ($null -ne $controls.WorkspaceTabControl.SelectedItem) {
            $null = $controls.WorkspaceTabControl.SelectedItem.Focus()
        }
    }
    # A button's label, Alt access key and icon, read from its content: a string such as
    # "Computer _Summary", or a panel holding an AccessText and an optional icon Path.
    $describeButton = {
        param([Parameter(Mandatory)][object]$Button)
        $buttonText = $null
        $buttonIcon = $null
        if ($Button.Content -is [string]) {
            $buttonText = [string]$Button.Content
        }
        else {
            $pending = New-Object 'System.Collections.Generic.Queue[object]'
            $pending.Enqueue($Button.Content)
            while ($pending.Count -gt 0) {
                $node = $pending.Dequeue()
                if ($null -eq $node) { continue }
                if ($node -is [Windows.Controls.AccessText] -and $null -eq $buttonText) { $buttonText = [string]$node.Text }
                elseif ($node -is [Windows.Controls.TextBlock] -and $null -eq $buttonText) { $buttonText = [string]$node.Text }
                elseif ($node -is [Windows.Shapes.Path] -and $null -eq $buttonIcon) { $buttonIcon = $node.Data }
                if ($node -is [Windows.Controls.Panel]) { foreach ($child in $node.Children) { $pending.Enqueue($child) } }
                elseif ($node -is [Windows.Controls.Decorator]) { $pending.Enqueue($node.Child) }
            }
        }
        if ([string]::IsNullOrEmpty($buttonText)) { $buttonText = [string][Windows.Automation.AutomationProperties]::GetName($Button) }
        $accessMatch = [regex]::Match($buttonText, '(?<!_)_([^_])')
        $accessKey = $null
        if ($accessMatch.Success) { $accessKey = 'Alt+' + $accessMatch.Groups[1].Value.ToUpperInvariant() }
        return [pscustomobject]@{ Label = ($buttonText -replace '_(.)', '$1'); Key = $accessKey; Icon = $buttonIcon }
    }
    # The workspace tab an element is on. The Active Directory tab holds its own inner tabs, so
    # the walk continues until the tab's parent is the workspace TabControl.
    $getOwningTab = {
        param([Parameter(Mandatory)][object]$Element)
        $node = $Element
        while ($null -ne $node) {
            if ($node -is [Windows.Controls.TabItem] -and
                [object]::ReferenceEquals([Windows.LogicalTreeHelper]::GetParent($node), $controls.WorkspaceTabControl)) {
                return $node
            }
            $node = [Windows.LogicalTreeHelper]::GetParent($node)
        }
        return $null
    }
    # Ctrl+1 to Ctrl+9 count the tabs that are shown; a collapsed tab (Diagnostics) has no number.
    $getNumberedTabs = {
        @($controls.WorkspaceTabControl.Items | Where-Object { $_.Visibility -eq [Windows.Visibility]::Visible })
    }
    # The palette lists read-only actions only; write actions stay on their tabs.
    $paletteActions = foreach ($actionName in @(
            'EndpointConnectButton', 'SummaryButton', 'EndpointInventoryButton', 'HealthAssessmentButton',
            'EndpointSessionsRefreshButton', 'EndpointSoftwareListButton', 'EndpointUpdateStatusButton',
            'EndpointPendingRestartButton', 'EndpointUpdateEventsButton', 'EndpointServiceListButton',
            'EndpointProcessListButton', 'EndpointPrinterListButton', 'DirectorySearchButton',
            'DirectoryDetailButton', 'DirectoryMembershipButton', 'DirectoryCompareButton', 'DirectoryReportButton',
            'DiagnosticSnapshotButton', 'OperationsRefreshButton', 'OperationsDetailButton', 'OperationsProgressButton',
            'OperationsProgressHistoryButton', 'OperationsResultsButton', 'DRAQueryButton',
            'TaniumTestConnectionButton', 'TaniumSearchButton', 'TaniumEndpointButton', 'TaniumInstalledApplicationsButton',
            'TaniumGroupsButton', 'TaniumGroupMembershipButton')) {
        $actionDescription = & $describeButton $controls[$actionName]
        [pscustomobject]@{
            Button = $controls[$actionName]
            Tab    = (& $getOwningTab $controls[$actionName])
            Label  = $actionDescription.Label
            Key    = $actionDescription.Key
            Icon   = $actionDescription.Icon
        }
    }
    $buildPaletteItems = {
        $paletteEntries = New-Object 'System.Collections.Generic.List[object]'
        $endpointTab = & $getOwningTab $controls.TargetTextBox
        foreach ($recent in $state.RecentTargets) {
            $paletteEntries.Add([pscustomobject]@{
                Group  = ('Recent targets{0}this session' -f $separator)
                Kind   = 'Recent'
                Icon   = [Windows.Media.Geometry]$window.Resources['IconClock']
                Title  = [string]$recent.Name
                Detail = ('Open in {0}{1}last used {2}' -f [string]$endpointTab.Header, $separator, $recent.UsedAt.ToString('HH:mm'))
                Keys   = $null
                Mono   = $true
                Target = [string]$recent.Name
            })
        }
        $selectedTab = $controls.WorkspaceTabControl.SelectedItem
        foreach ($action in $paletteActions) {
            if (-not [object]::ReferenceEquals($action.Tab, $selectedTab) -or -not $action.Button.IsEnabled) { continue }
            $actionIcon = $action.Icon
            if ($null -eq $actionIcon) { $actionIcon = $selectedTab.Tag }
            $paletteEntries.Add([pscustomobject]@{
                Group  = 'This tab'
                Kind   = 'Action'
                Icon   = [Windows.Media.Geometry]$actionIcon
                Title  = $action.Label
                Detail = [string]$selectedTab.Header
                Keys   = $action.Key
                Mono   = $false
                Target = $action.Button
            })
        }
        $numberedTabs = @(& $getNumberedTabs)
        foreach ($tab in $controls.WorkspaceTabControl.Items) {
            if (-not $tab.IsEnabled) { continue }
            $tabKeys = $null
            $tabNumber = [array]::IndexOf($numberedTabs, $tab) + 1
            if ($tabNumber -ge 1 -and $tabNumber -le 9) { $tabKeys = 'Ctrl+{0}' -f $tabNumber }
            $paletteEntries.Add([pscustomobject]@{
                Group  = 'Go to'
                Kind   = 'Tab'
                Icon   = [Windows.Media.Geometry]$tab.Tag
                Title  = [string]$tab.Header
                Detail = $null
                Keys   = $tabKeys
                Mono   = $false
                Target = $tab
            })
        }
        return ,$paletteEntries
    }
    # Every word typed must appear in the item's title or detail.
    $refreshPalette = {
        $terms = @(([string]$ui.CommandPaletteTextBox.Text).Trim() -split '\s+' | Where-Object { $_ -ne '' })
        $matching = New-Object 'System.Collections.Generic.List[object]'
        foreach ($paletteEntry in $state.PaletteItems) {
            $haystack = '{0} {1}' -f $paletteEntry.Title, $paletteEntry.Detail
            $isMatch = $true
            foreach ($term in $terms) {
                if ($haystack.IndexOf($term, [StringComparison]::OrdinalIgnoreCase) -lt 0) {
                    $isMatch = $false
                    break
                }
            }
            if ($isMatch) { $matching.Add($paletteEntry) }
        }
        # A typed computer name offers Connect. It comes first when the text looks like a
        # computer name (it has a digit, a hyphen or a dot) or nothing else matches; otherwise
        # the matching commands come first.
        $typedText = ([string]$ui.CommandPaletteTextBox.Text).Trim()
        if ($typedText -match '^(\.|[A-Za-z0-9][A-Za-z0-9._-]{0,254})$') {
            $connectEntry = [pscustomobject]@{
                Group  = 'Computer'
                Kind   = 'Connect'
                Icon   = [Windows.Media.Geometry]$window.Resources['IconMonitor']
                Title  = ('Connect to {0}' -f $typedText)
                Detail = 'Shows who is signed in, then the actions for this computer'
                Keys   = 'Enter'
                Mono   = $false
                Target = $typedText
            }
            if ($matching.Count -eq 0 -or $typedText -match '[\d.\-]') { $matching.Insert(0, $connectEntry) } else { $matching.Add($connectEntry) }
        }
        $paletteView = New-Object Windows.Data.ListCollectionView -ArgumentList (,$matching)
        $paletteView.GroupDescriptions.Add((New-Object Windows.Data.PropertyGroupDescription 'Group'))
        $ui.CommandPaletteListBox.ItemsSource = $paletteView
        if ($matching.Count -gt 0) {
            $ui.CommandPaletteListBox.SelectedIndex = 0
            $ui.CommandPaletteListBox.ScrollIntoView($ui.CommandPaletteListBox.SelectedItem)
        }
        else {
            # The XAML shows CommandPaletteEmptyText while the list is empty; screen readers hear it too.
            & $announce $ui.CommandPaletteEmptyText
        }
    }
    $runPaletteItem = {
        param([AllowNull()][object]$Entry)
        if ($null -eq $Entry) { return }
        & $closeOverlay
        $entryKind = [string]$Entry.Kind
        if ($entryKind -eq 'Recent' -or $entryKind -eq 'Connect') {
            # Both open the computer's page and connect to it.
            $controls.WorkspaceTabControl.SelectedItem = $ui.EndpointWorkspaceTabItem
            $controls.TargetTextBox.Text = [string]$Entry.Target
            & $showEndpointView 'Home' -NoFocus
            & $focusLater $controls.TargetTextBox
            if ($controls.EndpointConnectButton.IsEnabled) {
                $controls.EndpointConnectButton.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            }
        }
        elseif ($entryKind -eq 'Action') {
            if ($Entry.Target.IsEnabled) {
                $Entry.Target.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            }
        }
        elseif ($entryKind -eq 'Tab') {
            $Entry.Target.IsSelected = $true
            & $focusLater $Entry.Target
        }
    }
    # The list opens under the command bar when the bar gets keyboard focus (a click, Tab, or
    # Ctrl+K). -ReturnFocus is where focus goes back to when the list closes.
    $openPalette = {
        param([AllowNull()][object]$ReturnFocus)
        if ([object]::ReferenceEquals($state.OpenOverlay, $ui.CommandPaletteOverlay)) { return }
        $state.PaletteItems = & $buildPaletteItems
        & $openOverlay $ui.CommandPaletteOverlay
        if ($null -ne $ReturnFocus) { $state.OverlayReturnFocus = $ReturnFocus }
        & $refreshPalette
        if (-not $ui.CommandPaletteTextBox.IsKeyboardFocused) { $null = $ui.CommandPaletteTextBox.Focus() }
    }
    $ui.CommandPaletteTextBox.Add_GotKeyboardFocus({ & $openPalette $args[1].OldFocus })
    $ui.CommandBar.Add_MouseLeftButtonDown({
        if (-not $ui.CommandPaletteTextBox.IsKeyboardFocused) { $null = $ui.CommandPaletteTextBox.Focus() }
    })
    $ui.CommandPaletteScrim.Add_MouseLeftButtonDown({ & $closeOverlay })
    $ui.CommandPaletteTextBox.Add_TextChanged({ & $refreshPalette })
    $ui.CommandPaletteTextBox.Add_PreviewKeyDown({
        $keyArgs = $args[1]
        $paletteList = $ui.CommandPaletteListBox
        $entryCount = $paletteList.Items.Count
        if ($keyArgs.Key -eq [Windows.Input.Key]::Down -or $keyArgs.Key -eq [Windows.Input.Key]::Up) {
            if ($entryCount -gt 0) {
                $step = if ($keyArgs.Key -eq [Windows.Input.Key]::Down) { 1 } else { -1 }
                $paletteList.SelectedIndex = ([Math]::Max(0, $paletteList.SelectedIndex) + $step + $entryCount) % $entryCount
                $paletteList.ScrollIntoView($paletteList.SelectedItem)
            }
            $keyArgs.Handled = $true
        }
        elseif ($keyArgs.Key -eq [Windows.Input.Key]::Return) {
            & $runPaletteItem $paletteList.SelectedItem
            $keyArgs.Handled = $true
        }
        elseif ($keyArgs.Key -eq [Windows.Input.Key]::Tab) {
            # Tab leaves the command bar: the list closes and focus goes back where it was.
            & $closeOverlay
            $keyArgs.Handled = $true
        }
    })
    $ui.CommandPaletteListBox.Add_PreviewMouseLeftButtonUp({
        $container = [Windows.Controls.ItemsControl]::ContainerFromElement($ui.CommandPaletteListBox, $args[1].OriginalSource)
        if ($container -is [Windows.Controls.ListBoxItem]) { & $runPaletteItem $container.DataContext }
    })

    # F1 sheet. "This tab" lists the selected tab's Alt keys (buttons without one are write
    # actions), the read-only action Enter runs from its fields, and Recent targets.
    $newShortcut = {
        param([string]$Label, [string]$Keys, [bool]$IsNew = $false)
        [pscustomobject]@{ Label = $Label; Keys = $Keys; IsNew = $IsNew }
    }
    $openShortcutSheet = {
        $selectedTab = $controls.WorkspaceTabControl.SelectedItem
        $lastTabNumber = 0
        $tabNumber = 0
        foreach ($tab in @(& $getNumberedTabs)) {
            $tabNumber++
            if ($tabNumber -le 9 -and $tab.IsEnabled) { $lastTabNumber = $tabNumber }
        }
        $ui.ShortcutEverywhereItemsControl.ItemsSource = @(
            (& $newShortcut 'Connect or find a command' 'Ctrl+K' $true),
            (& $newShortcut 'Back to the endpoint actions' ('Alt+{0}' -f [char]0x2190) $true),
            (& $newShortcut 'This list' 'F1' $true),
            (& $newShortcut ('Go to tab 1{0}{1}' -f [char]0x2013, $lastTabNumber) ('Ctrl+1 {0} {1}' -f [char]0x2026, $lastTabNumber) $true),
            (& $newShortcut 'Stop a read-only run' 'Esc'),
            (& $newShortcut 'Next control' 'Tab'),
            (& $newShortcut 'Resize results (on the grip)' ('{0} {1}' -f [char]0x2191, [char]0x2193))
        )
        $tabRows = New-Object 'System.Collections.Generic.List[object]'
        $enterFields = [ordered]@{}
        $hasRecent = $false
        $pending = New-Object 'System.Collections.Generic.Stack[object]'
        $pending.Push($selectedTab.Content)
        while ($pending.Count -gt 0) {
            $node = $pending.Pop()
            if ($node -is [Windows.Controls.Button]) {
                $buttonDescription = & $describeButton $node
                if ($null -ne $buttonDescription.Key) { $tabRows.Add((& $newShortcut $buttonDescription.Label $buttonDescription.Key)) }
            }
            elseif ($node -is [Windows.Controls.TextBox]) {
                $fieldName = [string]$node.Name
                if ($enterActions.ContainsKey($fieldName)) {
                    $buttonName = [string]$enterActions[$fieldName]
                    if (-not $enterFields.Contains($buttonName)) { $enterFields[$buttonName] = New-Object 'System.Collections.Generic.List[string]' }
                    $fieldParts = & $getFieldParts $node
                    $fieldLabel = [string][Windows.Automation.AutomationProperties]::GetName($node)
                    if ($null -ne $fieldParts -and $null -ne $fieldParts.Label) { $fieldLabel = [string]$fieldParts.Label.Text }
                    $enterFields[$buttonName].Add($fieldLabel)
                }
                if ([object]::ReferenceEquals($node, $controls.TargetTextBox)) {
                    $hasRecent = $true
                }
            }
            $children = @([Windows.LogicalTreeHelper]::GetChildren($node))
            for ($index = $children.Count - 1; $index -ge 0; $index--) {
                if ($children[$index] -is [Windows.DependencyObject]) { $pending.Push($children[$index]) }
            }
        }
        foreach ($buttonName in $enterFields.Keys) {
            $fieldLabels = $enterFields[$buttonName]
            $fromText = $fieldLabels[0]
            if ($fieldLabels.Count -eq 2) { $fromText = '{0} or {1}' -f $fieldLabels[0], $fieldLabels[1] }
            elseif ($fieldLabels.Count -gt 2) { $fromText = '{0} and {1} more' -f $fieldLabels[0], ($fieldLabels.Count - 1) }
            $tabRows.Add((& $newShortcut ('{0} from {1}' -f (& $describeButton $controls[$buttonName]).Label, $fromText) 'Enter'))
        }
        if ($hasRecent) { $tabRows.Add((& $newShortcut 'Recent computers' ('Alt+{0}' -f [char]0x2193) $true)) }
        $ui.ShortcutTabTitleText.Text = 'This tab{0}{1}' -f $separator, [string]$selectedTab.Header
        $ui.ShortcutTabItemsControl.ItemsSource = $tabRows.ToArray()
        $exportDescription = & $describeButton $controls.ExportButton
        $clearDescription = & $describeButton $controls.ClearButton
        $resultViews = @($controls.ResultViewTabControl.Items | ForEach-Object { [string]$_.Header }) -join ', '
        $ui.ShortcutResultsItemsControl.ItemsSource = @(
            (& $newShortcut $exportDescription.Label $exportDescription.Key),
            (& $newShortcut $clearDescription.Label $clearDescription.Key),
            (& $newShortcut 'Copy selected rows' 'Ctrl+C'),
            (& $newShortcut 'Copy a value' 'Right-click' $true),
            (& $newShortcut $resultViews 'Ctrl+Tab')
        )
        & $openOverlay $ui.ShortcutSheetOverlay
        $null = $ui.ShortcutSheetCloseButton.Focus()
    }
    $ui.ShortcutSheetCloseButton.Add_Click({ & $closeOverlay })
    $ui.ShortcutSheetScrim.Add_MouseLeftButtonDown({ & $closeOverlay })

    # Window keys: F1 toggles the shortcut sheet; Ctrl+K moves to the command bar (or closes its
    # list); Ctrl+1 to Ctrl+9 select a workspace tab; Alt+Left goes back to the endpoint tiles.
    # Esc closes an open overlay here, in the tunneling (Preview) pass. Esc-to-cancel below is a
    # bubbling KeyDown handler, so an overlay closes first and a control that uses Esc itself
    # (an open drop-down) gets the key before a run is cancelled.
    $window.Add_PreviewKeyDown({
        $keyArgs = $args[1]
        $modifiers = [Windows.Input.Keyboard]::Modifiers
        if ($keyArgs.Key -eq [Windows.Input.Key]::F1 -and $modifiers -eq [Windows.Input.ModifierKeys]::None) {
            if ([object]::ReferenceEquals($state.OpenOverlay, $ui.ShortcutSheetOverlay)) { & $closeOverlay } else { & $openShortcutSheet }
            $keyArgs.Handled = $true
            return
        }
        if ($keyArgs.Key -eq [Windows.Input.Key]::K -and $modifiers -eq [Windows.Input.ModifierKeys]::Control) {
            if ([object]::ReferenceEquals($state.OpenOverlay, $ui.CommandPaletteOverlay)) { & $closeOverlay } else { & $openPalette $null }
            $keyArgs.Handled = $true
            return
        }
        if ($null -ne $state.OpenOverlay) {
            if ($keyArgs.Key -eq [Windows.Input.Key]::Escape) {
                & $closeOverlay
                $keyArgs.Handled = $true
            }
            elseif ($keyArgs.Key -eq [Windows.Input.Key]::System -and $keyArgs.SystemKey -ne [Windows.Input.Key]::F4 -and
                    $keyArgs.SystemKey -ne [Windows.Input.Key]::Space) {
                $keyArgs.Handled = $true
            }
            return
        }
        if ($keyArgs.Key -eq [Windows.Input.Key]::System -and $keyArgs.SystemKey -eq [Windows.Input.Key]::Left -and
            $modifiers -eq [Windows.Input.ModifierKeys]::Alt -and [string]$state.EndpointView -ne 'Home' -and
            [object]::ReferenceEquals($controls.WorkspaceTabControl.SelectedItem, $ui.EndpointWorkspaceTabItem)) {
            & $showEndpointView 'Home'
            $keyArgs.Handled = $true
            return
        }
        if ($modifiers -eq [Windows.Input.ModifierKeys]::Control) {
            $keyCode = [int]$keyArgs.Key
            $tabNumber = 0
            if ($keyCode -ge [int][Windows.Input.Key]::D1 -and $keyCode -le [int][Windows.Input.Key]::D9) { $tabNumber = $keyCode - [int][Windows.Input.Key]::D0 }
            elseif ($keyCode -ge [int][Windows.Input.Key]::NumPad1 -and $keyCode -le [int][Windows.Input.Key]::NumPad9) { $tabNumber = $keyCode - [int][Windows.Input.Key]::NumPad0 }
            $numberedTabs = @(& $getNumberedTabs)
            if ($tabNumber -gt 0 -and $tabNumber -le $numberedTabs.Count) {
                $tab = $numberedTabs[$tabNumber - 1]
                if ($tab.IsEnabled) {
                    $tab.IsSelected = $true
                    $null = $tab.Focus()
                }
                $keyArgs.Handled = $true
            }
        }
    })
    # Esc is taken only when the run can be cancelled; otherwise it is left to other handlers.
    $window.Add_KeyDown({
        $keyArgs = $args[1]
        if ($keyArgs.Key -eq [Windows.Input.Key]::Escape -and $state.ActionRunning -and $state.ActionCancellable) {
            & $requestCancel
            $keyArgs.Handled = $true
        }
    })
    # Clear an inline validation mark as soon as the marked field changes.
    foreach ($inputControl in @($controls.Values)) {
        if ($inputControl -is [Windows.Controls.TextBox]) {
            $inputControl.Add_TextChanged({ & $clearInvalid $args[0] })
        }
        elseif ($inputControl -is [Windows.Controls.ComboBox]) {
            $inputControl.Add_SelectionChanged({ & $clearInvalid $args[0] })
        }
        elseif ($inputControl -is [Windows.Controls.PasswordBox]) {
            $inputControl.Add_PasswordChanged({ & $clearInvalid $args[0] })
        }
    }

    $window.Add_Closing({
        $closingArgs = $args[1]
        if (-not $state.ActionRunning) { return }
        if (-not $state.ActionCancellable) {
            $closingArgs.Cancel = $true
            & $writeStatus "$($state.ActionName) is still running and cannot be interrupted. Close the window after it finishes."
            return
        }
        $actionTimer.Stop()
        Close-KNATGuiActionWorker -Worker $state.Worker
        $state.Worker = $null
        $state.ActionRunning = $false
        & $addHistory -Action ([string]$state.ActionName) -Status 'Cancelled' -RecordCount 0 -Message 'The window was closed while the action was running.'
    })
    $window.Add_ContentRendered({
        if ($state.ElevationRecommended -and -not $state.ElevationPromptShown) {
            $state.ElevationPromptShown = $true
            $elevate = [Windows.MessageBox]::Show(
                $window,
                'This is an admin account, but KNAT is not running as administrator. Remote PowerShell and the fixes stay greyed out until it is. Relaunch KNAT as administrator now?',
                'Run as administrator',
                [Windows.MessageBoxButton]::YesNo,
                [Windows.MessageBoxImage]::Question
            )
            if ($elevate -eq [Windows.MessageBoxResult]::Yes) {
                & $relaunchElevated
                return
            }
        }
        if (-not $state.DRAPromptShown -and
            $draEnabled -and
            $draInstallPromptAllowed -and
            $null -ne $state.DRAProvider -and
            [bool]$state.DRAProvider.InstallerRequired) {
            & $promptDraInstall
        }
    })

    try {
        $null = $window.ShowDialog()
    }
    finally {
        $actionTimer.Stop()
        $toastTimer.Stop()
        Close-KNATGuiActionWorker -Worker $state.Worker
        $state.Worker = $null
        # The storage map is a window of its own; it closes with this one.
        if ($null -ne $state.StorageMapWindow) {
            try { $state.StorageMapWindow.Close() } catch { $null = $_ }
            $state.StorageMapWindow = $null
        }
        # The typed Tanium token lives only in the PasswordBox; clear it with the window.
        $controls.TaniumApiTokenBox.Clear()
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.7'
        ClosedAt      = [datetimeoffset]::Now
        ActionCount   = [int]$state.ActionCount
        ExportCount   = [int]$state.ExportCount
        HistoryCount  = [int]$state.History.Count
        LastAction    = $state.LastAction
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.GuiSessionResult')
    return $result
}
