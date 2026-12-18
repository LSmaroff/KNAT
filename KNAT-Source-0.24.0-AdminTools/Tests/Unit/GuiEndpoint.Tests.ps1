#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
$corePath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'

# The endpoint-first window (0.23.0): command bar, workspace tabs, gauges, the endpoint page's
# tiles and fixes, and the admin-account rules. Static checks read the XAML and the window
# controller (through the PowerShell parser); behaviour checks take real controller code out by
# its assignment and run it in the module scope with stand-ins and real, never shown WPF
# objects. Nothing here opens a window, contacts a computer, or changes this one.
function Get-KNATGuiEndpointAssignmentText {
    param([Parameter(Mandatory)][object]$Ast, [Parameter(Mandatory)][string]$Name)
    $found = @($Ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq $Name
    }, $true))
    if ($found.Count -ne 1) { throw "Expected one assignment to $Name in the window controller; found $($found.Count)." }
    return $found[0].Extent.Text
}

Describe 'KNAT GUI endpoint workspace' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $script:EndpointGuiModule = Import-Module -Name $moduleManifest -Force -PassThru
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        $script:CoreText = [IO.File]::ReadAllText($corePath)
        $script:XamlText = [IO.File]::ReadAllText($xamlPath)
        [xml]$script:Xaml = $script:XamlText
        $script:Ns = New-Object System.Xml.XmlNamespaceManager $script:Xaml.NameTable
        $script:Ns.AddNamespace('p', 'http://schemas.microsoft.com/winfx/2006/xaml/presentation')
        $script:Ns.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
        $tokens = $null
        $parseErrors = $null
        $script:CoreAst = [System.Management.Automation.Language.Parser]::ParseFile($corePath, [ref]$tokens, [ref]$parseErrors)
        $script:CoreParseErrorCount = @($parseErrors).Count
        $script:AdminOnlyNames = @(
            'EndpointToolsTileButton', 'EndpointRdpButton', 'EndpointCompMgmtButton', 'EndpointEventViewerButton',
            'EndpointServicesConsoleButton', 'EndpointAdminShareButton', 'EndpointGpResultButton', 'EndpointBitLockerKeyButton',
            'EndpointUninstallButton', 'EndpointKbInstallSelectedButton', 'EndpointKbInstallFileButton',
            'EndpointScriptRunButton', 'EndpointCopyFileButton',
            'EndpointPackageDeployButton', 'EndpointProfilePreviewButton', 'EndpointProfileRemoveButton',
            'EndpointStorageScanButton',
            'EndpointConsoleTileButton', 'EndpointPowerTileButton', 'EndpointPolicyTileButton',
            'EndpointQuickFixTileButton', 'EndpointQuickDnsButton', 'EndpointQuickGroupPolicyButton',
            'EndpointQuickPrintClearButton', 'EndpointQuickSpoolerButton', 'EndpointQuickMachinePolicyButton',
            'EndpointQuickTaniumButton',
            'EndpointRestartButton', 'EndpointShutdownButton', 'EndpointLogOffButton',
            'EndpointGroupPolicyButton', 'EndpointCcmMachinePolicyButton', 'EndpointCcmHardwareInventoryButton',
            'EndpointCcmSoftwareInventoryButton', 'EndpointCcmUpdateScanButton', 'EndpointCcmUpdateEvaluationButton',
            'EndpointCcmApplicationEvaluationButton', 'EndpointTaniumRestartButton',
            'EndpointServiceStartButton', 'EndpointServiceStopButton', 'EndpointServiceRestartButton',
            'EndpointProcessEndButton', 'EndpointPrintClearButton', 'EndpointDnsFlushButton'
        )
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Context 'Window markup' {
        It 'parses the window controller without errors' {
            $script:CoreParseErrorCount | Should Be 0
        }

        It 'orders the workspace tabs Endpoint, Active Directory, Tanium, Operations, DRA, with Diagnostics collapsed' {
            $tabs = @($script:Xaml.SelectNodes("//p:TabControl[@x:Name='WorkspaceTabControl']/p:TabItem", $script:Ns))
            $names = @($tabs | ForEach-Object { $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') })
            ($names -join ',') | Should BeExactly 'EndpointWorkspaceTabItem,DirectoryWorkspaceTabItem,TaniumWorkspaceTabItem,OperationsWorkspaceTabItem,DRAWorkspaceTabItem,DiagnosticsWorkspaceTabItem'
            $tabs[0].GetAttribute('Header') | Should BeExactly 'Endpoint'
            $tabs[1].GetAttribute('Header') | Should BeExactly 'Active Directory'
            $tabs[5].GetAttribute('Visibility') | Should BeExactly 'Collapsed'
            @($tabs | Where-Object { $_.GetAttribute('Visibility') -eq 'Collapsed' }).Count | Should Be 1
            foreach ($tab in $tabs) { $tab.HasAttribute('Margin') | Should Be $false }
        }

        It 'puts Search AD, AD Tools and AD Reports under the Active Directory tab' {
            $sections = @($script:Xaml.SelectNodes("//p:TabControl[@x:Name='DirectoryViewTabControl']/p:TabItem", $script:Ns))
            (@($sections | ForEach-Object { $_.GetAttribute('Header') }) -join '|') | Should BeExactly 'Search AD|AD Tools|AD Reports'
            foreach ($buttonName in @('DirectorySearchButton', 'DirectoryDetailButton', 'DirectoryReportButton')) {
                $button = $script:Xaml.SelectSingleNode("//*[@x:Name='$buttonName']", $script:Ns)
                ($null -ne $button.SelectSingleNode("ancestor::p:TabControl[@x:Name='DirectoryViewTabControl']", $script:Ns)) | Should Be $true
            }
        }

        It 'has a command bar at the top, in the title area, whose text box is the command list filter' {
            $bar = $script:Xaml.SelectSingleNode("//p:Grid[@x:Name='CommandBar']", $script:Ns)
            ($null -ne $bar) | Should Be $true
            $bar.GetAttribute('Grid.Row') | Should Be '1'
            $box = $bar.SelectSingleNode(".//p:TextBox[@x:Name='CommandPaletteTextBox']", $script:Ns)
            ($null -ne $box) | Should Be $true
            $box.GetAttribute('Tag') | Should BeExactly 'Type a computer name or a command...'
            $box.GetAttribute('AutomationProperties.Name') | Should Not BeNullOrEmpty
            # The list of matches is an overlay that holds no second text box.
            $overlay = $script:Xaml.SelectSingleNode("//p:Grid[@x:Name='CommandPaletteOverlay']", $script:Ns)
            @($overlay.SelectNodes('.//p:TextBox', $script:Ns)).Count | Should Be 0
            ($null -ne $overlay.SelectSingleNode(".//p:ListBox[@x:Name='CommandPaletteListBox']", $script:Ns)) | Should Be $true
        }

        It 'has no status bar: the status line, busy bar and Cancel sit in the results header' {
            @($script:Xaml.SelectNodes("//p:Grid[@x:Name='RootGrid']/p:Grid.RowDefinitions/p:RowDefinition", $script:Ns)).Count | Should Be 3
            ($null -eq $script:Xaml.SelectSingleNode("//*[@x:Name='CloseButton']", $script:Ns)) | Should Be $true
            foreach ($name in @('StatusText', 'ActionProgressBar', 'CancelActionButton', 'ExportButton', 'ClearButton')) {
                $element = $script:Xaml.SelectSingleNode("//*[@x:Name='$name']", $script:Ns)
                ($null -ne $element.SelectSingleNode("ancestor::p:TabControl[@x:Name='ResultViewTabControl']", $script:Ns)) | Should Be $true
            }
            $script:Xaml.SelectSingleNode("//*[@x:Name='StatusText']", $script:Ns).GetAttribute('AutomationProperties.LiveSetting') | Should Be 'Polite'
        }

        It 'draws ten action tiles with an icon, a title and a one-line description, Quick fixes first' {
            $tiles = @($script:Xaml.SelectNodes("//p:StackPanel[@x:Name='EndpointHomeView']//p:Button", $script:Ns))
            $tiles.Count | Should Be 10
            (@($tiles | Select-Object -First 5 | ForEach-Object { $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') }) -join ',') |
                Should BeExactly 'EndpointQuickFixTileButton,EndpointConsoleTileButton,EndpointPowerTileButton,EndpointPolicyTileButton,EndpointSoftwareTileButton'
            foreach ($tile in $tiles) {
                $tile.GetAttribute('Style') | Should Match '^\{StaticResource Tile(Small)?\}$'
                $tile.GetAttribute('Tag') | Should Match '^\{StaticResource Icon\w+\}$'
                $tile.GetAttribute('Content') | Should Not BeNullOrEmpty
                $tile.GetAttribute('AutomationProperties.HelpText') | Should Not BeNullOrEmpty
            }
        }

        It 'keeps one view per tile and starts on the tiles' {
            foreach ($viewName in @('QuickFix', 'Power', 'Policy', 'Software', 'Inventory', 'Health', 'Service', 'Process', 'Tools')) {
                $view = $script:Xaml.SelectSingleNode("//p:StackPanel[@x:Name='Endpoint$($viewName)View']", $script:Ns)
                ($null -ne $view) | Should Be $true
                $view.GetAttribute('Visibility') | Should BeExactly 'Collapsed'
            }
            $script:Xaml.SelectSingleNode("//p:StackPanel[@x:Name='EndpointHomeView']", $script:Ns).HasAttribute('Visibility') | Should Be $false
            $script:Xaml.SelectSingleNode("//*[@x:Name='EndpointViewHeader']", $script:Ns).GetAttribute('Visibility') | Should BeExactly 'Collapsed'
            # The health controls moved onto the endpoint page with the page's own target.
            ($null -eq $script:Xaml.SelectSingleNode("//*[@x:Name='HealthTargetTextBox']", $script:Ns)) | Should Be $true
            $health = $script:Xaml.SelectSingleNode("//*[@x:Name='HealthAssessmentButton']", $script:Ns)
            ($null -ne $health.SelectSingleNode("ancestor::p:StackPanel[@x:Name='EndpointHealthView']", $script:Ns)) | Should Be $true
        }

        It 'binds each gauge to its label, value, tone, ring colour and arc' {
            $template = $script:Xaml.SelectSingleNode("//p:DataTemplate[@x:Key='GaugeTemplate']", $script:Ns)
            ($null -ne $template) | Should Be $true
            $text = $template.OuterXml
            foreach ($binding in @('{Binding Label}', '{Binding Value}', '{Binding Tone}', '{Binding Dash}', '{Binding Series}', '{Binding HasArc}')) {
                $text.Contains($binding) | Should Be $true
            }
            $gauges = $script:Xaml.SelectSingleNode("//p:ItemsControl[@x:Name='GaugeItemsControl']", $script:Ns)
            $gauges.GetAttribute('ItemTemplate') | Should BeExactly '{StaticResource GaugeTemplate}'
            $gauges.GetAttribute('Focusable') | Should BeExactly 'False'
        }

        It 'groups result rows under a header that can be opened and closed from the keyboard' {
            $grid = $script:Xaml.SelectSingleNode("//p:DataGrid[@x:Name='ResultDataGrid']", $script:Ns)
            $grid.SelectSingleNode('p:DataGrid.GroupStyle/p:GroupStyle', $script:Ns).GetAttribute('ContainerStyle') | Should BeExactly '{StaticResource ResultGroupItem}'
            $groupStyle = $script:Xaml.SelectSingleNode("//p:Style[@x:Key='ResultGroupItem']", $script:Ns)
            $toggle = $groupStyle.SelectSingleNode('.//p:ToggleButton', $script:Ns)
            $toggle.GetAttribute('IsChecked') | Should BeExactly 'True'
            $toggle.GetAttribute('AutomationProperties.Name') | Should BeExactly '{Binding Name}'
            $groupStyle.OuterXml.Contains('{Binding ItemCount}') | Should Be $true
        }

        It 'gives a status word the same tone in a pill, a group header and a gauge' {
            $toneText = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$statusToneWords'
            $tones = & ([scriptblock]::Create("$toneText; `$statusToneWords"))
            $brushOf = @{ Ok = 'OkBrush'; Warn = 'WarnBrush'; Bad = 'BadBrush' }
            $pill = $script:Xaml.SelectSingleNode("//p:Style[@x:Key='StatusCell']", $script:Ns)
            $group = $script:Xaml.SelectSingleNode("//p:Style[@x:Key='ResultGroupItem']", $script:Ns)
            $wordCount = 0
            foreach ($toneName in $brushOf.Keys) {
                foreach ($word in $tones[$toneName]) {
                    $wordCount++
                    $pillTrigger = $pill.SelectSingleNode(".//p:DataTrigger[@Value='$word']/p:Setter[@Property='Foreground']", $script:Ns)
                    $pillTrigger.GetAttribute('Value') | Should BeExactly "{DynamicResource $($brushOf[$toneName])}"
                    $groupTrigger = $group.SelectSingleNode(".//p:DataTrigger[@Value='$word']/p:Setter[@Property='Foreground']", $script:Ns)
                    $groupTrigger.GetAttribute('Value') | Should BeExactly "{DynamicResource $($brushOf[$toneName])}"
                }
            }
            # No word has a tone in the markup that the controller does not know.
            @($group.SelectNodes('.//p:DataTrigger[@Binding="{Binding Name}"]', $script:Ns)).Count | Should Be $wordCount
        }

        It 'gives every Alt access key on the Endpoint tab and the results header to one visible control at a time' {
            $letters = {
                param($nodes)
                @(foreach ($node in $nodes) {
                    $text = [string]$node.GetAttribute('Content')
                    if (-not $text) { $text = [string]$node.GetAttribute('Text') }
                    if ($text -match '_(\w)') { $Matches[1].ToUpperInvariant() }
                })
            }
            $always = @($script:Xaml.SelectNodes("//p:TabControl[@x:Name='ResultViewTabControl']/p:TabControl.Tag//p:AccessText | //p:Button[@x:Name='EndpointConnectButton']//p:AccessText", $script:Ns))
            $alwaysLetters = @(& $letters $always)
            $alwaysLetters.Count | Should Be 3
            foreach ($viewName in @('Home', 'Power', 'Policy', 'Software', 'Inventory', 'Health', 'Service', 'Process', 'Tools')) {
                $view = $script:Xaml.SelectSingleNode("//p:StackPanel[@x:Name='Endpoint$($viewName)View']", $script:Ns)
                $viewLetters = @(& $letters @($view.SelectNodes('.//p:Button[@Content] | .//p:AccessText', $script:Ns)))
                $all = @($alwaysLetters + $viewLetters)
                (@($all | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }) -join ',') | Should BeExactly ''
            }
        }

        It 'uses the Indigo Beacon tokens and never a literal colour on a control' {
            $brush = { param($key) $script:Xaml.SelectSingleNode("//p:SolidColorBrush[@x:Key='$key']", $script:Ns).GetAttribute('Color') }
            (& $brush 'CanvasBrush') | Should BeExactly '#0B0A19'
            (& $brush 'RaisedBrush') | Should BeExactly '#181728'
            (& $brush 'AccentBrush') | Should BeExactly '#AB69FD'
            (& $brush 'TextBrush') | Should BeExactly '#EEEEF4'
            (& $brush 'OnAccentBrush') | Should BeExactly '#140E1D'
            $stops = @($script:Xaml.SelectNodes("//p:LinearGradientBrush[@x:Key='AccentGradientBrush']/p:GradientStop", $script:Ns) | ForEach-Object { $_.GetAttribute('Color') })
            ($stops -join ',') | Should BeExactly '#DC61DE,#AB69FD,#7180FE'
            $script:Xaml.DocumentElement.GetAttribute('FontFamily') | Should BeExactly 'Corbel, Segoe UI'
            # Outside the resources, colours come from brush keys (so High Contrast can replace them).
            $body = $script:XamlText.Substring($script:XamlText.IndexOf('</Window.Resources>'))
            @([regex]::Matches($body, '(Background|Foreground|Fill|Stroke|BorderBrush)="#[0-9A-Fa-f]{6,8}"')).Count | Should Be 0
        }
    }

    Context 'Window controller' {
        It 'runs each Quick fix as the same action as its button in its own view' {
            $s = [regex]::Escape('$')
            $expected = [ordered]@{
                EndpointQuickDnsButton           = "-Action 'ClearDnsCache'"
                EndpointQuickGroupPolicyButton   = "-Action 'UpdateGroupPolicy'"
                EndpointQuickPrintClearButton    = "-Action 'ClearPrintQueue'"
                EndpointQuickSpoolerButton       = "-Action 'RestartService' -Label 'Restart print spooler' -Extra @{ Name = 'Spooler' }"
                EndpointQuickMachinePolicyButton = "-Action 'ConfigMgrMachinePolicy'"
                EndpointQuickTaniumButton        = "-Action 'RestartTaniumClient'"
            }
            foreach ($name in $expected.Keys) {
                $script:CoreText | Should Match ($s + 'controls\.' + $name + '\.Add_Click\(\{ & ' + $s + 'runEndpointFix ' + [regex]::Escape($expected[$name]))
            }
            $script:CoreText | Should Match ([regex]::Escape("`$controls.EndpointQuickFixTileButton.Add_Click({ & `$showEndpointView 'QuickFix' })"))
            $views = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$endpointViews'
            $views | Should Match "QuickFix\s+= @\{ Element = \`$ui\.EndpointQuickFixView; Title = 'Quick fixes'; Tile = \`$controls\.EndpointQuickFixTileButton; First = \`$controls\.EndpointQuickDnsButton \}"
            $views | Should Match "Home\s+= @\{[^}]*First = \`$controls\.EndpointQuickFixTileButton \}"
            # The DNS flush is in Quick fixes and still where it was.
            ($null -ne $script:Xaml.SelectSingleNode("//p:StackPanel[@x:Name='EndpointQuickFixView']//p:Button[@x:Name='EndpointQuickDnsButton']", $script:Ns)) | Should Be $true
            ($null -ne $script:Xaml.SelectSingleNode("//p:StackPanel[@x:Name='EndpointProcessView']//p:Button[@x:Name='EndpointDnsFlushButton']", $script:Ns)) | Should Be $true
        }

        It 'lists every fix control as admin-only' {
            $text = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$adminOnlyControls'
            $listed = @([regex]::Matches($text, '\$controls\.(\w+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
            ($listed -join ',') | Should BeExactly ((@($script:AdminOnlyNames) | Sort-Object) -join ',')
        }

        It 'runs every fix through Invoke-KNATEndpointAction, forced, without a prompt, and not cancellable' {
            $start = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$startEndpointAction'
            $start | Should Match 'Invoke-KNATEndpointAction @parameters'
            $start | Should Match 'Force\s*=\s*\$true'
            $start | Should Match 'Confirm\s*=\s*\$false'
            $start | Should Match '-NotCancellable'
            # The controller itself holds no state-changing cmdlet.
            foreach ($prohibited in @('Restart-Computer', 'Stop-Computer', 'Stop-Process', 'Restart-Service', 'Stop-Service', 'Start-Service',
                    'Invoke-Command', 'Invoke-CimMethod', 'logoff.exe', 'shutdown.exe')) {
                $script:CoreText.Contains($prohibited) | Should Be $false
            }
        }

        It 'asks for every disruptive action from the catalog, never from a list of its own' {
            $run = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$runEndpointFix'
            $run | Should Match '\$endpointActionCatalog\[\$Action\]'
            $run | Should Match '\[bool\]\$definition\.Disruptive'
            $run | Should Match 'Get-KNATSignedInUser -ComputerName \$target'
            $definitions = & $script:EndpointGuiModule { @(Get-KNATEndpointActionDefinition) }
            (@($definitions | Where-Object { $_.Disruptive } | ForEach-Object { $_.Name } | Sort-Object) -join ',') |
                Should BeExactly 'LogOffSession,RestartComputer,ShutDownComputer,StopProcess'
            # Every action a button asks for exists in the catalog.
            $asked = @([regex]::Matches($script:CoreText, "runEndpointFix -Action '(\w+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
            $asked.Count | Should BeGreaterThan 10
            foreach ($actionName in $asked) { (@($definitions | ForEach-Object { $_.Name }) -contains $actionName) | Should Be $true }
            (@([regex]::Matches($script:CoreText, "runServiceFix '(\w+)'") | ForEach-Object { $_.Groups[1].Value }) -join ',') | Should BeExactly 'StartService,StopService,RestartService'
        }

        It 'connects from Enter in the target box and lists from Enter in the service and process boxes' {
            $block = [regex]::Match($script:CoreText, '\$enterActions = @\{([\s\S]*?)\n    \}').Groups[1].Value
            $block | Should Match "TargetTextBox\s+= 'EndpointConnectButton'"
            $block | Should Match "EndpointServiceNameTextBox\s+= 'EndpointServiceListButton'"
            $block | Should Match "EndpointProcessTextBox\s+= 'EndpointProcessListButton'"
        }

        It 'lists only read-only endpoint actions in the command list' {
            $text = [regex]::Match($script:CoreText, '\$paletteActions = foreach \(\$actionName in @\(([\s\S]*?)\)\) \{').Groups[1].Value
            $text | Should Not BeNullOrEmpty
            $listed = @([regex]::Matches($text, "'(\w+)'") | ForEach-Object { $_.Groups[1].Value })
            ($listed -contains 'EndpointConnectButton') | Should Be $true
            foreach ($name in $script:AdminOnlyNames) { ($listed -contains $name) | Should Be $false }
        }
    }

    Context 'Result grouping and gauges' {
        It 'groups by the first status column whose values differ, and not at all otherwise' {
            $harness = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$getStatusColumn'
            $result = & $script:EndpointGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $null = . ([scriptblock]::Create($HarnessText))
                $services = @(
                    [pscustomobject]@{ Name = 'A'; Status = 'OK'; State = 'Running' }
                    [pscustomobject]@{ Name = 'B'; Status = 'OK'; State = 'Stopped' }
                    [pscustomobject]@{ Name = 'C'; Status = 'OK'; State = 'Running' }
                )
                $mixed = @([pscustomobject]@{ Status = 'Completed'; State = 'x' }, [pscustomobject]@{ Status = 'Failed'; State = 'y' })
                $plain = @([pscustomobject]@{ Name = 'A' }, [pscustomobject]@{ Name = 'B' })
                $many = @(1..12 | ForEach-Object { [pscustomobject]@{ Status = "S$_" } })
                [pscustomobject]@{
                    Services = (& $getStatusColumn $services)
                    Mixed    = (& $getStatusColumn $mixed)
                    Plain    = (& $getStatusColumn $plain)
                    Many     = (& $getStatusColumn $many)
                    One      = (& $getStatusColumn @($services[0]))
                    None     = (& $getStatusColumn @())
                    Null     = (& $getStatusColumn $null)
                }
            } $harness
            $result.Services | Should BeExactly 'State'
            $result.Mixed | Should BeExactly 'Status'
            ($null -eq $result.Plain) | Should Be $true
            ($null -eq $result.Many) | Should Be $true
            ($null -eq $result.One) | Should Be $true
            ($null -eq $result.None) | Should Be $true
            ($null -eq $result.Null) | Should Be $true
        }

        It 'builds a gauge arc from a fraction, in invariant number format' {
            $harness = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$newGauge'
            $result = & $script:EndpointGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $null = . ([scriptblock]::Create($HarnessText))
                $previous = [Threading.Thread]::CurrentThread.CurrentCulture
                try {
                    [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('de-DE')
                    @((& $newGauge 'Rows' '8' 'Accent' 1 0.5), (& $newGauge 'Stopped' '0' 'Bad' 3 0), (& $newGauge 'All' '9' 'Ok' 2 7))
                }
                finally {
                    [Threading.Thread]::CurrentThread.CurrentCulture = $previous
                }
            } $harness
            $result[0].Dash | Should BeExactly '13.509 100'
            $result[0].HasArc | Should Be $true
            $result[0].Series | Should Be 1
            $result[1].HasArc | Should Be $false
            $result[2].Dash | Should BeExactly '27.018 100'
            # WPF reads the text as a StrokeDashArray.
            ([Windows.Media.DoubleCollection]::Parse($result[0].Dash)).Count | Should Be 2
        }

        It 'shows uptime and signed-in users on the Endpoint tab and result counts on every tab' {
            $harness = @(
                (Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$statusToneWords'),
                (Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$getStatusTone'),
                (Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$newGauge'),
                (Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$updateGauges')
            ) -join [Environment]::NewLine
            $result = & $script:EndpointGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $endpointTab = New-Object Windows.Controls.TabItem
                $otherTab = New-Object Windows.Controls.TabItem
                $tabControl = New-Object Windows.Controls.TabControl
                $null = $tabControl.Items.Add($endpointTab)
                $null = $tabControl.Items.Add($otherTab)
                $controls = @{ WorkspaceTabControl = $tabControl }
                $ui = @{ EndpointWorkspaceTabItem = $endpointTab; GaugeItemsControl = (New-Object Windows.Controls.ItemsControl) }
                $state = @{ EndpointOverview = $null; LastDisplayRows = @(); LastStatusColumn = $null }
                $null = . ([scriptblock]::Create($HarnessText))
                $read = { @($ui.GaugeItemsControl.Items | ForEach-Object { '{0}={1}:{2}' -f $_.Label, $_.Value, $_.Tone }) -join '|' }
                $tabControl.SelectedItem = $endpointTab
                & $updateGauges
                $empty = & $read
                $state.EndpointOverview = [pscustomobject]@{ Uptime = [timespan]::FromDays(20); UptimeText = '20 d 0 h'; SignedInCount = 2 }
                $state.LastDisplayRows = @(
                    [pscustomobject]@{ State = 'Running' }, [pscustomobject]@{ State = 'Running' }, [pscustomobject]@{ State = 'Stopped' })
                $state.LastStatusColumn = 'State'
                & $updateGauges
                $endpoint = & $read
                $tabControl.SelectedItem = $otherTab
                & $updateGauges
                $other = & $read
                [pscustomobject]@{ Empty = $empty; Endpoint = $endpoint; Other = $other }
            } $harness
            $result.Empty | Should BeExactly ''
            $result.Endpoint | Should BeExactly 'Uptime=20 d 0 h:Warn|Signed in=2:Ok|Rows=3:Accent|Running=2:Ok|Stopped=1:Bad'
            $result.Other | Should BeExactly 'Rows=3:Accent|Running=2:Ok|Stopped=1:Bad'
        }
    }

    Context 'Fixes and the signed-in rule' {
        BeforeAll {
            $script:FixHarness = @(
                (Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$describeSession'),
                (Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$getEndpointConfirmationText'),
                (Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$continueEndpointFix')
            ) -join [Environment]::NewLine
            $script:RunFixCheck = {
                param([object]$Outcome, [bool]$AlwaysConfirm, [bool]$Answer)
                & $script:EndpointGuiModule {
                    param([string]$HarnessText, [object]$Outcome, [bool]$AlwaysConfirm, [bool]$Answer)
                    Set-StrictMode -Version Latest
                    $state = @{ EndpointPendingRequest = $null; ChainedAction = $null }
                    $asked = New-Object 'System.Collections.Generic.List[string]'
                    $statuses = New-Object 'System.Collections.Generic.List[string]'
                    $applied = New-Object 'System.Collections.Generic.List[int]'
                    $startPendingEndpointAction = { 'start' }
                    $applySessions = { param($Sessions) $applied.Add(@($Sessions).Count) }
                    $writeStatus = { param($Message, $Tone, $Lead) $statuses.Add($Message) }
                    $null = . ([scriptblock]::Create($HarnessText))
                    $askEndpointConfirmation = { param($Text, $Title) $asked.Add($Text); $Answer }.GetNewClosure()
                    $request = @{ Target = 'PC1'; Action = 'RestartComputer'; Label = 'Restart computer' }
                    & $continueEndpointFix $Outcome @{ Request = $request; AlwaysConfirm = $AlwaysConfirm }
                    [pscustomobject]@{
                        Asked    = $asked.ToArray()
                        Statuses = $statuses.ToArray()
                        Applied  = $applied.ToArray()
                        Queued   = ($null -ne $state.ChainedAction -and [object]::ReferenceEquals($state.EndpointPendingRequest, $request))
                    }
                } $script:FixHarness $Outcome $AlwaysConfirm $Answer
            }
            $script:NewCheckOutcome = {
                param([object[]]$Sessions, [string]$Status = 'Completed', [bool]$Reachable = $true)
                [pscustomobject]@{ Status = $Status; Payload = @{ Sessions = @($Sessions); Reachable = $Reachable } }
            }
            $script:Jane = [pscustomobject]@{ UserName = 'jdoe'; DisplayName = 'DOE, JANE A SSgt USAF 377 CS/SCOO'; State = 'Active'; SessionId = 2 }
        }

        It 'goes ahead without asking when nobody is signed in' {
            $result = & $script:RunFixCheck (& $script:NewCheckOutcome @()) $false $false
            @($result.Asked).Count | Should Be 0
            $result.Queued | Should Be $true
            @($result.Statuses).Count | Should Be 0
        }

        It 'names the signed-in user with the Active Directory name and asks first' {
            $result = & $script:RunFixCheck (& $script:NewCheckOutcome @($script:Jane)) $false $true
            @($result.Asked).Count | Should Be 1
            $result.Asked[0] | Should Match '^Restart computer on PC1\?'
            $result.Asked[0].Contains('jdoe (DOE, JANE A SSgt USAF 377 CS/SCOO) - Active') | Should Be $true
            $result.Asked[0] | Should Match 'cannot be cancelled'
            $result.Queued | Should Be $true
            $result.Applied[0] | Should Be 1
        }

        It 'adds the Active Directory title when the display name does not already hold it' {
            $harness = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$describeSession'
            $result = & $script:EndpointGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $null = . ([scriptblock]::Create($HarnessText))
                @(
                    (& $describeSession ([pscustomobject]@{ UserName = 'jdoe'; DisplayName = 'Doe, Jane'; Title = 'Systems Administrator'; State = 'Disconnected' })),
                    (& $describeSession ([pscustomobject]@{ UserName = 'jdoe'; DisplayName = 'DOE, JANE A SSgt USAF'; Title = 'SSgt'; State = 'Active' })),
                    (& $describeSession ([pscustomobject]@{ UserName = 'localadmin'; DisplayName = $null; Title = $null; State = 'Active' })),
                    (& $describeSession ([pscustomobject]@{ UserName = 'bare' }))
                )
            } $harness
            $result[0] | Should BeExactly 'jdoe (Doe, Jane, Systems Administrator) - Disconnected'
            $result[1] | Should BeExactly 'jdoe (DOE, JANE A SSgt USAF) - Active'
            $result[2] | Should BeExactly 'localadmin - Active'
            $result[3] | Should BeExactly 'bare'
        }

        It 'starts nothing when the operator answers No' {
            $result = & $script:RunFixCheck (& $script:NewCheckOutcome @($script:Jane)) $false $false
            @($result.Asked).Count | Should Be 1
            $result.Queued | Should Be $false
            $result.Statuses[0] | Should BeExactly 'Restart computer was not started.'
        }

        It 'asks when the check failed or the computer did not answer, saying someone may be signed in' {
            foreach ($outcome in @(
                    [pscustomobject]@{ Status = 'Failed'; ErrorMessage = 'x' },
                    (& $script:NewCheckOutcome @() 'Completed' $false))) {
                $result = & $script:RunFixCheck $outcome $false $false
                @($result.Asked).Count | Should Be 1
                $result.Asked[0] | Should Match 'could not tell whether anyone is signed in'
                $result.Queued | Should Be $false
                @($result.Applied).Count | Should Be 0
            }
        }

        It 'always asks before a log off, and starts nothing after a cancelled check' {
            $always = & $script:RunFixCheck (& $script:NewCheckOutcome @()) $true $true
            @($always.Asked).Count | Should Be 1
            $always.Queued | Should Be $true
            $cancelled = & $script:RunFixCheck ([pscustomobject]@{ Status = 'Cancelled'; ErrorMessage = 'The action was cancelled.' }) $false $true
            @($cancelled.Asked).Count | Should Be 0
            $cancelled.Queued | Should Be $false
        }

        It 'keeps every fix control off without an admin session and Log off off without a listed user' {
            $harness = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$refreshEndpointControls'
            $result = & $script:EndpointGuiModule {
                param([string]$HarnessText, [string[]]$Names)
                Set-StrictMode -Version Latest
                $controls = @{ EndpointSessionComboBox = (New-Object Windows.Controls.ComboBox); EndpointElevateButton = (New-Object Windows.Controls.Button) }
                foreach ($name in $Names) { $controls[$name] = New-Object Windows.Controls.Button }
                $adminOnlyControls = @($Names | ForEach-Object { $controls[$_] })
                $state = @{ ActionRunning = $false; AdminAvailable = $false }
                $null = . ([scriptblock]::Create($HarnessText))
                $count = { @($adminOnlyControls | Where-Object { $_.IsEnabled }).Count }
                & $refreshEndpointControls
                $normal = & $count
                $state.AdminAvailable = $true
                & $refreshEndpointControls
                $admin = & $count
                $logOffWithoutUser = $controls.EndpointLogOffButton.IsEnabled
                $null = $controls.EndpointSessionComboBox.Items.Add('jdoe')
                & $refreshEndpointControls
                $logOffWithUser = $controls.EndpointLogOffButton.IsEnabled
                $state.ActionRunning = $true
                & $refreshEndpointControls
                [pscustomobject]@{ Normal = $normal; Admin = $admin; LogOffWithoutUser = $logOffWithoutUser; LogOffWithUser = $logOffWithUser; Busy = (& $count) }
            } $harness $script:AdminOnlyNames
            $result.Normal | Should Be 0
            $result.Admin | Should Be ($script:AdminOnlyNames.Count - 1)
            $result.LogOffWithoutUser | Should Be $false
            $result.LogOffWithUser | Should Be $true
            $result.Busy | Should Be 0
        }

        It 'reads the admin flags only as the Boolean true' {
            $harness = Get-KNATGuiEndpointAssignmentText -Ast $script:CoreAst -Name '$readIdentityFlag'
            $result = & $script:EndpointGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $null = . ([scriptblock]::Create($HarnessText))
                @(
                    (& $readIdentityFlag ([pscustomobject]@{ AdministrativeFeaturesAvailable = $true }) 'AdministrativeFeaturesAvailable'),
                    (& $readIdentityFlag ([pscustomobject]@{ AdministrativeFeaturesAvailable = 'true' }) 'AdministrativeFeaturesAvailable'),
                    (& $readIdentityFlag ([pscustomobject]@{ Other = $true }) 'AdministrativeFeaturesAvailable'),
                    (& $readIdentityFlag $null 'AdministrativeFeaturesAvailable')
                ) -join ','
            } $harness
            $result | Should BeExactly 'True,False,False,False'
        }
    }

    Context 'Start-KNATElevatedRelaunch' {
        It 'starts the same host elevated on the launcher in GUI mode' {
            Mock -ModuleName KNAT Start-Process { [pscustomobject]@{ Id = 4242 } }
            $result = & $script:EndpointGuiModule { Start-KNATElevatedRelaunch }
            $result.PSObject.TypeNames[0] | Should Be 'KNAT.ElevatedRelaunch'
            $result.ProcessId | Should Be 4242
            [IO.Path]::GetFileName($result.HostExecutable) | Should Match '^(powershell|pwsh)\.exe$'
            $result.Arguments | Should Match '^-NoProfile '
            $result.Arguments | Should Match '-File ".*\\Launcher\\KNAT\.ps1" -Mode Gui -ModulePath ".*\\Source\\KNAT\\KNAT\.psd1"$'
            Assert-MockCalled -ModuleName KNAT -CommandName Start-Process -Times 1 -Exactly -Scope It -ParameterFilter { $Verb -eq 'RunAs' }
        }

        It 'reports a declined elevation prompt as KNAT_ELEVATION_DECLINED' {
            Mock -ModuleName KNAT Start-Process { throw 'The operation was canceled by the user.' }
            $failure = $null
            try { $null = & $script:EndpointGuiModule { Start-KNATElevatedRelaunch } } catch { $failure = $_ }
            $failure.FullyQualifiedErrorId | Should BeExactly 'KNAT_ELEVATION_DECLINED'
            $failure.Exception.Message | Should Match 'declined or could not be shown'
        }
    }
}
