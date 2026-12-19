#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
$corePath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'
$inputHelperPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\ConvertFrom-KNATGuiTaniumInput.ps1'
$confirmationHelperPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Get-KNATGuiTaniumQuestionConfirmationText.ps1'

# The Tanium tab (0.22.0). Static checks read the XAML and the window controller (through the
# PowerShell parser); behaviour checks take real controller code out by its assignment and run
# it in the module scope with stand-ins and real, never shown WPF objects. Nothing here opens a
# window or reaches the network.
function Get-KNATGuiTaniumAssignmentText {
    param([Parameter(Mandatory)][object]$Ast, [Parameter(Mandatory)][string]$Name)
    $found = @($Ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq $Name
    }, $true))
    if ($found.Count -ne 1) { throw "Expected one assignment to $Name in the window controller; found $($found.Count)." }
    return $found[0].Extent.Text
}
function Get-KNATGuiTaniumRunActionCall {
    param([Parameter(Mandatory)][object]$Ast, [Parameter(Mandatory)][string]$ActionName)
    return @($Ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.CommandAst] -and
        $node.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Ampersand -and
        $node.CommandElements.Count -gt 2 -and $node.CommandElements[0].Extent.Text -eq '$runAction' -and
        $node.CommandElements[1] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
        $node.CommandElements[1].Value -eq $ActionName
    }, $true))
}

