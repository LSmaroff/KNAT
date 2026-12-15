#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$xamlPath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\UI\MainWindow.xaml'
$corePath = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI\Show-KNATMainWindowCore.ps1'
$uiPrivateRoot = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\Private\UI'

Describe 'KNAT GUI operation history workspace' {
    BeforeAll {
        Get-Module -Name KNAT -All | Remove-Module -Force -ErrorAction SilentlyContinue
        $script:OpsModule = Import-Module -Name $moduleManifest -Force -PassThru
        $script:FixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('KNAT-Pester-GuiOps-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:FixtureRoot -ItemType Directory -Force

        $script:EmptyRoot = Join-Path $script:FixtureRoot 'Empty'
        $script:OneRoot = Join-Path $script:FixtureRoot 'One'
        $script:ManyRoot = Join-Path $script:FixtureRoot 'Many'
        $script:MalformedRoot = Join-Path $script:FixtureRoot 'Malformed'
        foreach ($root in @($script:EmptyRoot, $script:OneRoot, $script:ManyRoot, $script:MalformedRoot)) {
            $null = New-Item -Path $root -ItemType Directory -Force
        }

        $script:OneId = [guid]'11111111-1111-1111-1111-111111111111'
        $script:ManyIds = @(
            [guid]'22222222-2222-2222-2222-222222222201',
            [guid]'22222222-2222-2222-2222-222222222202',
            [guid]'22222222-2222-2222-2222-222222222203'
        )
        $script:GoodId = [guid]'33333333-3333-3333-3333-333333333301'
        $script:BadJsonId = [guid]'33333333-3333-3333-3333-333333333302'
        $script:BadLinesId = [guid]'33333333-3333-3333-3333-333333333303'
        $script:BareId = [guid]'33333333-3333-3333-3333-333333333304'

        & $script:OpsModule {
            param($OneRoot, $OneId, $ManyRoot, $ManyIds, $MalformedRoot, $GoodId, $BadJsonId, $BadLinesId, $BareId)
            $start = [datetime]'2026-12-01T08:00:00'

            $one = New-KNATOperation -FunctionName 'Get-KNATComputerSummary' -Category Inventory -ReadOnly -OperationId $OneId `
                -StartTime $start -EndTime $start.AddSeconds(95) -TargetCount 2 -CompletedCount 2 -SucceededCount 1 -FailedCount 1 `
                -Status CompletedWithErrors -ReportPath 'C:\Reports\one.json'
            $null = Save-KNATOperationRecord -Operation $one -OperationRoot $OneRoot
            foreach ($step in 1..5) {
                $progress = New-KNATProgressEvent -OperationId $OneId -FunctionName 'Get-KNATComputerSummary' -Status Running `
                    -TotalCount 5 -CompletedCount $step -SucceededCount $step -Message ("Step {0}" -f $step) `
                    -Timestamp ([datetimeoffset]$start.AddSeconds($step))
                $null = Save-KNATProgressEvent -ProgressEvent $progress -OperationRoot $OneRoot
            }
            foreach ($index in 1..4) {
                $target = New-KNATTargetResult -OperationId $OneId -FunctionName 'Get-KNATComputerSummary' -Target ("PC{0:00}" -f $index) `
                    -ReadOnly -Succeeded $true -Status Succeeded -Data ([pscustomobject]@{ Items=@(1,2,3); Name=("PC{0:00}" -f $index) }) `
                    -Timestamp $start.AddSeconds(10 + $index)
                $null = Save-KNATTargetResult -TargetResult $target -OperationRoot $OneRoot
            }
            $failure = New-KNATErrorRecord -Category Authorization -Summary 'Access is denied on PC05.' -Code 'E_ACCESS' -Target 'PC05'
            $failed = New-KNATTargetResult -OperationId $OneId -FunctionName 'Get-KNATComputerSummary' -Target 'PC05' `
                -ReadOnly -Succeeded $false -Status Failed -Error $failure -Timestamp $start.AddSeconds(20)
            $null = Save-KNATTargetResult -TargetResult $failed -OperationRoot $OneRoot

            $functions = @('Get-KNATService', 'Get-KNATProcess', 'Get-KNATService')
            $statuses = @('Completed', 'Failed', 'Completed')
            for ($index = 0; $index -lt 3; $index++) {
                $many = New-KNATOperation -FunctionName $functions[$index] -Category Inventory -ReadOnly -OperationId $ManyIds[$index] `
                    -StartTime $start.AddHours($index) -EndTime $start.AddHours($index).AddMinutes(1) -TargetCount 1 -CompletedCount 1 `
                    -SucceededCount ([int]($statuses[$index] -eq 'Completed')) -FailedCount ([int]($statuses[$index] -eq 'Failed')) `
                    -Status $statuses[$index]
                $null = Save-KNATOperationRecord -Operation $many -OperationRoot $ManyRoot
            }

            $good = New-KNATOperation -FunctionName 'Get-KNATSession' -Category Inventory -ReadOnly -OperationId $GoodId `
                -StartTime $start -EndTime $start.AddMinutes(2) -TargetCount 1 -CompletedCount 1 -SucceededCount 1 -Status Completed
            $null = Save-KNATOperationRecord -Operation $good -OperationRoot $MalformedRoot
            $badLines = New-KNATOperation -FunctionName 'Get-KNATPrinter' -Category Inventory -ReadOnly -OperationId $BadLinesId `
                -StartTime $start.AddMinutes(5) -EndTime $start.AddMinutes(6) -TargetCount 1 -CompletedCount 1 -FailedCount 1 -Status CompletedWithErrors
            $null = Save-KNATOperationRecord -Operation $badLines -OperationRoot $MalformedRoot
            $bare = New-KNATOperation -FunctionName 'Get-KNATPrintJob' -Category Inventory -ReadOnly -OperationId $BareId `
                -StartTime $start.AddMinutes(7) -Status Running -TargetCount 1
            $null = Save-KNATOperationRecord -Operation $bare -OperationRoot $MalformedRoot
        } $script:OneRoot $script:OneId $script:ManyRoot $script:ManyIds $script:MalformedRoot $script:GoodId $script:BadJsonId $script:BadLinesId $script:BareId

        $badJsonFolder = Join-Path $script:MalformedRoot $script:BadJsonId.ToString('D')
        $null = New-Item -Path $badJsonFolder -ItemType Directory -Force
        [IO.File]::WriteAllText((Join-Path $badJsonFolder 'operation.json'), '{ "OperationId": "not closed"', (New-Object Text.UTF8Encoding($false)))
        $notGuidFolder = Join-Path $script:MalformedRoot 'not-an-operation-id'
        $null = New-Item -Path $notGuidFolder -ItemType Directory -Force
        [IO.File]::WriteAllText((Join-Path $notGuidFolder 'operation.json'), '{}', (New-Object Text.UTF8Encoding($false)))
        $badLinesFolder = Join-Path $script:MalformedRoot $script:BadLinesId.ToString('D')
        [IO.File]::WriteAllText((Join-Path $badLinesFolder 'progress.jsonl'), "{ broken progress`n", (New-Object Text.UTF8Encoding($false)))
        [IO.File]::WriteAllText((Join-Path $badLinesFolder 'results.jsonl'), "{ broken result`n", (New-Object Text.UTF8Encoding($false)))

        # Failed-target sampling fixtures: real failures followed by error-free
        # cancelled rows, a cancellation request, and a partial stored error.
        $script:SampledRoot = Join-Path $script:FixtureRoot 'Sampled'
        $null = New-Item -Path $script:SampledRoot -ItemType Directory -Force
        $script:SampleId = [guid]'44444444-4444-4444-4444-444444444401'
        $script:CancelId = [guid]'44444444-4444-4444-4444-444444444402'
        $script:PartialId = [guid]'44444444-4444-4444-4444-444444444403'
        & $script:OpsModule {
            param($Root, $SampleId, $CancelId, $PartialId)
            $start = [datetime]'2026-12-02T08:00:00'
            $save = {
                param($Id, $Target, $Status, $Seconds, $ErrorRecord)
                $parameters = @{
                    OperationId = $Id; FunctionName = 'Get-KNATComputerSummary'; Target = $Target; ReadOnly = $true
                    Succeeded = $false; Status = $Status; Timestamp = $start.AddSeconds($Seconds)
                }
                if ($null -ne $ErrorRecord) { $parameters.Error = $ErrorRecord }
                $null = Save-KNATTargetResult -TargetResult (New-KNATTargetResult @parameters) -OperationRoot $Root
            }

            $sample = New-KNATOperation -FunctionName 'Get-KNATComputerSummary' -Category Inventory -ReadOnly -OperationId $SampleId `
                -StartTime $start -EndTime $start.AddMinutes(3) -TargetCount 30 -CompletedCount 30 -FailedCount 12 -TimedOutCount 1 -SkippedCount 2 `
                -CancelledCount 15 -Status Cancelled
            $null = Save-KNATOperationRecord -Operation $sample -OperationRoot $Root
            foreach ($index in 1..12) {
                $target = 'F{0:00}' -f $index
                & $save $SampleId $target 'Failed' $index (New-KNATErrorRecord -Category Authorization -Code 'E_ACCESS' -Summary ("Access is denied on {0}." -f $target) -Target $target)
            }
            & $save $SampleId 'T13' 'TimedOut' 13 (New-KNATErrorRecord -Category Timeout -Code 'E_TIMEOUT' -Summary 'The target did not answer in time.' -Target 'T13')
            # Unsuccessful outcomes without an error are not failures and must not
            # displace real failures from the sample.
            & $save $SampleId 'S13' 'SkippedInvalidTarget' 13 $null
            & $save $SampleId 'D13' 'Declined' 13 $null
            foreach ($index in 14..28) { & $save $SampleId ('C{0:00}' -f $index) 'Cancelled' $index $null }
            $cancelPath = Get-KNATCancellationRequestPath -OperationId $SampleId -OperationRoot $Root
            [IO.File]::WriteAllText($cancelPath, '{}', (New-Object Text.UTF8Encoding($false)))

            $cancel = New-KNATOperation -FunctionName 'Get-KNATComputerSummary' -Category Inventory -ReadOnly -OperationId $CancelId `
                -StartTime $start.AddMinutes(10) -EndTime $start.AddMinutes(11) -TargetCount 13 -CompletedCount 13 -FailedCount 1 `
                -CancelledCount 12 -Status Cancelled
            $null = Save-KNATOperationRecord -Operation $cancel -OperationRoot $Root
            & $save $CancelId 'PC00' 'Failed' 600 (New-KNATErrorRecord -Category Authorization -Code 'E_ACCESS' -Summary 'Access is denied on PC00.' -Target 'PC00')
            foreach ($index in 1..12) { & $save $CancelId ('PC{0:00}' -f $index) 'Cancelled' (600 + $index) $null }

            $partial = New-KNATOperation -FunctionName 'Get-KNATComputerSummary' -Category Inventory -ReadOnly -OperationId $PartialId `
                -StartTime $start.AddMinutes(20) -EndTime $start.AddMinutes(21) -TargetCount 1 -CompletedCount 1 -FailedCount 1 -Status CompletedWithErrors
            $null = Save-KNATOperationRecord -Operation $partial -OperationRoot $Root
            & $save $PartialId 'PX01' 'Failed' 1200 (New-KNATErrorRecord -Category Authorization -Code 'E_ACCESS' -Summary 'Partial error record.' -Target 'PX01')
        } $script:SampledRoot $script:SampleId $script:CancelId $script:PartialId

        # Remove Code from the stored error to simulate a partial record.
        $partialResults = Join-Path (Join-Path $script:SampledRoot $script:PartialId.ToString('D')) 'results.jsonl'
        $partialRecord = [IO.File]::ReadAllText($partialResults).Trim() | ConvertFrom-Json
        $partialRecord.Error.PSObject.Properties.Remove('Code')
        [IO.File]::WriteAllText($partialResults, (($partialRecord | ConvertTo-Json -Depth 20 -Compress) + "`n"), (New-Object Text.UTF8Encoding($false)))

        $script:WildcardFolder = Join-Path $script:FixtureRoot 'ops[a]'
        $null = [IO.Directory]::CreateDirectory($script:WildcardFolder)
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
        if ($null -ne $script:FixtureRoot -and (Test-Path -LiteralPath $script:FixtureRoot)) {
            Remove-Item -LiteralPath $script:FixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'ships a read-only Operations workspace with every control present' {
        [xml]$xaml = [IO.File]::ReadAllText($xamlPath)
        $manager = New-Object System.Xml.XmlNamespaceManager $xaml.NameTable
        $manager.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
        foreach ($name in @(
            'OperationsWorkspaceTabItem', 'OperationsStatusText', 'OperationsRootTextBox',
            'OperationsTailTextBox', 'OperationsFunctionTextBox', 'OperationsStatusComboBox',
            'OperationsRefreshButton', 'OperationsDataGrid', 'OperationsOperationIdTextBox',
            'OperationsDetailButton', 'OperationsProgressButton', 'OperationsProgressHistoryButton',
            'OperationsResultsButton'
        )) {
            ($null -ne $xaml.SelectSingleNode("//*[@x:Name='$name']", $manager)) | Should Be $true
        }
        $tab = $xaml.SelectSingleNode("//*[@x:Name='OperationsWorkspaceTabItem']", $manager)
        [string]$tab.Header | Should Be 'Operations'
        [string]$xaml.SelectSingleNode("//*[@x:Name='OperationsTailTextBox']", $manager).Text | Should Be '100'
        [string]$xaml.SelectSingleNode("//*[@x:Name='OperationsDataGrid']", $manager).IsReadOnly | Should Be 'True'
        foreach ($button in @('OperationsDetailButton', 'OperationsProgressButton', 'OperationsProgressHistoryButton', 'OperationsResultsButton')) {
            [string]$xaml.SelectSingleNode("//*[@x:Name='$button']", $manager).IsEnabled | Should Be 'False'
        }
        $tabNames = @($tab.SelectNodes('.//*[@x:Name]', $manager) | ForEach-Object { $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') })
        @($tabNames | Where-Object { $_ -match 'Delete|Purge|Remove|Stop|Cancel|Kill' }).Count | Should Be 0
    }

    It 'wires every Operations action only to local public operation readers' {
        $core = [IO.File]::ReadAllText($corePath)
        foreach ($text in @(
            'OperationsRefreshButton.Add_Click', 'OperationsDataGrid.Add_SelectionChanged',
            'OperationsOperationIdTextBox.Add_TextChanged', 'OperationsDetailButton.Add_Click',
            'OperationsProgressButton.Add_Click', 'OperationsProgressHistoryButton.Add_Click',
            'OperationsResultsButton.Add_Click', 'Get-KNATGuiOperationList', 'Get-KNATGuiOperationDetail',
            'Get-KNATGuiOperationProgress', 'Get-KNATGuiOperationResult', 'ConvertFrom-KNATGuiOperationRequest',
            '-DisplayLimit $operationListRequest.Tail', '-DisplayLimit $selectedOperationRequest.Tail'
        )) {
            $core.Contains($text) | Should Be $true
        }
        $core.Contains('Stop-KNATOperation') | Should Be $false
        $helperText = (@(
            'Get-KNATGuiOperationList.ps1', 'Get-KNATGuiOperationDetail.ps1', 'Get-KNATGuiOperationProgress.ps1',
            'Get-KNATGuiOperationResult.ps1', 'ConvertFrom-KNATGuiOperationRequest.ps1', 'Resolve-KNATGuiOperationRoot.ps1',
            'ConvertTo-KNATGuiOperationRow.ps1', 'ConvertTo-KNATGuiTargetError.ps1', 'Get-KNATGuiDriveType.ps1'
        ) | ForEach-Object { [IO.File]::ReadAllText((Join-Path $uiPrivateRoot $_)) }) -join [Environment]::NewLine
        foreach ($reader in @('Get-KNATOperation ', 'Get-KNATOperationProgress ', 'Get-KNATOperationResult ')) {
            $helperText.Contains($reader) | Should Be $true
        }
        foreach ($forbidden in @(
            'Stop-KNATOperation', 'Remove-Item', 'Set-Content', 'Out-File', 'New-Item', 'Invoke-Command',
            'New-CimSession', 'Get-CimInstance', 'Invoke-WebRequest', 'Get-KNATDRA', 'Find-KNATAD', 'ConvertFrom-Json'
        )) {
            $helperText.Contains($forbidden) | Should Be $false
        }
    }

    It 'fills the operation ID on selection without reading operation history' {
        $core = [IO.File]::ReadAllText($corePath)
        $match = [regex]::Match($core, '(?s)OperationsDataGrid\.Add_SelectionChanged\(\{(.*?)\n    \}\)')
        $match.Success | Should Be $true
        $handler = $match.Groups[1].Value
        $handler.Contains('OperationsOperationIdTextBox.Text') | Should Be $true

        # Setting the ID text fires TextChanged, which runs $refreshOperationControls.
        # None of the code that runs on selection may read operation history.
        $textChanged = [regex]::Match($core, 'OperationsOperationIdTextBox\.Add_TextChanged\(\{([^\r\n]*)\}\)')
        $textChanged.Success | Should Be $true
        $refresh = [regex]::Match($core, '(?s)\$refreshOperationControls = \{(.*?)\n    \}')
        $refresh.Success | Should Be $true
        foreach ($body in @($handler, $textChanged.Groups[1].Value, $refresh.Groups[1].Value)) {
            $body.Contains('$runAction') | Should Be $false
            ([regex]::IsMatch($body, 'Get-KNAT(Gui)?Operation|ConvertFrom-KNATGuiOperationRequest|Get-Content|ReadAll|ReadLines|Test-Path')) | Should Be $false
        }
        $textChanged.Groups[1].Value.Trim() | Should BeExactly '& $refreshOperationControls'
    }

    It 'keeps every Operations helper private' {
        foreach ($name in @(
            'Resolve-KNATGuiOperationRoot', 'ConvertFrom-KNATGuiOperationRequest', 'ConvertTo-KNATGuiOperationRow',
            'Get-KNATGuiOperationList', 'Get-KNATGuiOperationDetail', 'Get-KNATGuiOperationProgress',
            'Get-KNATGuiOperationResult', 'ConvertTo-KNATGuiTargetError', 'Get-KNATGuiDriveType'
        )) {
            ($null -eq (Get-Command -Name $name -ErrorAction SilentlyContinue)) | Should Be $true
        }
        @($script:OpsModule.ExportedFunctions.Keys).Count | Should Be 69
    }

    It 'bounds the row limit and validates function status and operation ID input' {
        $state = & $script:OpsModule {
            param($Root)
            $accepted = @(
                (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root).Tail,
                (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText ' 1 ').Tail,
                (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText '1000').Tail
            )
            $rejected = 0
            foreach ($text in @('0', '1001', 'abc', '-5', '1.5', '10 0', '99999999999')) {
                try { $null = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText $text }
                catch { if ($_.Exception.Message -match 'Row limit') { $rejected++ } }
            }
            $filtered = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -FunctionText ' Get-KNATService ' -StatusText 'completedwitherrors'
            $badFilters = 0
            foreach ($functionText in @('Get-KNAT*', 'Get KNATService', 'Get-KNATService;Remove-Item')) {
                try { $null = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -FunctionText $functionText }
                catch { if ($_.Exception.Message -match 'Function filter') { $badFilters++ } }
            }
            try { $null = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -StatusText 'Deleted' }
            catch { if ($_.Exception.Message -match 'not a recognized operation status') { $badFilters++ } }
            $badIds = 0
            foreach ($idText in @('not-a-guid', '00000000-0000-0000-0000-000000000000')) {
                try { $null = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $idText }
                catch { if ($_.Exception.Message -match 'non-empty GUID') { $badIds++ } }
            }
            try { $null = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -RequireOperationId }
            catch { if ($_.Exception.Message -match 'Select an operation') { $badIds++ } }
            [pscustomobject]@{
                Accepted   = $accepted
                Rejected   = $rejected
                Function   = $filtered.FunctionName
                Status     = $filtered.Status
                BadFilters = $badFilters
                BadIds     = $badIds
                ParsedId   = (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText '{11111111-1111-1111-1111-111111111111}').OperationId
                TypeName   = (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root).PSObject.TypeNames[0]
            }
        } $script:EmptyRoot
        ($state.Accepted -join ',') | Should Be '100,1,1000'
        $state.Rejected | Should Be 7
        $state.Function | Should BeExactly 'Get-KNATService'
        $state.Status | Should BeExactly 'CompletedWithErrors'
        $state.BadFilters | Should Be 4
        $state.BadIds | Should Be 3
        $state.ParsedId | Should Be ([guid]'11111111-1111-1111-1111-111111111111')
        $state.TypeName | Should Be 'KNAT.GuiOperationRequest'
    }

    It 'accepts only existing local operation-history folders' {
        $missing = Join-Path $script:FixtureRoot 'DoesNotExist'
        $state = & $script:OpsModule {
            param($Existing, $Missing)
            $rejections = New-Object 'System.Collections.Generic.List[string]'
            $bad = @(
                ([string][char]92 + [char]92 + 'server\share\Operations'),
                '//server/share/Operations',
                'file:///C:/Operations',
                'FileSystem::C:\Operations',
                'HKLM:\SOFTWARE\KNAT',
                'C:\Operations\*',
                'C:\Operations\[a]',
                'Operations',
                '.\Operations',
                'C:Operations',
                $Missing
            )
            foreach ($path in $bad) {
                try {
                    $null = Resolve-KNATGuiOperationRoot -OperationRoot $path
                    $rejections.Add("ACCEPTED:$path")
                }
                catch {
                    $rejections.Add('rejected')
                }
            }
            $driveRoot = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Existing))
            [pscustomobject]@{
                Rejections = @($rejections.ToArray())
                Default    = Resolve-KNATGuiOperationRoot -OperationRoot '   '
                Expected   = Get-KNATOperationRoot
                Existing   = Resolve-KNATGuiOperationRoot -OperationRoot ($Existing + '\')
                ExpectedDriveRoot = $driveRoot
                DriveRoot  = Resolve-KNATGuiOperationRoot -OperationRoot $driveRoot
                MissingMessage = $(try { $null = Resolve-KNATGuiOperationRoot -OperationRoot $Missing; '' } catch { $_.Exception.Message })
            }
        } $script:EmptyRoot $missing
        @($state.Rejections | Where-Object { $_ -ne 'rejected' }).Count | Should Be 0
        $state.Rejections.Count | Should Be 11
        $state.Default | Should Be $state.Expected
        $state.Existing | Should Be ([IO.Path]::GetFullPath($script:EmptyRoot))
        $state.DriveRoot | Should BeExactly $state.ExpectedDriveRoot
        $state.MissingMessage | Should Match 'does not exist'
    }

    It 'rejects each class of unsafe operation-history folder with its own reason' {
        $messages = & $script:OpsModule {
            param($WildcardFolder)
            $read = {
                param($Path)
                try { $null = Resolve-KNATGuiOperationRoot -OperationRoot $Path; "ACCEPTED:$Path" } catch { $_.Exception.Message }
            }
            [pscustomobject]@{
                Unc       = & $read ([string][char]92 + [char]92 + 'server\share\Operations')
                Slashes   = & $read '//server/share/Operations'
                Uri       = & $read 'file:///C:/Operations'
                Provider  = & $read 'FileSystem::C:\Operations'
                Registry  = & $read 'HKLM:\SOFTWARE\KNAT'
                Wildcard  = & $read $WildcardFolder
                Relative  = & $read '.\Operations'
                DriveRel  = & $read 'C:Operations'
                LongPath  = & $read ('C:\' + ('a' * 260))
            }
        } $script:WildcardFolder
        (Test-Path -LiteralPath $script:WildcardFolder -PathType Container) | Should Be $true
        foreach ($name in @('Unc', 'Slashes', 'Uri', 'Provider', 'Registry', 'DriveRel')) {
            $messages.$name | Should Match 'local file-system path'
        }
        $messages.Wildcard | Should Match 'wildcard'
        $messages.Relative | Should Match 'starts with a drive letter'
        $messages.LongPath | Should Match '240 characters'
    }

    # Pester 3.4 keeps a mock for the rest of its Describe or Context, so the
    # network-drive mock lives in its own Context.
    Context 'mapped network drive' {
        It 'rejects a folder on a mapped network drive' {
            Mock -ModuleName KNAT Get-KNATGuiDriveType { [IO.DriveType]::Network }
            $message = & $script:OpsModule {
                param($Existing)
                try { $null = Resolve-KNATGuiOperationRoot -OperationRoot $Existing; 'ACCEPTED' } catch { $_.Exception.Message }
            } $script:EmptyRoot
            $message | Should Match 'mapped network drive'
            Assert-MockCalled -ModuleName KNAT Get-KNATGuiDriveType -Times 1 -Scope It
        }
    }

    It 'lists zero operations with an explanatory notice' {
        $state = & $script:OpsModule {
            param($EmptyRoot, $ManyRoot)
            [pscustomobject]@{
                Empty    = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $EmptyRoot)
                NoMatch  = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $ManyRoot -FunctionText 'Get-KNATPrinter')
                Missing  = Get-KNATGuiOperationList -Request ([pscustomobject]@{ OperationRoot=(Join-Path $EmptyRoot 'NotCreated'); Tail=100; FunctionName=$null; Status=$null })
            }
        } $script:EmptyRoot $script:ManyRoot
        $state.Empty.PSObject.TypeNames[0] | Should Be 'KNAT.GuiOperationList'
        @($state.Empty.Items).Count | Should Be 0
        $state.Empty.Truncated | Should Be $false
        ($state.Empty.Warnings -join ' ') | Should Match 'No operation records were found'
        @($state.NoMatch.Items).Count | Should Be 0
        ($state.NoMatch.Warnings -join ' ') | Should Match 'No operation matched'
        @($state.Missing.Items).Count | Should Be 0
        ($state.Missing.Warnings -join ' ') | Should Match 'does not exist yet'
    }

    It 'lists one operation as a typed flat row' {
        $list = & $script:OpsModule {
            param($Root)
            Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root)
        } $script:OneRoot
        $rows = @($list.Items)
        $rows.Count | Should Be 1
        $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.GuiOperationRow'
        $rows[0].OperationId | Should Be '11111111-1111-1111-1111-111111111111'
        $rows[0].Function | Should Be 'Get-KNATComputerSummary'
        $rows[0].Status | Should Be 'CompletedWithErrors'
        $rows[0].Duration | Should Be '00:01:35'
        $rows[0].FailedCount | Should Be 1
        ($null -eq $rows[0].ReadError) | Should Be $true
        @($list.Warnings).Count | Should Be 0
    }

    It 'lists many operations newest first and reports truncation at the row limit' {
        $state = & $script:OpsModule {
            param($Root)
            [pscustomobject]@{
                All       = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root)
                Limited   = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText '2')
                Exact     = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText '3')
                ByFunction = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -FunctionText 'Get-KNATService')
                ByStatus  = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -StatusText 'Failed')
            }
        } $script:ManyRoot
        (@($state.All.Items).OperationId -join ',') | Should Be '22222222-2222-2222-2222-222222222203,22222222-2222-2222-2222-222222222202,22222222-2222-2222-2222-222222222201'
        $state.All.Truncated | Should Be $false
        @($state.Limited.Items).Count | Should Be 2
        $state.Limited.Truncated | Should Be $true
        @($state.Limited.Items)[0].OperationId | Should Be '22222222-2222-2222-2222-222222222203'
        $state.Exact.Truncated | Should Be $false
        @($state.ByFunction.Items).Count | Should Be 2
        @($state.ByStatus.Items).Count | Should Be 1
        @($state.ByStatus.Items)[0].Function | Should Be 'Get-KNATProcess'
    }

    It 'keeps readable history visible when one operation record is malformed' {
        $list = & $script:OpsModule {
            param($Root)
            Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root)
        } $script:MalformedRoot
        $rows = @($list.Items)
        $rows.Count | Should Be 5
        @($rows | Where-Object { $_.Status -eq 'Unreadable' }).Count | Should Be 2
        $rows[0].Status | Should Be 'Unreadable'
        $rows[1].Status | Should Be 'Unreadable'
        (@($rows | Where-Object { $_.Status -eq 'Unreadable' }).ReadError -join ' ') | Should Match 'not an operation ID'
        (@($rows | Where-Object { $_.Status -ne 'Unreadable' }).OperationId -join ',') | Should Be '33333333-3333-3333-3333-333333333304,33333333-3333-3333-3333-333333333303,33333333-3333-3333-3333-333333333301'
        ($list.Warnings -join ' ') | Should Match '2 operation folder'
    }

    It 'applies function and status filters and the row limit when falling back past a malformed record' {
        $state = & $script:OpsModule {
            param($Root)
            [pscustomobject]@{
                ByFunction = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -FunctionText 'Get-KNATSession')
                ByStatus   = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -StatusText 'Running')
                Limited    = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText '3')
            }
        } $script:MalformedRoot
        $functionRows = @($state.ByFunction.Items)
        @($functionRows | Where-Object { $_.Status -eq 'Unreadable' }).Count | Should Be 2
        (@($functionRows | Where-Object { $_.Status -ne 'Unreadable' }).OperationId -join ',') | Should Be '33333333-3333-3333-3333-333333333301'
        $statusRows = @($state.ByStatus.Items)
        @($statusRows | Where-Object { $_.Status -eq 'Unreadable' }).Count | Should Be 2
        (@($statusRows | Where-Object { $_.Status -ne 'Unreadable' }).OperationId -join ',') | Should Be '33333333-3333-3333-3333-333333333304'
        @($state.Limited.Items).Count | Should Be 3
        $state.Limited.Truncated | Should Be $true
    }

    It 'shows operation detail with counts timing paths file availability and failed-target errors' {
        $detail = & $script:OpsModule {
            param($Root, $Id)
            Get-KNATGuiOperationDetail -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString())
        } $script:OneRoot $script:OneId
        $detail.PSObject.TypeNames[0] | Should Be 'KNAT.GuiOperationDetail'
        $detail.Status | Should Be 'CompletedWithErrors'
        $detail.Function | Should Be 'Get-KNATComputerSummary'
        $detail.TargetCount | Should Be 2
        $detail.Duration | Should Be '00:01:35'
        $detail.ReportPath | Should Be 'C:\Reports\one.json'
        $detail.ProgressAvailable | Should Be $true
        $detail.ProgressHistoryAvailable | Should Be $true
        $detail.ResultsAvailable | Should Be $true
        $detail.CancellationRequested | Should Be $false
        @($detail.FailedTargets).Count | Should Be 1
        @($detail.FailedTargets)[0].Target | Should Be 'PC05'
        @($detail.FailedTargets)[0].ErrorCategory | Should Be 'Authorization'
        @($detail.FailedTargets)[0].ErrorSummary | Should Be 'Access is denied on PC05.'
        $detail.FailedTargetSampleCount | Should Be 1
        $detail.FailedTargetTotal | Should Be 1
        $detail.FailedTargetSummary | Should BeExactly 'PC05 Failed (Authorization/E_ACCESS): Access is denied on PC05.'
        @($detail.Warnings).Count | Should Be 0
        ($null -eq $detail.ResultReadError) | Should Be $true
        $rows = @(& $script:OpsModule { param($InputObject) ConvertTo-KNATGuiResultCollection -InputObject @($InputObject) } $detail)
        $rows.Count | Should Be 1
        [string]$rows[0].FailedTargetSummary | Should Match 'PC05'
    }

    It 'samples only the latest real failures within a bounded scan and reports truncation and cancellation' {
        $state = & $script:OpsModule {
            param($Root, $SampleId, $CancelId)
            $sampleRequest = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $SampleId.ToString()
            [pscustomobject]@{
                Sample  = Get-KNATGuiOperationDetail -Request $sampleRequest
                Scanned = Get-KNATGuiOperationDetail -Request $sampleRequest -FailedTargetScanLimit 5
                Cancel  = Get-KNATGuiOperationDetail -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $CancelId.ToString())
                Exact   = Get-KNATGuiOperationDetail -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $CancelId.ToString()) -FailedTargetScanLimit 13
                Short   = Get-KNATGuiOperationDetail -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $CancelId.ToString()) -FailedTargetScanLimit 12
            }
        } $script:SampledRoot $script:SampleId $script:CancelId

        $sample = $state.Sample
        $sample.CancellationRequested | Should Be $true
        $sample.FailedTargetTotal | Should Be 13
        @($sample.FailedTargets).Count | Should Be 10
        (@($sample.FailedTargets).Target -join ',') | Should Be 'F04,F05,F06,F07,F08,F09,F10,F11,F12,T13'
        @($sample.FailedTargets | Where-Object { $_.Status -in @('Cancelled', 'SkippedInvalidTarget', 'Declined') }).Count | Should Be 0
        $sample.FailedTargetSummary | Should Not Match 'S13|D13|C14'
        @($sample.FailedTargets)[9].ErrorCategory | Should Be 'Timeout'
        ($sample.Warnings -join ' ') | Should Match 'Showing the latest 10 failed or timed-out target\(s\) of 13'
        $sample.FailedTargetSummary | Should Match 'T13 TimedOut \(Timeout/E_TIMEOUT\): The target did not answer in time\.'

        # Every scanned row is Cancelled, so no failure is in the window: say so.
        @($state.Scanned.FailedTargets).Count | Should Be 0
        ($state.Scanned.Warnings -join ' ') | Should Match 'Only the latest 5 unsuccessful target results were scanned'
        ($state.Scanned.Warnings -join ' ') | Should Match 'reports 13 failed or timed-out target\(s\), but none of the latest 5 unsuccessful target results has an error'
        ($state.Scanned.Warnings -join ' ') | Should Not Match 'has no matching error rows'

        # Exactly as many unsuccessful rows as the scan limit is not a truncation.
        @($state.Exact.FailedTargets).Count | Should Be 1
        ($state.Exact.Warnings -join ' ') | Should Not Match 'Only the latest'
        @($state.Short.FailedTargets).Count | Should Be 0
        ($state.Short.Warnings -join ' ') | Should Match 'Only the latest 12 unsuccessful target results were scanned'

        # A failure written before many cancelled rows stays visible.
        @($state.Cancel.FailedTargets).Count | Should Be 1
        @($state.Cancel.FailedTargets)[0].Target | Should Be 'PC00'
        @($state.Cancel.FailedTargets)[0].ErrorSummary | Should Be 'Access is denied on PC00.'
        @($state.Cancel.Warnings).Count | Should Be 0
        $state.Cancel.CancellationRequested | Should Be $false
    }

    It 'warns when the record reports failures that the stored results do not show' {
        $detail = & $script:OpsModule {
            param($Root, $Id)
            Get-KNATGuiOperationDetail -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString())
        } $script:ManyRoot $script:ManyIds[1]
        $detail.Status | Should Be 'Failed'
        $detail.ResultsAvailable | Should Be $false
        @($detail.FailedTargets).Count | Should Be 0
        ($detail.Warnings -join ' ') | Should Match 'reports 1 failed or timed-out target\(s\), but results.jsonl was not found'
    }

    It 'reads a stored error that is missing fields without failing under strict mode' {
        $state = & $script:OpsModule {
            param($Root, $Id)
            Set-StrictMode -Version Latest
            $request = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString()
            [pscustomobject]@{
                Detail  = Get-KNATGuiOperationDetail -Request $request
                Results = Get-KNATGuiOperationResult -Request $request
                Empty   = ConvertTo-KNATGuiTargetError -TargetResult ([pscustomobject]@{ Target = 'NoErrorProperty' })
            }
        } $script:SampledRoot $script:PartialId
        ($null -eq $state.Detail.ResultReadError) | Should Be $true
        @($state.Detail.FailedTargets).Count | Should Be 1
        @($state.Detail.FailedTargets)[0].ErrorCategory | Should Be 'Authorization'
        ($null -eq @($state.Detail.FailedTargets)[0].ErrorCode) | Should Be $true
        @($state.Detail.FailedTargets)[0].ErrorSummary | Should Be 'Partial error record.'
        @($state.Results.Items).Count | Should Be 1
        @($state.Results.Items)[0].ErrorSummary | Should Be 'Partial error record.'
        ($null -eq @($state.Results.Items)[0].ErrorCode) | Should Be $true
        $state.Empty.HasError | Should Be $false
    }

    It 'reports missing operations and missing drill-down files clearly' {
        $state = & $script:OpsModule {
            param($Root, $BareId)
            $missingMessage = ''
            try {
                $null = Get-KNATGuiOperationDetail -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText '99999999-9999-9999-9999-999999999999')
            }
            catch { $missingMessage = $_.Exception.Message }
            $request = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $BareId.ToString()
            [pscustomobject]@{
                MissingMessage = $missingMessage
                Detail   = Get-KNATGuiOperationDetail -Request $request
                Current  = Get-KNATGuiOperationProgress -Request $request
                History  = Get-KNATGuiOperationProgress -Request $request -History
                Results  = Get-KNATGuiOperationResult -Request $request
            }
        } $script:MalformedRoot $script:BareId
        $state.MissingMessage | Should Match 'No operation record was found'
        $state.Detail.ProgressAvailable | Should Be $false
        $state.Detail.ResultsAvailable | Should Be $false
        @($state.Detail.FailedTargets).Count | Should Be 0
        @($state.Current.Items).Count | Should Be 0
        ($state.Current.Warnings -join ' ') | Should Match 'progress.json'
        @($state.History.Items).Count | Should Be 0
        ($state.History.Warnings -join ' ') | Should Match 'progress.jsonl'
        @($state.Results.Items).Count | Should Be 0
        ($state.Results.Warnings -join ' ') | Should Match 'results.jsonl'
    }

    It 'reads current progress and tails progress history in order' {
        $state = & $script:OpsModule {
            param($Root, $Id)
            [pscustomobject]@{
                Current = Get-KNATGuiOperationProgress -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString())
                Tail2   = Get-KNATGuiOperationProgress -History -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString() -TailText '2')
                All     = Get-KNATGuiOperationProgress -History -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString() -TailText '5')
            }
        } $script:OneRoot $script:OneId
        @($state.Current.Items).Count | Should Be 1
        @($state.Current.Items)[0].Message | Should Be 'Step 5'
        $state.Current.History | Should Be $false
        (@($state.Tail2.Items).Message -join ',') | Should Be 'Step 4,Step 5'
        $state.Tail2.Truncated | Should Be $true
        @($state.All.Items).Count | Should Be 5
        $state.All.Truncated | Should Be $false
    }

    It 'tails target results as one row per target without expanding collected data' {
        $state = & $script:OpsModule {
            param($Root, $Id)
            [pscustomobject]@{
                Tail3 = Get-KNATGuiOperationResult -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString() -TailText '3')
                All   = Get-KNATGuiOperationResult -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString())
            }
        } $script:OneRoot $script:OneId
        $rows = @($state.Tail3.Items)
        $rows.Count | Should Be 3
        $state.Tail3.Truncated | Should Be $true
        ($rows.Target -join ',') | Should Be 'PC03,PC04,PC05'
        $rows[0].PSObject.TypeNames[0] | Should Be 'KNAT.GuiOperationResultRow'
        ($null -eq $rows[0].PSObject.Properties['Data']) | Should Be $true
        @($rows[0].ResultData.Items).Count | Should Be 3
        $rows[2].Succeeded | Should Be $false
        $rows[2].ErrorSummary | Should Be 'Access is denied on PC05.'
        @($state.All.Items).Count | Should Be 5
        $state.All.Truncated | Should Be $false
    }

    It 'skips damaged progress and result lines with a GUI warning instead of a read error' {
        $state = & $script:OpsModule {
            param($Root, $Id)
            $request = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString()
            $output = @(& {
                Get-KNATGuiOperationResult -Request $request
                Get-KNATGuiOperationProgress -Request $request -History
                Get-KNATGuiOperationDetail -Request $request
            } 3>&1)
            [pscustomobject]@{
                HostWarnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
                Results      = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] -and $_.PSObject.TypeNames[0] -eq 'KNAT.GuiOperationResult' })[0]
                History      = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] -and $_.PSObject.TypeNames[0] -eq 'KNAT.GuiOperationProgress' })[0]
                Detail       = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] -and $_.PSObject.TypeNames[0] -eq 'KNAT.GuiOperationDetail' })[0]
            }
        } $script:MalformedRoot $script:BadLinesId
        @($state.HostWarnings).Count | Should Be 0
        @($state.Results.Items).Count | Should Be 0
        ($state.Results.Warnings -join ' ') | Should Match 'Skipped 1 damaged target-result record\(s\) .* first at line 1\.'
        ($state.Results.Warnings -join ' ') | Should Not Match 'broken'
        @($state.History.Items).Count | Should Be 0
        ($state.History.Warnings -join ' ') | Should Match 'Skipped 1 damaged progress record\(s\) .* first at line 1\.'
        $state.Detail.Status | Should Be 'CompletedWithErrors'
        ($null -eq $state.Detail.ResultReadError) | Should Be $true
        ($state.Detail.Warnings -join ' ') | Should Match 'Skipped 1 damaged target-result record\(s\)'
        ($state.Detail.Warnings -join ' ') | Should Not Match 'could not be read'
    }

    It 'shows a skipped incomplete final line as a GUI warning instead of a host warning' {
        $root = Join-Path $script:FixtureRoot 'Incomplete'
        Copy-Item -LiteralPath $script:OneRoot -Destination $root -Recurse
        $folder = Join-Path $root $script:OneId.ToString('D')
        $encoding = New-Object Text.UTF8Encoding($false)
        [IO.File]::AppendAllText((Join-Path $folder 'results.jsonl'), '{"Target":"PC99","Succeeded":fa', $encoding)
        [IO.File]::AppendAllText((Join-Path $folder 'progress.jsonl'), '{"Message":"Step 6', $encoding)
        $state = & $script:OpsModule {
            param($Root, $Id)
            $request = ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString()
            $output = @(& {
                Get-KNATGuiOperationResult -Request $request
                Get-KNATGuiOperationProgress -Request $request -History
                Get-KNATGuiOperationDetail -Request $request
            } 3>&1)
            [pscustomobject]@{
                HostWarnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
                Results      = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] -and $_.PSObject.TypeNames[0] -eq 'KNAT.GuiOperationResult' })[0]
                History      = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] -and $_.PSObject.TypeNames[0] -eq 'KNAT.GuiOperationProgress' })[0]
                Detail       = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] -and $_.PSObject.TypeNames[0] -eq 'KNAT.GuiOperationDetail' })[0]
            }
        } $root $script:OneId
        @($state.HostWarnings).Count | Should Be 0
        @($state.Results.Items).Count | Should Be 5
        ($state.Results.Warnings -join ' ') | Should Match 'incomplete final target-result record at line 6'
        @($state.History.Items).Count | Should Be 5
        ($state.History.Warnings -join ' ') | Should Match 'incomplete final progress record at line 6'
        ($null -eq $state.Detail.ResultReadError) | Should Be $true
        @($state.Detail.FailedTargets).Count | Should Be 1
        ($state.Detail.Warnings -join ' ') | Should Match 'incomplete final target-result record at line 6'
        $notice = & $script:OpsModule { param($Wrapper) Get-KNATGuiResultNotice -InputObject @($Wrapper) } $state.Results
        $notice | Should Match 'incomplete final target-result record'
    }

    # Pester 3.4 keeps a mock for the rest of its Describe or Context, so the reader mock
    # lives in its own Context.
    Context 'operation-history fallback ordering' {
        It 'orders readable records newest first by their UTC start time when falling back' {
            $root = Join-Path $script:FixtureRoot 'UtcOrder'
            $ids = @('55555555-5555-5555-5555-555555555501', '55555555-5555-5555-5555-555555555502', '55555555-5555-5555-5555-555555555503')
            foreach ($id in $ids) {
                $folder = Join-Path $root $id
                $null = New-Item -Path $folder -ItemType Directory -Force
                [IO.File]::WriteAllText((Join-Path $folder 'operation.json'), '{}')
            }
            # The first start time reads later on the clock, but the second is later in UTC (the
            # hour repeated when daylight saving time ends). The third has no start time.
            Mock -ModuleName KNAT Get-KNATOperation {
                if ($null -eq $OperationId -or [guid]$OperationId -eq [guid]::Empty) { throw 'Synthetic bulk read failure.' }
                $startText = switch ([guid]$OperationId) {
                    ([guid]'55555555-5555-5555-5555-555555555501') { '2026-11-01T01:30:00.0000000-04:00' }
                    ([guid]'55555555-5555-5555-5555-555555555502') { '2026-11-01T01:10:00.0000000-05:00' }
                    default { $null }
                }
                [pscustomobject]@{
                    OperationId = ([guid]$OperationId).ToString('D'); Function = 'Get-KNATService'; Category = 'Inventory'
                    Status = 'Completed'; ReadOnly = $true; StartTime = $startText; EndTime = $null; TargetCount = 1
                    CompletedCount = 1; SucceededCount = 1; FailedCount = 0; SkippedCount = 0; CancelledCount = 0
                    TimedOutCount = 0; Operator = 'Tester'; SourceComputer = 'PC00'; PowerShellVersion = '5.1'; PowerShellEdition = 'Desktop'
                }
            }
            $list = & $script:OpsModule {
                param($Root)
                Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root)
            } $root
            (@($list.Items).OperationId -join ',') | Should Be '55555555-5555-5555-5555-555555555502,55555555-5555-5555-5555-555555555501,55555555-5555-5555-5555-555555555503'
            @($list.Items | Where-Object { $_.Status -eq 'Unreadable' }).Count | Should Be 0
        }
    }

    It 'feeds the shared result views notices and local export without new export code' {
        $exportJson = Join-Path $script:FixtureRoot 'operations.json'
        $exportCsv = Join-Path $script:FixtureRoot 'operations.csv'
        $state = & $script:OpsModule {
            param($Root, $Id, $JsonPath, $CsvPath)
            $list = Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText '1')
            $results = Get-KNATGuiOperationResult -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -OperationIdText $Id.ToString())
            $listRows = @(ConvertTo-KNATGuiResultCollection -InputObject @($list))
            $resultRows = @(ConvertTo-KNATGuiResultCollection -InputObject @($results))
            $networkRejected = $false
            try { $null = Export-KNATGuiResult -InputObject $resultRows -Path ([string][char]92 + [char]92 + 'server\share\ops.json') -Format Json }
            catch { $networkRejected = ($_.Exception.Message -match 'local file-system path') }
            [pscustomobject]@{
                ListRows        = $listRows
                ResultRows      = $resultRows
                ListNotice      = Get-KNATGuiResultNotice -InputObject @($list)
                JsonArtifact    = Export-KNATGuiResult -InputObject $resultRows -Path $JsonPath -Format Json
                CsvArtifact     = Export-KNATGuiResult -InputObject $listRows -Path $CsvPath -Format Csv
                NetworkRejected = $networkRejected
            }
        } $script:OneRoot $script:OneId $exportJson $exportCsv
        @($state.ListRows).Count | Should Be 1
        @($state.ListRows)[0].PSObject.TypeNames[0] | Should Be 'KNAT.GuiOperationRow'
        @($state.ResultRows).Count | Should Be 5
        @($state.ResultRows)[0].PSObject.TypeNames[0] | Should Be 'KNAT.GuiOperationResultRow'
        ([string]$state.ListNotice).Length -gt 0 | Should Be $false
        $state.JsonArtifact.RecordCount | Should Be 5
        $state.CsvArtifact.RecordCount | Should Be 1
        (Test-Path -LiteralPath $exportCsv -PathType Leaf) | Should Be $true
        $state.NetworkRejected | Should Be $true
        $truncatedNotice = & $script:OpsModule {
            param($Root)
            Get-KNATGuiResultNotice -InputObject @(Get-KNATGuiOperationList -Request (ConvertFrom-KNATGuiOperationRequest -OperationRootText $Root -TailText '1'))
        } $script:ManyRoot
        $truncatedNotice | Should Match 'truncated'
    }
}
