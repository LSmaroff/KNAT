#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
$corePath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'

Describe 'KNAT GUI responsive workspace' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $script:RwModule = Import-Module -Name $moduleManifest -Force -PassThru
        $script:CoreText = Get-Content -LiteralPath $corePath -Raw
        [xml]$script:Xaml = Get-Content -LiteralPath $xamlPath -Raw
        $script:Ns = New-Object System.Xml.XmlNamespaceManager $script:Xaml.NameTable
        $script:Ns.AddNamespace('p', 'http://schemas.microsoft.com/winfx/2006/xaml/presentation')
        $script:Ns.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
    }

    AfterAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
    }

    Context 'Display rows for the Table view' {
        It 'returns no rows for empty or null input' {
            [object[]]$rows = & $script:RwModule { @(ConvertTo-KNATGuiDisplayRow -InputObject @()) }
            $rows.Count | Should Be 0
            [object[]]$rows = & $script:RwModule { @(ConvertTo-KNATGuiDisplayRow -InputObject $null) }
            $rows.Count | Should Be 0
        }

        It 'keeps scalar values and wraps bare scalars in a Value column' {
            [object[]]$rows = & $script:RwModule {
                Set-StrictMode -Version Latest
                @(ConvertTo-KNATGuiDisplayRow -InputObject @([pscustomobject]@{ Name = 'PC01'; Total = 3; When = [datetime]'2026-12-01' }))
            }
            $rows.Count | Should Be 1
            $rows[0].Name | Should Be 'PC01'
            $rows[0].Total | Should Be 3
            ($rows[0].When -is [datetime]) | Should Be $true
            $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.GuiDisplayRow'

            [object[]]$rows = & $script:RwModule { @(ConvertTo-KNATGuiDisplayRow -InputObject @('alpha', 'beta')) }
            $rows.Count | Should Be 2
            $rows[1].Value | Should Be 'beta'
        }

        It 'flattens arrays, nested objects, and byte arrays' {
            [object[]]$rows = & $script:RwModule {
                Set-StrictMode -Version Latest
                $item = [pscustomobject]@{
                    Disks  = @('C:', 'D:')
                    Detail = [pscustomobject]@{ Ram = 16 }
                    Blob   = [byte[]](1, 2, 3, 4)
                    Many   = @(1..25)
                    Empty  = $null
                }
                @(ConvertTo-KNATGuiDisplayRow -InputObject @($item))
            }
            $rows[0].Disks | Should Be 'C:; D:'
            $rows[0].Detail | Should Be '{"Ram":16}'
            $rows[0].Blob | Should Be 'byte[4]'
            $rows[0].Many | Should Match '\(\+5 more\)$'
            $rows[0].Empty | Should Be $null
        }

        It 'shortens long text and long nested values' {
            [object[]]$rows = & $script:RwModule {
                @(ConvertTo-KNATGuiDisplayRow -InputObject @([pscustomobject]@{ Text = ('x' * 5000); Nested = @(('y' * 200), ('z' * 200)) }))
            }
            $rows[0].Text.Length | Should Be 1000
            $rows[0].Nested.Length | Should Be 300
        }

        It 'gives every row the union of columns in first-seen order' {
            [object[]]$rows = & $script:RwModule {
                @(ConvertTo-KNATGuiDisplayRow -InputObject @(
                    [pscustomobject]@{ A = 1; B = 2 },
                    [pscustomobject]@{ b = 3; C = 4 },
                    @{ D = 5 }
                ))
            }
            $rows.Count | Should Be 3
            (@($rows[0].PSObject.Properties.Name) -join ',') | Should Be 'A,B,C,D'
            (@($rows[2].PSObject.Properties.Name) -join ',') | Should Be 'A,B,C,D'
            $rows[1].B | Should Be 3
            $rows[0].C | Should Be $null
            $rows[2].D | Should Be 5
        }

        It 'does not change the original objects' {
            $original = [pscustomobject]@{ Disks = @('C:', 'D:') }
            $null = & $script:RwModule { param($o) @(ConvertTo-KNATGuiDisplayRow -InputObject @($o)) } $original
            $original.Disks.Count | Should Be 2
        }
    }

    Context 'Action work envelope' {
        It 'runs work in module scope with variables and a payload' {
            $outcome = & $script:RwModule {
                Invoke-KNATGuiActionWork -ActionName 'Probe' -WorkText '$ActionPayload.Seen = $value; @([pscustomobject]@{ Value = $value; Private = [bool](Get-Command ConvertTo-KNATGuiDisplayRow -ErrorAction SilentlyContinue) })' -Variables @{ value = 42 }
            }
            $outcome.PSObject.TypeNames[0] | Should Be 'KNAT.GuiActionOutcome'
            $outcome.Status | Should Be 'Completed'
            @($outcome.Results).Count | Should Be 1
            $outcome.Results[0].Value | Should Be 42
            $outcome.Results[0].Private | Should Be $true
            $outcome.Payload.Seen | Should Be 42
            @($outcome.DisplayRows).Count | Should Be 1
            $outcome.JsonText | Should Match '"Value":\s+42'
        }

        It 'returns a failure row instead of throwing' {
            $outcome = & $script:RwModule {
                Invoke-KNATGuiActionWork -ActionName 'Broken' -WorkText 'throw "Synthetic failure."'
            }
            $outcome.Status | Should Be 'Failed'
            $outcome.ErrorMessage | Should Be 'Synthetic failure.'
            $outcome.Results[0].Action | Should Be 'Broken'
            $outcome.Results[0].Status | Should Be 'Failed'
        }

        It 'applies the display limit with a notice' {
            $outcome = & $script:RwModule {
                Invoke-KNATGuiActionWork -ActionName 'Many' -WorkText '1..30 | ForEach-Object { [pscustomobject]@{ N = $_ } }' -DisplayLimit 10
            }
            @($outcome.Results).Count | Should Be 10
            $outcome.DisplayLimitApplied | Should Be $true
            $outcome.Notice | Should Match 'first 10 rows'
        }
    }

    Context 'Background worker' {
        It 'runs an action off the calling thread, cancels a slow one, and is reusable' {
            $result = & $script:RwModule {
                param($ManifestPath)
                $worker = New-KNATGuiActionWorker -ModuleManifestPath $ManifestPath
                try {
                    $wait = {
                        param($Seconds)
                        $sw = [Diagnostics.Stopwatch]::StartNew()
                        while (-not $worker.AsyncResult.IsCompleted -and $sw.Elapsed.TotalSeconds -lt $Seconds) { Start-Sleep -Milliseconds 20 }
                    }
                    $startWatch = [Diagnostics.Stopwatch]::StartNew()
                    Start-KNATGuiAction -Worker $worker -ActionName 'Slow' -Work { Start-Sleep -Seconds 30; 'never' }
                    $startMs = $startWatch.ElapsedMilliseconds
                    $busyThrew = $false
                    try { Start-KNATGuiAction -Worker $worker -ActionName 'Second' -Work { 1 } } catch { $busyThrew = $true }
                    Start-Sleep -Milliseconds 300
                    $stopWatch = [Diagnostics.Stopwatch]::StartNew()
                    $stopRequested = Stop-KNATGuiAction -Worker $worker
                    & $wait 5
                    $cancelled = Receive-KNATGuiAction -Worker $worker
                    $stopMs = $stopWatch.ElapsedMilliseconds

                    Start-KNATGuiAction -Worker $worker -ActionName 'Again' -Work { @([pscustomobject]@{ Value = $value * 2 }) } -Variables @{ value = 21 }
                    & $wait 60
                    $again = Receive-KNATGuiAction -Worker $worker
                    [pscustomobject]@{
                        StartMs = $startMs; BusyThrew = $busyThrew; StopRequested = $stopRequested; StopMs = $stopMs
                        Cancelled = $cancelled.Status; AgainStatus = $again.Status; AgainValue = $again.Results[0].Value
                        Idle = ($null -eq $worker.PowerShell); Count = $worker.ActionCount
                    }
                }
                finally {
                    Close-KNATGuiActionWorker -Worker $worker
                }
            } $moduleManifest
            $result.StartMs | Should BeLessThan 2000
            $result.BusyThrew | Should Be $true
            $result.StopRequested | Should Be $true
            $result.Cancelled | Should Be 'Cancelled'
            $result.StopMs | Should BeLessThan 5000
            $result.AgainStatus | Should Be 'Completed'
            $result.AgainValue | Should Be 42
            $result.Idle | Should Be $true
            $result.Count | Should Be 2
        }

        It 'closes a null or idle worker without error' {
            { & $script:RwModule { Close-KNATGuiActionWorker -Worker $null } } | Should Not Throw
        }
    }

    Context 'Window markup' {
        It 'declares the result splitter, summary, progress, and cancel controls' {
            foreach ($name in @('WorkspaceRow', 'ResultRow', 'ResultSplitter', 'ResultSummaryText', 'ActionProgressBar', 'CancelActionButton')) {
                $node = $script:Xaml.SelectSingleNode("//*[@x:Name='$name']", $script:Ns)
                ($null -ne $node) | Should Be $true
            }
            $script:Xaml.SelectSingleNode("//p:GridSplitter[@x:Name='ResultSplitter']", $script:Ns) | Should Not BeNullOrEmpty
        }

        It 'starts progress and cancel hidden, outside the workspace tabs' {
            foreach ($name in @('ActionProgressBar', 'CancelActionButton')) {
                $node = $script:Xaml.SelectSingleNode("//*[@x:Name='$name']", $script:Ns)
                $node.GetAttribute('Visibility') | Should Be 'Collapsed'
                $inTabs = $script:Xaml.SelectSingleNode("//p:TabControl[@x:Name='WorkspaceTabControl']//*[@x:Name='$name']", $script:Ns)
                $inTabs | Should BeNullOrEmpty
            }
        }

        It 'gives every text box and combo box an accessible name' {
            $missing = @(
                $script:Xaml.SelectNodes('//p:TextBox | //p:ComboBox', $script:Ns) |
                    Where-Object { [string]::IsNullOrWhiteSpace($_.GetAttribute('AutomationProperties.Name')) } |
                    ForEach-Object { $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') }
            )
            ($missing -join ',') | Should Be ''
        }

        It 'puts each workspace tab in a scroll viewer with a minimum content width' {
            $tabs = @($script:Xaml.SelectNodes("//p:TabControl[@x:Name='WorkspaceTabControl']/p:TabItem", $script:Ns))
            $tabs.Count | Should Be 8
            foreach ($tab in $tabs) {
                $viewer = $tab.SelectSingleNode('p:ScrollViewer', $script:Ns)
                ($null -ne $viewer) | Should Be $true
                $viewer.SelectSingleNode('p:Grid | p:StackPanel', $script:Ns).GetAttribute('MinWidth') | Should Be '700'
            }
        }
    }

    Context 'Window controller' {
        It 'runs actions through the background worker' {
            $script:CoreText | Should Match 'New-KNATGuiActionWorker -ModuleManifestPath'
            $script:CoreText | Should Match 'Start-KNATGuiAction -Worker'
            $script:CoreText | Should Match 'Receive-KNATGuiAction -Worker'
            $script:CoreText | Should Match 'Close-KNATGuiActionWorker -Worker'
        }

        It 'keeps write and submit actions not cancellable' {
            foreach ($actionName in @('Write Health Report', 'Create Support Bundle', 'Preview DRA Group Moves (-WhatIf)', 'Execute DRA Group Moves', 'Create DRA Handoff Artifact')) {
                $pattern = "runAction '" + [regex]::Escape($actionName) + "'[\s\S]*?-NotCancellable"
                $script:CoreText | Should Match $pattern
            }
        }

        It 'maps Enter only to read-only buttons' {
            $block = [regex]::Match($script:CoreText, '\$enterActions = @\{([\s\S]*?)\n    \}').Groups[1].Value
            $block | Should Not BeNullOrEmpty
            $targets = @([regex]::Matches($block, "=\s*'(\w+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
            $allowed = @('SummaryButton', 'EndpointInventoryButton', 'HealthAssessmentButton', 'DirectorySearchButton', 'DirectoryDetailButton',
                'DirectoryCompareButton', 'DirectoryReportButton', 'OperationsRefreshButton', 'OperationsDetailButton', 'DRAQueryButton')
            foreach ($target in $targets) {
                ($allowed -contains $target) | Should Be $true
            }
            $block | Should Not Match 'Export|Execute|WhatIf|Create|Install|Bundle'
        }

        It 'ignores DRA group-move validation results from older inputs' {
            $script:CoreText | Should Match '\$state\.DRAGroupMoveInputGeneration\+\+'
            $script:CoreText | Should Match '\$state\.DRAGroupMoveInputGeneration -ne \[int\]\$Context\.Generation'
        }

        It 'blocks closing the window during an action that cannot be cancelled' {
            $script:CoreText | Should Match 'Add_Closing'
            $script:CoreText | Should Match '-not \$state\.ActionCancellable'
        }
    }

    Context 'Module surface' {
        It 'keeps the worker and display helpers private' {
            $exported = @((Get-Module -Name KNAT).ExportedFunctions.Keys)
            foreach ($name in @('ConvertTo-KNATGuiDisplayRow', 'Invoke-KNATGuiActionWork', 'New-KNATGuiActionWorker', 'Start-KNATGuiAction', 'Receive-KNATGuiAction', 'Stop-KNATGuiAction', 'Close-KNATGuiActionWorker')) {
                ($exported -contains $name) | Should Be $false
                $found = & $script:RwModule { param($n) [bool](Get-Command -Name $n -ErrorAction SilentlyContinue) } $name
                $found | Should Be $true
            }
            $exported.Count | Should Be 60
        }
    }
}