Describe 'KNAT GUI Tanium workspace' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $script:TaniumGuiModule = Import-Module -Name $moduleManifest -Force -PassThru
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        $script:CoreText = [IO.File]::ReadAllText($corePath)
        [xml]$script:Xaml = [IO.File]::ReadAllText($xamlPath)
        $script:Ns = New-Object System.Xml.XmlNamespaceManager $script:Xaml.NameTable
        $script:Ns.AddNamespace('p', 'http://schemas.microsoft.com/winfx/2006/xaml/presentation')
        $script:Ns.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
        $tokens = $null
        $parseErrors = $null
        $script:CoreAst = [System.Management.Automation.Language.Parser]::ParseFile($corePath, [ref]$tokens, [ref]$parseErrors)
        $script:CoreParseErrorCount = @($parseErrors).Count
        $script:TaniumActions = @(
            'Find Tanium Client Certificates', 'Test Tanium Connection', 'Look Up Tanium Endpoints',
            'Get Tanium Installed Applications', 'List Tanium Computer Groups', 'Get Tanium Groups For Computer',
            'Save Tanium API Token', 'Forget Saved Tanium API Token', 'Ask Tanium Live Question',
            'Wait For Tanium Question Answers', 'Find Tanium Computers', 'List Tanium Sensors'
        )
        $script:NotCancellableActions = @('Save Tanium API Token', 'Forget Saved Tanium API Token', 'Ask Tanium Live Question')
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Context 'Tab markup' {
        It 'ships the Tanium tab parked, disabled and third, with the pause icon and no TabItem margin' {
            $tabs = @($script:Xaml.SelectNodes("//p:TabControl[@x:Name='WorkspaceTabControl']/p:TabItem", $script:Ns))
            $tabs.Count | Should Be 6
            $tanium = $tabs[2]
            $tanium.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') | Should BeExactly 'TaniumWorkspaceTabItem'
            $tanium.GetAttribute('Header') | Should BeExactly 'Tanium (Parked)'
            $tanium.GetAttribute('IsEnabled') | Should BeExactly 'False'
            $tanium.GetAttribute('Tag') | Should BeExactly '{StaticResource IconPause}'
            $tanium.GetAttribute('AutomationProperties.HelpText') | Should BeExactly 'Tanium Gateway: cached endpoint data, groups and live questions'
            $tanium.HasAttribute('Margin') | Should Be $false
            $tabs[4].GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') | Should BeExactly 'DRAWorkspaceTabItem'
            $viewer = $tanium.SelectSingleNode('p:ScrollViewer', $script:Ns)
            $viewer.SelectSingleNode('p:Grid', $script:Ns).GetAttribute('MinWidth') | Should Be '700'
        }

        It 'adds the IconNodes geometry for the open tab' {
            $geometry = $script:Xaml.SelectSingleNode("//p:Geometry[@x:Key='IconNodes']", $script:Ns)
            ($null -ne $geometry) | Should Be $true
            $geometry.InnerText | Should BeExactly 'M6,6 A2,2 0 1 1 6,6.01 Z M18,6 A2,2 0 1 1 18,6.01 Z M12,18 A2,2 0 1 1 12,18.01 Z M7.5,7.5 L10.8,16.2 M16.5,7.5 L13.2,16.2 M8,6 H16'
        }

        It 'takes the API token in a PasswordBox and names no text box after a token' {
            $tokenBox = $script:Xaml.SelectSingleNode("//*[@x:Name='TaniumApiTokenBox']", $script:Ns)
            $tokenBox.LocalName | Should BeExactly 'PasswordBox'
            $tokenBox.GetAttribute('AutomationProperties.Name') | Should Not BeNullOrEmpty
            $tokenTextBoxes = @($script:Xaml.SelectNodes('//p:TextBox', $script:Ns) | Where-Object {
                $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') -like '*Token*'
            })
            $tokenTextBoxes.Count | Should Be 0
        }

        It 'styles the PasswordBox like the text fields, including the invalid mark' {
            $style = @($script:Xaml.SelectNodes("//p:Style[@TargetType='PasswordBox']", $script:Ns))
            $style.Count | Should Be 1
            $style[0].HasAttribute('x:Key') | Should Be $false
            $trigger = $style[0].SelectSingleNode(".//p:Trigger[@Property='Validation.HasError']", $script:Ns)
            ($null -ne $trigger) | Should Be $true
            $trigger.SelectSingleNode("p:Setter[@TargetName='Ring'][@Property='BorderBrush']", $script:Ns).GetAttribute('Value') | Should Be '{DynamicResource BadBrush}'
            $style[0].SelectSingleNode(".//p:ScrollViewer[@x:Name='PART_ContentHost']", $script:Ns) | Should Not BeNullOrEmpty
        }

        It 'loads the window markup with the Tanium controls in place' {
            $reader = New-Object System.Xml.XmlNodeReader $script:Xaml
            $window = [Windows.Markup.XamlReader]::Load($reader)
            try {
                $window.FindName('TaniumApiTokenBox').GetType().FullName | Should Be 'System.Windows.Controls.PasswordBox'
                $window.FindName('TaniumCertificatePanel').Visibility | Should Be ([Windows.Visibility]::Collapsed)
                $window.FindName('TaniumSmartCardCheckBox').GetType().FullName | Should Be 'System.Windows.Controls.CheckBox'
                $window.FindName('TaniumSmartCardCheckBox').IsChecked | Should Be $false
                $window.FindName('TaniumRememberTokenCheckBox').Visibility | Should Be ([Windows.Visibility]::Collapsed)
                $window.FindName('TaniumQuestionButton').IsEnabled | Should Be $false
                $window.FindName('TaniumQuestionSensorComboBox').Items.Count | Should Be 0
                $window.IsVisible | Should Be $false
            }
            finally {
                $window.Close()
            }
        }
    }

    Context 'Window controller' {
        It 'parses without errors' {
            $script:CoreParseErrorCount | Should Be 0
        }

        It 'reads the typed token only as SecureString copies and never as plain text' {
            $script:CoreText.Contains('$controls.TaniumApiTokenBox.SecurePassword') | Should Be $true
            $script:CoreText | Should Not Match '\.Password\b'
            $script:CoreText | Should Not Match 'SecureStringToBSTR|PtrToString|ConvertFrom-SecureString|NetworkCredential'
            $script:CoreText.Contains('$controls.TaniumApiTokenBox.Clear()') | Should Be $true
        }

        It 'passes no token or session as a string parameter' {
            foreach ($path in @($corePath, $inputHelperPath, $confirmationHelperPath)) {
                $tokens = $null
                $parseErrors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$parseErrors)
                $badParameters = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.ParameterAst] -and
                    ($node.Name.VariablePath.UserPath -like '*token*' -or $node.Name.VariablePath.UserPath -like '*session*') -and
                    $node.StaticType -eq [string]
                }, $true))
                $badParameters.Count | Should Be 0
            }
        }

        It 'runs Ask, Save and Forget not cancellable and every read and the wait cancellable' {
            foreach ($actionName in $script:TaniumActions) {
                $calls = @(Get-KNATGuiTaniumRunActionCall -Ast $script:CoreAst -ActionName $actionName)
                $calls.Count | Should Be 1
                $switches = @($calls[0].CommandElements | Where-Object {
                    $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'NotCancellable'
                })
                $expected = if ($script:NotCancellableActions -contains $actionName) { 1 } else { 0 }
                $switches.Count | Should Be $expected
            }
        }

        It 'disposes every token copy a work body receives' {
            foreach ($actionName in $script:TaniumActions) {
                $call = @(Get-KNATGuiTaniumRunActionCall -Ast $script:CoreAst -ActionName $actionName)[0]
                $body = $call.CommandElements[2]
                $body | Should Not BeNullOrEmpty
                if (-not $body.Extent.Text.Contains('$ApiToken')) { continue }
                $finallyTexts = @($body.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.TryStatementAst] -and $null -ne $node.Finally
                }, $true) | ForEach-Object { $_.Finally.Extent.Text })
                (@($finallyTexts | Where-Object { $_.Contains('$ApiToken.Dispose()') }).Count -gt 0) | Should Be $true
            }
        }

        It 'never maps Enter or the palette to the question, save or forget actions' {
            $enterBlock = [regex]::Match($script:CoreText, '\$enterActions = @\{([\s\S]*?)\n    \}').Groups[1].Value
            $enterBlock | Should Not BeNullOrEmpty
            $enterBlock | Should Match "TaniumComputerNameTextBox\s+= 'TaniumEndpointButton'"
            $enterBlock | Should Match "TaniumApplicationFilterTextBox\s+= 'TaniumInstalledApplicationsButton'"
            $enterBlock | Should Match "TaniumGroupNameTextBox\s+= 'TaniumGroupsButton'"
            $enterBlock | Should Not Match 'TaniumQuestion|TaniumForget|TaniumRemember|TaniumApiToken|TaniumTestConnection'
            $paletteBlock = [regex]::Match($script:CoreText, '\$paletteActions = foreach \(\$actionName in @\(([\s\S]*?)\)\) \{').Groups[1].Value
            $paletteBlock | Should Not BeNullOrEmpty
            foreach ($name in @('TaniumTestConnectionButton', 'TaniumEndpointButton', 'TaniumInstalledApplicationsButton', 'TaniumGroupsButton', 'TaniumGroupMembershipButton')) {
                $paletteBlock.Contains("'$name'") | Should Be $true
            }
            $paletteBlock | Should Not Match 'TaniumQuestion|TaniumForget|TaniumFindCertificates'
        }

        It 'offers the computer search with every field the command knows, and hides the sensor row until it is needed' {
            $fields = @($script:Xaml.SelectNodes("//p:ComboBox[@x:Name='TaniumSearchFieldComboBox']/p:ComboBoxItem", $script:Ns) | ForEach-Object { $_.GetAttribute('Tag') })
            $known = @((Get-Command -Module KNAT -Name Find-KNATTaniumEndpoint).Parameters['By'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object { $_.ValidValues })
            (@($fields | Sort-Object) -join ',') | Should BeExactly (@($known | Sort-Object) -join ',')
            $fields[0] | Should BeExactly 'SerialNumber'
            $fields[-1] | Should BeExactly 'Sensor'
            $matches = @($script:Xaml.SelectNodes("//p:ComboBox[@x:Name='TaniumSearchMatchComboBox']/p:ComboBoxItem", $script:Ns) | ForEach-Object { $_.GetAttribute('Tag') })
            ($matches -join ',') | Should BeExactly 'Contains,Equals,StartsWith,EndsWith'
            $script:Xaml.SelectSingleNode("//p:Grid[@x:Name='TaniumSearchSensorPanel']", $script:Ns).GetAttribute('Visibility') | Should BeExactly 'Collapsed'
            foreach ($name in @('TaniumSearchFieldComboBox', 'TaniumSearchMatchComboBox', 'TaniumSearchValueTextBox', 'TaniumSearchButton', 'TaniumSearchSensorTextBox', 'TaniumSearchSensorComboBox')) {
                $script:Xaml.SelectSingleNode("//*[@x:Name='$name']", $script:Ns).GetAttribute('AutomationProperties.Name') | Should Not BeNullOrEmpty
            }
            # The search and the sensor list start disabled, like every other Tanium read.
            foreach ($name in @('TaniumSearchButton', 'TaniumLoadSensorsButton')) {
                $script:Xaml.SelectSingleNode("//p:Button[@x:Name='$name']", $script:Ns).GetAttribute('IsEnabled') | Should BeExactly 'False'
            }
            $enterBlock = [regex]::Match($script:CoreText, '\$enterActions = @\{([\s\S]*?)\n    \}').Groups[1].Value
            $enterBlock | Should Match "TaniumSearchValueTextBox\s+= 'TaniumSearchButton'"
            $enterBlock | Should Match "TaniumSearchSensorTextBox\s+= 'TaniumSearchButton'"
            $actionButtonsText = Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$actionButtons'
            foreach ($name in @('TaniumSearchButton', 'TaniumLoadSensorsButton', 'TaniumSaveServerButton')) {
                $actionButtonsText.Contains("`$controls.$name") | Should Be $true
            }
            $script:CoreText | Should Match 'Find-KNATTaniumEndpoint @parameters'
            $script:CoreText | Should Match 'Get-KNATTaniumSensor -Configuration \$Configuration -ApiToken \$ApiToken'
        }

        It 'opens only computer rows in Endpoint, and only plain host names' {
            $harness = Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$getResultComputerName'
            $result = & $script:TaniumGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $null = . ([scriptblock]::Create($HarnessText))
                $rows = [ordered]@{
                    Tanium   = [pscustomobject]@{ Name = ' pc1.example.mil '; TaniumId = '7'; SerialNumber = 'SN1' }
                    Short    = [pscustomobject]@{ Name = 'PC-0142'; TaniumId = '8' }
                    AD       = [pscustomobject]@{ Name = 'PC2'; DNSHostName = 'pc2.example.mil'; SamAccountName = 'PC2$' }
                    Service  = [pscustomobject]@{ Name = 'Spooler'; DisplayName = 'Print Spooler'; State = 'Running' }
                    Sensor   = [pscustomobject]@{ Name = 'Chassis Type'; Description = 'x' }
                    NoName   = [pscustomobject]@{ Name = ''; TaniumId = '9' }
                    Command  = [pscustomobject]@{ Name = 'pc1; calc.exe'; TaniumId = '10' }
                    Spaces   = [pscustomobject]@{ Name = 'pc one'; TaniumId = '11' }
                    Dash     = [pscustomobject]@{ Name = '-pc1'; TaniumId = '12' }
                    EmptyDns = [pscustomobject]@{ Name = 'PC3'; DNSHostName = '' }
                }
                $out = New-Object 'System.Collections.Generic.List[string]'
                foreach ($key in $rows.Keys) { $out.Add(('{0}={1}' -f $key, [string](& $getResultComputerName $rows[$key]))) }
                $out.Add(('Null={0}' -f [string](& $getResultComputerName $null)))
                $out.Add(('Text={0}' -f [string](& $getResultComputerName 'pc1')))
                $out.ToArray()
            } $harness
            ($result -join ' ') | Should BeExactly 'Tanium=pc1.example.mil Short=PC-0142 AD=pc2.example.mil Service= Sensor= NoName= Command= Spaces= Dash= EmptyDns= Null= Text='
            $menu = $script:Xaml.SelectSingleNode("//p:MenuItem[@x:Name='ResultOpenEndpointMenuItem']", $script:Ns)
            $menu.GetAttribute('Header') | Should BeExactly 'Open in Endpoint'
            $script:CoreText | Should Match '\$controls\.ResultDataGrid\.Add_MouseDoubleClick'
            # Opening a computer goes through the Connect button, so it obeys the same checks.
            $openText = Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$openResultInEndpoint'
            $openText | Should Match '\$controls\.EndpointConnectButton\.RaiseEvent'
            $openText | Should Match '\$state\.ActionRunning'
        }

        It 'lists every Tanium button among the action buttons the busy state disables' {
            $actionButtonsText = Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$actionButtons'
            foreach ($name in @('TaniumTestConnectionButton', 'TaniumForgetTokenButton', 'TaniumFindCertificatesButton', 'TaniumEndpointButton',
                    'TaniumInstalledApplicationsButton', 'TaniumGroupsButton', 'TaniumGroupMembershipButton', 'TaniumQuestionButton')) {
                $actionButtonsText.Contains("`$controls.$name") | Should Be $true
            }
            $setBusyText = Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$setBusy'
            $setBusyText.Contains('& $refreshTaniumControls') | Should Be $true
        }

        It 'asks before a live question or forgetting the token, with No as the default answer' {
            foreach ($handlerButton in @('TaniumQuestionButton', 'TaniumForgetTokenButton')) {
                $registration = @($script:CoreAst.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                    $node.Expression.Extent.Text -eq "`$controls.$handlerButton" -and $node.Member.Extent.Text -eq 'Add_Click'
                }, $true))
                $registration.Count | Should Be 1
                $handlerText = $registration[0].Arguments[0].Extent.Text
                $handlerText | Should Match '\[Windows\.MessageBoxButton\]::YesNo'
                $handlerText | Should Match '\[Windows\.MessageBoxResult\]::No\s*\)'
                $handlerText.IndexOf('MessageBox]::Show') | Should BeLessThan $handlerText.IndexOf('& $runAction')
            }
            $questionHandler = @($script:CoreAst.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                $node.Expression.Extent.Text -eq '$controls.TaniumQuestionButton' -and $node.Member.Extent.Text -eq 'Add_Click'
            }, $true))[0].Arguments[0].Extent.Text
            $questionHandler.Contains('Get-KNATGuiTaniumQuestionConfirmationText') | Should Be $true
        }

        It 'fills the sensor list from the allow-list only, and gates the live controls on the live-question gate alone' {
            $script:CoreText | Should Match 'if \(\$taniumLiveQuestionsEnabled\) \{\s+foreach \(\$taniumSensorName in @\(\$taniumSettings\.SensorAllowList\)\) \{\s+\$null = \$controls\.TaniumQuestionSensorComboBox\.Items\.Add\('
            ([regex]::Matches($script:CoreText, 'TaniumQuestionSensorComboBox\.Items\.Add\(')).Count | Should Be 1
            $script:CoreText.Contains('$controls.TaniumQuestionTargetsTextBox.IsEnabled = $taniumLiveQuestionsEnabled') | Should Be $true
            $script:CoreText.Contains('$controls.TaniumQuestionSensorComboBox.IsEnabled = $taniumLiveQuestionsEnabled') | Should Be $true
            $refreshText = Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$refreshTaniumControls'
            $questionLine = @($refreshText -split "`n" | Where-Object { $_.Contains('TaniumQuestionButton.IsEnabled') })
            $questionLine.Count | Should Be 1
            $questionLine[0] | Should Match '\$taniumLiveQuestionsEnabled'
            $questionLine[0] | Should Not Match '\$taniumTokenPersistenceEnabled|\$testTaniumSmartCard'
        }

        It 'maps Ctrl+1 to Ctrl+9 to the tabs that are shown, in the palette and shortcut sheet too' {
            $script:CoreText.Contains('$keyCode -le [int][Windows.Input.Key]::D9)') | Should Be $true
            $script:CoreText.Contains('$keyCode -le [int][Windows.Input.Key]::NumPad9)') | Should Be $true
            $script:CoreText.Contains("if (`$tabNumber -ge 1 -and `$tabNumber -le 9) { `$tabKeys = 'Ctrl+{0}' -f `$tabNumber }") | Should Be $true
            $script:CoreText.Contains('if ($tabNumber -le 9 -and $tab.IsEnabled) { $lastTabNumber = $tabNumber }') | Should Be $true
            # A collapsed tab (Diagnostics) has no number.
            $script:CoreText.Contains('@($controls.WorkspaceTabControl.Items | Where-Object { $_.Visibility -eq [Windows.Visibility]::Visible })') | Should Be $true
            $script:CoreText | Should Not Match 'Key\]::D8\)|NumPad8\)|tabNumber -le 8'
        }

        It 'opens each Tanium gate in the window only for the Boolean true' {
            $gateText = @(
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$taniumSettings'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$taniumApiEnabled'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$taniumLiveQuestionsEnabled'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$taniumTokenPersistenceEnabled')
            ) -join [Environment]::NewLine
            $evaluate = {
                param([string]$GateText, [object]$Effective)
                & $script:TaniumGuiModule {
                    param([string]$GateText, [object]$Effective)
                    Set-StrictMode -Version Latest
                    $effectiveConfiguration = $Effective
                    . ([scriptblock]::Create($GateText))
                    '{0},{1},{2}' -f $taniumApiEnabled, $taniumLiveQuestionsEnabled, $taniumTokenPersistenceEnabled
                } $GateText $Effective
            }
            $open = [ordered]@{ Tanium = [ordered]@{ enabled = $true; api = [ordered]@{ enabled = $true; allowLiveQuestions = $true; allowTokenPersistence = $true } } }
            (& $evaluate $gateText $open) | Should BeExactly 'True,True,True'
            $text = [ordered]@{ Tanium = [ordered]@{ enabled = $true; api = [ordered]@{ enabled = 'true'; allowLiveQuestions = $true; allowTokenPersistence = $true } } }
            (& $evaluate $gateText $text) | Should BeExactly 'False,False,False'
            $taniumOff = [ordered]@{ Tanium = [ordered]@{ enabled = $false; api = [ordered]@{ enabled = $true; allowLiveQuestions = $true; allowTokenPersistence = $true } } }
            (& $evaluate $gateText $taniumOff) | Should BeExactly 'False,False,False'
            $readOnly = [ordered]@{ Tanium = [ordered]@{ enabled = $true; api = [ordered]@{ enabled = $true; allowLiveQuestions = 'true'; allowTokenPersistence = 1 } } }
            (& $evaluate $gateText $readOnly) | Should BeExactly 'True,False,False'
            # A missing api section closes the gate under strict mode instead of failing.
            $noApi = [ordered]@{ Tanium = [ordered]@{ enabled = $true } }
            (& $evaluate $gateText $noApi) | Should BeExactly 'False,False,False'
            (& $evaluate $gateText ([ordered]@{})) | Should BeExactly 'False,False,False'
        }

        It 'ships the tab open, with no server address, and still parks it when a site closes the gate' {
            $configuration = Get-KNATConfiguration `
                -UserConfigurationPath (Join-Path $TestDrive 'none.json') `
                -LastValidConfigurationPath (Join-Path $TestDrive 'last.json') -DoNotUpdateLastValid
            $configuration.Source | Should Be 'ShippedDefault'
            $settings = & $script:TaniumGuiModule { param($Configuration) Get-KNATTaniumApiSettings -Configuration $Configuration.EffectiveConfiguration } $configuration
            # 0.24.0: the shipped gates are open so an operator can set Tanium up in the tab. Until
            # a server address is saved there is nothing to contact.
            $settings.GateOpen | Should Be $true
            $settings.TokenPersistenceAllowed | Should Be $true
            $settings.LiveQuestionsAllowed | Should Be $false
            $settings.ServerUrl | Should BeExactly ''
            $settings.TokenExpiryWarningDays | Should Be 2
            $closed = & $script:TaniumGuiModule {
                $data = Read-KNATJsonFile -Path (Join-Path $script:KNATModuleRoot 'Config\default.settings.json')
                $data['Tanium']['api']['enabled'] = $false
                Get-KNATTaniumApiSettings -Configuration $data
            }
            $closed.GateOpen | Should Be $false
            $closed.TokenPersistenceAllowed | Should Be $false
            $script:CoreText.Contains("`$controls.TaniumWorkspaceTabItem.Header = if (`$taniumApiEnabled) { 'Tanium' } else { 'Tanium (Parked)' }") | Should Be $true
            $script:CoreText.Contains("`$controls.TaniumWorkspaceTabItem.Tag = `$window.Resources['IconNodes']") | Should Be $true
        }
    }

    Context 'Controller behaviour' {
        It 'starts a queued follow-up action only after the busy state is left' {
            $harness = @(
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$formatDuration'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$completeAction')
            ) -join [Environment]::NewLine
            $result = & $script:TaniumGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $calls = New-Object 'System.Collections.Generic.List[string]'
                $actionTimer = New-Object Windows.Threading.DispatcherTimer
                $controls = @{ ExportButton = New-Object Windows.Controls.Button }
                $separator = ' - '
                $chained = { $calls.Add('chained') }
                $onComplete = {
                    param($Outcome, $Context)
                    $calls.Add('oncomplete')
                    $state.ChainedAction = $chained
                }
                $state = @{
                    ActionName = 'Ask Tanium Live Question'; ActionRunning = $true; ActionStartedAt = [datetimeoffset]::Now.AddSeconds(-1)
                    ActionOnComplete = $onComplete; ActionContext = @{}; CancelRequested = $false
                    ActionCount = 0; LastAction = $null; LastResults = @(); ChainedAction = $null
                }
                $setResults = {
                    param([AllowEmptyCollection()][object[]]$Value, [AllowNull()][object[]]$DisplayRows, [AllowNull()][string]$JsonText,
                        [AllowNull()][string]$Summary, [AllowNull()][string]$Lead)
                    $calls.Add('results')
                }
                $addHistory = {
                    param([string]$Action, [string]$Status, [int]$RecordCount = 0, [string]$Message, [string]$Duration)
                    $calls.Add("history:$Status")
                }
                $writeStatus = { param([string]$Message, [string]$Tone = '', [AllowNull()][string]$Lead) $calls.Add('status') }
                $setBusy = { param([bool]$Busy) $calls.Add("busy:$Busy") }
                $null = . ([scriptblock]::Create($HarnessText))
                & $completeAction ([pscustomobject]@{
                    ActionName = 'Ask Tanium Live Question'; Status = 'Completed'; Results = @(); DisplayRows = @(); JsonText = '[]'
                    Notice = $null; RawResults = @(); Payload = @{}
                })
                [pscustomobject]@{ Calls = ($calls -join ','); Pending = $state.ChainedAction }
            } $harness
            $result.Calls | Should Match 'oncomplete,busy:False,chained$'
            ($null -eq $result.Pending) | Should Be $true
        }

        It 'asks Test Connection for the step-by-step check and shows the steps in order' {
            $coreText = $script:CoreAst.Extent.Text
            $coreText | Should Match 'Test-KNATTaniumConnection -Configuration \$Configuration -ApiToken \$ApiToken `\s+-ClientCertificate \$ClientCertificate -Diagnose '
            # The steps become the result rows; the single result never carries the nested list.
            $coreText.Contains('$connectionTest | Select-Object -Property * -ExcludeProperty NetworkChecks') | Should Be $true
            # The conclusion (last step) is the status line and the selected row.
            $coreText.Contains('$networkChecks[$networkChecks.Count - 1].Detail') | Should Be $true
            $coreText.Contains('$controls.ResultDataGrid.SelectedIndex = $networkChecks.Count - 1') | Should Be $true
            # "Outcome" gets the status pill but is not a grouping column, so step order is kept.
            $coreText.Contains("'^(Status|Severity|Outcome)$'") | Should Be $true
            $coreText.Contains('foreach ($candidate in @(''Status'', ''State'', ''Severity'', ''IsMember'', ''Result''))') | Should Be $true
            $rows = @(& $script:TaniumGuiModule { Test-KNATTaniumNetworkPath -Settings ([pscustomobject]@{ GraphqlUri = ''; ClientCertificateMode = 'None' }) })
            (@($rows[0].PSObject.Properties | ForEach-Object { $_.Name }) -join ',') | Should BeExactly 'Step,Check,Outcome,Detail'
        }

        It 'summarizes what Tanium last knew about a computer that did not answer' {
            $now = [datetimeoffset]'2026-12-18T12:00:00Z'
            $summarize = {
                param($Rows, $Now)
                & $script:TaniumGuiModule { param($Rows, $Now) Get-KNATGuiTaniumEndpointSummary -Record $Rows -Now $Now -Separator ' / ' } $Rows $Now
            }
            $found = [pscustomobject]@{
                Status = 'Found'; Name = 'PC1.example.test'; IPAddress = '10.0.0.5'; OperatingSystem = 'Windows 11 Enterprise'; Model = 'Model X'
                SerialNumber = 'SN123'; LastSeen = $now.AddDays(-3).AddHours(-1); LastLoggedInUser = 'EXAMPLE\jdoe'; PrimaryUserEmail = 'jdoe@example.test'
            }
            $one = & $summarize @($found) $now
            $one.State | Should BeExactly 'Found'
            $one.UserText | Should Match '^Tanium last saw it 3 days ago \(\d{4}-\d\d-\d\d \d\d:\d\d\)\. Last user: EXAMPLE\\jdoe\.$'
            $one.SystemText | Should BeExactly 'PC1.example.test / IP 10.0.0.5 / Windows 11 Enterprise / Model X / serial SN123'

            # Ages, and the primary user when no last user is known.
            $recent = [pscustomobject]@{ Status = 'Found'; Name = 'PC1'; LastSeen = $now.AddMinutes(-40); LastLoggedInUser = ''; PrimaryUserEmail = 'jdoe@example.test' }
            (& $summarize @($recent) $now).UserText | Should Match '^Tanium last saw it 40 minutes ago .*Primary user: jdoe@example\.test\.$'
            $recent.LastSeen = $now.AddHours(-5)
            (& $summarize @($recent) $now).UserText | Should Match '5 hours ago'
            $recent.LastSeen = $now.AddHours(-30)
            (& $summarize @($recent) $now).UserText | Should Match '1 day ago'
            $recent.LastSeen = $null
            (& $summarize @($recent) $now).UserText | Should Match 'not when it last saw it'

            # Several matches: the most recently seen is described, and the text says so.
            $older = [pscustomobject]@{ Status = 'Found'; Name = 'PC1.old.example.test'; LastSeen = $now.AddDays(-90); LastLoggedInUser = 'old' }
            $many = & $summarize @($older, $found) $now
            $many.SystemText | Should Match '^PC1\.example\.test'
            $many.UserText | Should Match '2 computers in Tanium match this name'

            (& $summarize @([pscustomobject]@{ Status = 'NotFound'; Name = $null }) $now).State | Should BeExactly 'NotFound'
            (& $summarize @([pscustomobject]@{ Status = 'NotFound'; Name = $null }) $now).UserText | Should Match 'no computer with this name'
            $noAnswer = & $summarize @([pscustomobject]@{ Status = 'Failed'; ErrorCode = 'KNAT_TANIUM_CONNECTION_CLOSED'; ErrorMessage = 'x' }) $now
            $noAnswer.State | Should BeExactly 'Failed'
            $noAnswer.UserText | Should Match 'did not answer.*Test Connection'
            (& $summarize @([pscustomobject]@{ Status = 'Failed'; ErrorCode = 'KNAT_TANIUM_TOKEN_REJECTED'; ErrorMessage = 'x' }) $now).UserText | Should Match 'rejected the API key'
            (& $summarize @([pscustomobject]@{ Status = 'Failed'; ErrorCode = 'KNAT_TANIUM_FORBIDDEN'; ErrorMessage = 'The persona does not allow this.' }) $now).UserText | Should Match 'could not be asked about this computer: The persona'
            (& $summarize @() $now).State | Should BeExactly 'None'
        }

        It 'looks an unreachable computer up in Tanium only when Tanium is ready, and shows the answer' {
            $harness = @(
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$testTaniumTokenTyped'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$queueEndpointTaniumLookup'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$applyEndpointTaniumLookup')
            ) -join [Environment]::NewLine
            $result = & $script:TaniumGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $separator = ' / '
                $taniumApiEnabled = $true
                $taniumSettings = [pscustomobject]@{ ServerUrl = '' }
                $state = @{ TaniumSavedTokenState = 'None'; EndpointTaniumTarget = $null; ChainedAction = $null }
                $controls = @{ TaniumApiTokenBox = New-Object Windows.Controls.PasswordBox }
                $ui = @{
                    EndpointStateText  = New-Object Windows.Controls.TextBlock
                    EndpointUserText   = New-Object Windows.Controls.TextBlock
                    EndpointSystemText = New-Object Windows.Controls.TextBlock
                }
                $startEndpointTaniumLookup = { 'started' }
                $null = . ([scriptblock]::Create($HarnessText))
                $seen = [ordered]@{}
                # No address and no key: nothing is queued, and the page says where to set it up.
                & $queueEndpointTaniumLookup 'PC1'
                $seen.NotReady = ($null -eq $state.ChainedAction); $seen.NotReadyText = [string]$ui.EndpointUserText.Text
                $taniumSettings.ServerUrl = 'https://tanium.example.test'
                $state.TaniumSavedTokenState = 'Available'
                # The local computer and IP addresses are never looked up.
                foreach ($skipped in @('.', 'localhost', '10.0.0.5', '', 'bad name')) { & $queueEndpointTaniumLookup $skipped }
                $seen.Skipped = ($null -eq $state.ChainedAction)
                & $queueEndpointTaniumLookup ' PC1 '
                $seen.Queued = ($null -ne $state.ChainedAction); $seen.Target = [string]$state.EndpointTaniumTarget
                # A typed key is enough without a saved one.
                $state.ChainedAction = $null; $state.TaniumSavedTokenState = 'None'
                $controls.TaniumApiTokenBox.Password = 'token-synthetic-test-value'
                & $queueEndpointTaniumLookup 'PC1'
                $seen.QueuedTyped = ($null -ne $state.ChainedAction)
                # With the Tanium tab parked nothing happens.
                $state.ChainedAction = $null; $taniumApiEnabled = $false
                & $queueEndpointTaniumLookup 'PC1'
                $seen.Parked = ($null -eq $state.ChainedAction)

                $record = [pscustomobject]@{ Status = 'Found'; Name = 'PC1.example.test'; IPAddress = '10.0.0.5'; LastSeen = [datetimeoffset]::Now.AddDays(-4); LastLoggedInUser = 'EXAMPLE\jdoe' }
                $outcome = [pscustomobject]@{ Status = 'Completed'; RawResults = @($record) }
                # Another computer was typed meanwhile: the answer is not shown.
                $ui.EndpointStateText.Text = 'Not connected'; $ui.EndpointUserText.Text = 'before'
                & $applyEndpointTaniumLookup $outcome @{ Target = 'PC1' }
                $seen.Stale = [string]$ui.EndpointUserText.Text
                $ui.EndpointStateText.Text = 'PC1 was not reached'
                & $applyEndpointTaniumLookup $outcome @{ Target = 'PC1' }
                $seen.User = [string]$ui.EndpointUserText.Text; $seen.System = [string]$ui.EndpointSystemText.Text
                & $applyEndpointTaniumLookup ([pscustomobject]@{ Status = 'Failed'; RawResults = @() }) @{ Target = 'PC1' }
                $seen.Failed = [string]$ui.EndpointUserText.Text
                [pscustomobject]$seen
            } $harness
            $result.NotReady | Should Be $true
            $result.NotReadyText | Should Match 'Set up the Tanium tab'
            $result.Skipped | Should Be $true
            $result.Queued | Should Be $true
            $result.Target | Should BeExactly 'PC1'
            $result.QueuedTyped | Should Be $true
            $result.Parked | Should Be $true
            $result.Stale | Should BeExactly 'before'
            $result.User | Should Match '^Tanium last saw it 4 days ago .* Last user: EXAMPLE\\jdoe\.$'
            $result.System | Should BeExactly 'PC1.example.test / IP 10.0.0.5'
            $result.Failed | Should Match 'Tanium could not be asked; open the Tanium tab'
            # Connect queues the lookup when the computer was not reached; the lookup asks for
            # the last user and reads cached Tanium data only.
            $coreText = $script:CoreAst.Extent.Text
            $coreText.Contains('& $queueEndpointTaniumLookup $targetName') | Should Be $true
            $coreText | Should Match 'Get-KNATTaniumEndpoint -ComputerName @\(\$lookupName\) -IncludePrimaryUser '
            $coreText.Contains('$state.ChainedAction = $startEndpointTaniumLookup') | Should Be $true
        }

        It 'shows the key expiry banner in the tone of its state and hides it without a date' {
            $harness = Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$showTaniumExpiry'
            $result = & $script:TaniumGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $taniumApiEnabled = $true
                $state = @{ TaniumProviderState = $null }
                $controls = @{
                    TaniumTokenExpiryBanner = New-Object Windows.Controls.Border
                    TaniumTokenExpiryText   = New-Object Windows.Controls.TextBlock
                }
                $null = . ([scriptblock]::Create($HarnessText))
                $rows = New-Object 'System.Collections.Generic.List[string]'
                foreach ($expiryState in @('Valid', 'ExpiringSoon', 'Expired', 'Unknown')) {
                    $state.TaniumProviderState = [pscustomobject]@{ TokenExpiryState = $expiryState; TokenExpiryMessage = "message for $expiryState" }
                    & $showTaniumExpiry
                    $rows.Add(('{0}:{1}:{2}' -f $expiryState, $controls.TaniumTokenExpiryBanner.Visibility, $controls.TaniumTokenExpiryText.Text))
                }
                $state.TaniumProviderState = $null
                & $showTaniumExpiry
                $rows.Add(('none:{0}' -f $controls.TaniumTokenExpiryBanner.Visibility))
                $rows.ToArray()
            } $harness
            ($result -join ' | ') | Should BeExactly 'Valid:Visible:message for Valid | ExpiringSoon:Visible:message for ExpiringSoon | Expired:Visible:message for Expired | Unknown:Collapsed: | none:Collapsed'
            $script:CoreText | Should Match "'Expired' \{ 'Bad' \} 'ExpiringSoon' \{ 'Warn' \} default \{ 'Ok' \}"
        }

        It 'clears the token box when Tanium rejects the token, and tolerates outcomes without a payload' {
            $harness = @(
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$getTaniumPayload'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$setTaniumHelpShown'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$applyTaniumOutcome')
            ) -join [Environment]::NewLine
            $result = & $script:TaniumGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $controls = @{
                    TaniumApiTokenBox          = New-Object Windows.Controls.PasswordBox
                    TaniumConnectionStatusText = New-Object Windows.Controls.TextBlock
                    TaniumTokenHelpPanel       = New-Object Windows.Controls.Border
                    TaniumTokenHelpButton      = New-Object Windows.Controls.Button
                }
                $controls.TaniumTokenHelpPanel.Visibility = [Windows.Visibility]::Collapsed
                $null = . ([scriptblock]::Create($HarnessText))
                $controls.TaniumApiTokenBox.Password = 'token-synthetic-test-value'
                & $applyTaniumOutcome ([pscustomobject]@{ Status = 'Failed'; ErrorMessage = 'x' }) @{}
                $kept = $controls.TaniumApiTokenBox.SecurePassword.Length
                & $applyTaniumOutcome ([pscustomobject]@{ Status = 'Completed'; Payload = @{ Warnings = @() } }) @{}
                $keptAgain = $controls.TaniumApiTokenBox.SecurePassword.Length
                # A request without an answer keeps the key and points at Test Connection.
                & $applyTaniumOutcome ([pscustomobject]@{ Status = 'Failed'; Payload = @{ TaniumNoAnswer = $true } }) @{}
                $keptNoAnswer = $controls.TaniumApiTokenBox.SecurePassword.Length
                $noAnswerStatus = [string]$controls.TaniumConnectionStatusText.Text
                & $applyTaniumOutcome ([pscustomobject]@{ Status = 'Failed'; Payload = @{ TaniumTokenRejected = $true } }) @{}
                [pscustomobject]@{
                    Kept = $kept; KeptAgain = $keptAgain; KeptNoAnswer = $keptNoAnswer; NoAnswerStatus = $noAnswerStatus
                    After = $controls.TaniumApiTokenBox.SecurePassword.Length
                    Status = [string]$controls.TaniumConnectionStatusText.Text
                    Help = [string]$controls.TaniumTokenHelpPanel.Visibility
                }
            } $harness
            $result.Kept | Should Be 26
            $result.KeptAgain | Should Be 26
            $result.KeptNoAnswer | Should Be 26
            $result.NoAnswerStatus | Should Match 'did not answer\. Select Test Connection'
            $result.After | Should Be 0
            # A rejected key also opens the steps for getting a new one.
            $result.Help | Should Be 'Visible'
            $result.Status | Should Match 'rejected the API key'
            $result.Status.Contains('token-synthetic') | Should Be $false
        }

        It 'marks the token box when no token can be used and accepts a well-formed one' {
            $harness = @(
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$failInput'),
                (Get-KNATGuiTaniumAssignmentText -Ast $script:CoreAst -Name '$checkTaniumToken')
            ) -join [Environment]::NewLine
            $result = & $script:TaniumGuiModule {
                param([string]$HarnessText)
                Set-StrictMode -Version Latest
                $controls = @{ TaniumApiTokenBox = New-Object Windows.Controls.PasswordBox }
                $state = @{ InvalidControl = $null; TaniumSavedTokenState = 'None' }
                $null = . ([scriptblock]::Create($HarnessText))
                $outcomes = New-Object 'System.Collections.Generic.List[string]'
                $run = {
                    $state.InvalidControl = $null
                    try {
                        & $checkTaniumToken
                        $outcomes.Add('accepted')
                    }
                    catch {
                        $marked = [object]::ReferenceEquals($state.InvalidControl, $controls.TaniumApiTokenBox)
                        $outcomes.Add(('refused:{0}:{1}' -f $marked, $_.Exception.Message))
                    }
                }
                & $run
                $state.TaniumSavedTokenState = 'Available'
                & $run
                $state.TaniumSavedTokenState = 'None'
                $controls.TaniumApiTokenBox.Password = 'not a token'
                & $run
                $controls.TaniumApiTokenBox.Password = 'token-0123456789abcdef0123'
                & $run
                $outcomes.ToArray()
            } $harness
            $result.Count | Should Be 4
            $result[0] | Should BeExactly 'refused:True:Paste your Tanium API key. Select "How to get an API key" for the steps.'
            $result[1] | Should BeExactly 'accepted'
            $result[2] | Should Match '^refused:True:The value is not a Tanium API token\.'
            $result[2].Contains('not a token') | Should Be $false
            $result[3] | Should BeExactly 'accepted'
        }
    }

    Context 'ConvertFrom-KNATGuiTaniumInput' {
        It 'splits computer names on commas, semicolons, spaces and new lines, trimming and removing duplicates' {
            $result = & $script:TaniumGuiModule {
                ConvertFrom-KNATGuiTaniumInput -Text "PC1, pc1;PC2`r`n  PC3.example.mil`tPC4 ,," -Kind ComputerList -Field 'NamesField'
            }
            $result.PSObject.TypeNames[0] | Should Be 'KNAT.GuiTaniumInput'
            $result.Succeeded | Should Be $true
            ($result.Values -join '|') | Should BeExactly 'PC1|PC2|PC3.example.mil|PC4'
            $result.Value | Should BeExactly 'PC1'
            ($null -eq $result.Message) | Should Be $true
        }

        It 'refuses an invalid name and names the field to mark' {
            $result = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text 'PC1, -bad, PC2' -Kind ComputerList -Field 'NamesField' }
            $result.Succeeded | Should Be $false
            $result.Field | Should BeExactly 'NamesField'
            $result.Message | Should Match "^'-bad' is not a valid computer name\."
            $result.Values.Count | Should Be 0
            $quoted = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text "PC1`"; DROP" -Kind ComputerList -Field 'F' }
            $quoted.Succeeded | Should Be $false
        }

        It 'refuses an empty list and a list over the limit, naming the limit' {
            $empty = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text " ,; `r`n" -Kind ComputerList -Field 'F' }
            $empty.Succeeded | Should Be $false
            $empty.Message | Should BeExactly 'Enter at least one computer name.'
            $over = & $script:TaniumGuiModule {
                ConvertFrom-KNATGuiTaniumInput -Text ((1..26 | ForEach-Object { "PC$_" }) -join ',') -Kind ComputerList -Maximum 25 `
                    -LimitName 'Tanium.api.liveQuestion.maximumTargets' -Field 'TargetsField'
            }
            $over.Succeeded | Should Be $false
            $over.Field | Should BeExactly 'TargetsField'
            $over.Message | Should BeExactly '26 computer names were entered; at most 25 are allowed (Tanium.api.liveQuestion.maximumTargets).'
            $atLimit = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text ((1..25 | ForEach-Object { "PC$_" }) -join ' ') -Kind ComputerList -Maximum 25 }
            $atLimit.Succeeded | Should Be $true
            $atLimit.Values.Count | Should Be 25
        }

        It 'requires exactly one name for a one-computer action' {
            $one = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text ' PC1 ' -Kind Computer }
            $one.Succeeded | Should Be $true
            $one.Value | Should BeExactly 'PC1'
            $two = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text 'PC1 PC2' -Kind Computer -Field 'F' }
            $two.Succeeded | Should Be $false
            $two.Message | Should Match '^2 computer names were entered\. This action reads one computer at a time'
            $none = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text '' -Kind Computer }
            $none.Succeeded | Should Be $false
            $none.Message | Should BeExactly 'Enter one computer name.'
        }

        It 'keeps group names and application filters whole, optional and bounded' {
            $group = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text '  All Windows Servers ' -Kind GroupName }
            $group.Succeeded | Should Be $true
            $group.Value | Should BeExactly 'All Windows Servers'
            $emptyGroup = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text '   ' -Kind GroupName }
            $emptyGroup.Succeeded | Should Be $true
            ($null -eq $emptyGroup.Value) | Should Be $true
            $requiredGroup = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text '' -Kind GroupName -Required -Field 'G' }
            $requiredGroup.Succeeded | Should Be $false
            $requiredGroup.Field | Should BeExactly 'G'
            $longGroup = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text ('G' * 257) -Kind GroupName }
            $longGroup.Succeeded | Should Be $false
            $controlGroup = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text "Group`aName" -Kind GroupName }
            $controlGroup.Succeeded | Should Be $false
            $filter = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text 'Adobe Acrobat' -Kind ApplicationFilter }
            $filter.Value | Should BeExactly 'Adobe Acrobat'
            $longFilter = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text ('a' * 129) -Kind ApplicationFilter -Field 'A' }
            $longFilter.Succeeded | Should Be $false
            $longFilter.Message | Should BeExactly 'The application name filter must be 1 to 128 characters without control characters.'
        }

        It 'repeats at most 64 characters of a refused name, without control characters' {
            $result = & $script:TaniumGuiModule { ConvertFrom-KNATGuiTaniumInput -Text ('_' + ('x' * 100)) -Kind ComputerList }
            $result.Succeeded | Should Be $false
            $result.Message.Contains(('x' * 64)) | Should Be $false
            $result.Message | Should Match "\.\.\.' is not a valid computer name"
        }
    }

    Context 'Get-KNATGuiTaniumQuestionConfirmationText' {
        It 'states the count, sensor, server, maximum wait, that endpoints run the sensor, and that it cannot be cancelled' {
            $text = & $script:TaniumGuiModule {
                Get-KNATGuiTaniumQuestionConfirmationText -ComputerName @('PC1', 'PC2', 'PC3') -Sensor 'Computer Name' -MaximumWaitSeconds 120 -ServerHost 'tanium.example.test'
            }
            $text | Should Match 'Ask a live Tanium question of 3 computers\?'
            $text | Should Match 'Sensor: Computer Name'
            $text | Should Match 'Computers: PC1, PC2, PC3'
            $text | Should Match 'Server: tanium\.example\.test'
            $text | Should Match 'endpoints run the sensor'
            $text | Should Match 'at most 120 seconds'
            $text | Should Match 'cannot be cancelled once it is issued'
            $text | Should Match 'continues on the Tanium Server until it expires'
        }

        It 'uses the singular for one computer and shortens a long list' {
            $one = & $script:TaniumGuiModule { Get-KNATGuiTaniumQuestionConfirmationText -ComputerName @('PC1') -Sensor 'Operating System' -MaximumWaitSeconds 60 }
            $one | Should Match 'of 1 computer\?'
            $one | Should Match 'Server: the configured Tanium Server'
            $many = & $script:TaniumGuiModule {
                Get-KNATGuiTaniumQuestionConfirmationText -ComputerName @(1..25 | ForEach-Object { "PC$_" }) -Sensor 'Computer Name' -MaximumWaitSeconds 120
            }
            $many | Should Match 'of 25 computers\?'
            $many | Should Match 'Computers: PC1, PC2, PC3, PC4, PC5, PC6, PC7, PC8, PC9, PC10 and 15 more'
            $many.Contains('PC11') | Should Be $false
        }
    }
}
