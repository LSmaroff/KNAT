#Requires -Version 5.1
# The storage map (0.24.0): Get-KNATStorageMap, the ScanStorage operation, the block layout and
# the map window.
#
# SAFETY: the scan only lists folders. One test runs the real ScanStorage operation on this
# computer's system drive for two seconds (read-only, no file is opened); every other test uses
# made-up folders. No test opens a window on screen, starts File Explorer or opens a session.

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$moduleRoot = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT'

function Get-KNATStorageTestError {
    param ([Parameter(Mandatory)][scriptblock]$ScriptBlock)
    try { $null = & $ScriptBlock } catch { return $_ }
    return $null
}

# Five folders and two files on a made-up 100 GB drive with 40 GB used.
function New-KNATStorageTestText {
    $gb = [long]1073741824
    $lines = @(
        ("D`t0`t-1`t{0}`t5000`tC:\" -f (36 * $gb)),
        ("D`t1`t0`t{0}`t3000`tUsers" -f (20 * $gb)),
        ("D`t2`t1`t{0}`t2500`talex.example" -f (18 * $gb)),
        ("D`t3`t2`t{0}`t900`tDownloads" -f (12 * $gb)),
        ("D`t4`t0`t{0}`t1500`tWindows" -f (10 * $gb)),
        ("D`t5`t0`t{0}`t400`tProgram_Files" -f (4 * $gb)),
        ("F`t3`t{0}`tinstaller.iso" -f (8 * $gb)),
        ("F`t0`t{0}`tpagefile.sys" -f (1 * $gb)),
        'D broken line',
        "D`t9`t77`t5`t1`torphan",
        "F`t77`t5`torphan.bin",
        ''
    )
    return ($lines -join "`n")
}

Describe 'KNAT storage map: scan results' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Mock -ModuleName KNAT Invoke-Command { throw 'Invoke-Command tripwire.' }
    Mock -ModuleName KNAT New-PSSession { throw 'New-PSSession tripwire.' }
    Mock -ModuleName KNAT Start-Process { throw 'Start-Process tripwire.' }

    Context 'Reading the scan text' {
        It 'turns the lines into folder and file records with full paths' {
            $text = New-KNATStorageTestText
            $nodes = & (Get-Module -Name KNAT) { param($t) ConvertFrom-KNATStorageScanText -Text $t } $text
            $nodes.Count | Should Be 8
            (@($nodes | Where-Object { $_.Kind -eq 'Folder' }).Count) | Should Be 6
            $nodes[0].Path | Should BeExactly 'C:\'
            $nodes[0].ParentId | Should Be -1
            ($nodes | Where-Object { $_.Id -eq 3 }).Path | Should BeExactly 'C:\Users\alex.example\Downloads'
            $iso = $nodes | Where-Object { $_.Name -eq 'installer.iso' }
            $iso.Kind | Should BeExactly 'File'
            $iso.ParentId | Should Be 3
            $iso.Path | Should BeExactly 'C:\Users\alex.example\Downloads\installer.iso'
            $iso.SizeBytes | Should Be (8 * 1073741824)
            # File ids follow the largest folder id, so no id is used twice.
            (@($nodes | Group-Object Id | Where-Object { $_.Count -gt 1 }).Count) | Should Be 0
            ($nodes | Where-Object { $_.Name -eq 'pagefile.sys' }).Path | Should BeExactly 'C:\pagefile.sys'
            $nodes[0].PSObject.TypeNames[0] | Should BeExactly 'KNAT.StorageMapNode'
        }

        It 'leaves out lines that do not fit and items whose folder is missing' {
            $nodes = & (Get-Module -Name KNAT) { param($t) ConvertFrom-KNATStorageScanText -Text $t } (New-KNATStorageTestText)
            (@($nodes | Where-Object { $_.Name -like 'orphan*' }).Count) | Should Be 0
            (& (Get-Module -Name KNAT) { ConvertFrom-KNATStorageScanText -Text '' }).Count | Should Be 0
            (& (Get-Module -Name KNAT) { ConvertFrom-KNATStorageScanText -Text $null }).Count | Should Be 0
        }
    }

    Context 'Get-KNATStorageMap' {
        Mock -ModuleName KNAT Resolve-KNATRemoteOperationTarget {
            [pscustomobject]@{ ComputerName = 'KNAT-TEST-01'; IsLocal = $false; Target = $null }
        }
        Mock -ModuleName KNAT Invoke-KNATRemoteSessionOperation {
            $script:KNATStorageTestCall = [pscustomobject]@{ ComputerName = $ComputerName; IsLocal = $IsLocal; Operation = $Operation; Arguments = $Arguments; TimeoutSeconds = $TimeoutSeconds }
            $gb = [long]1073741824
            $outcome = [pscustomobject]@{
                ExitCode   = 0
                Output     = $script:KNATStorageTestText
                StagedPath = $null
                Details    = [pscustomobject]@{
                    Drive = 'C:'; VolumeLabel = 'OSDisk'; FileSystem = 'NTFS'; TotalBytes = (100 * $gb); FreeBytes = (60 * $gb)
                    MeasuredBytes = (36 * $gb); FileCount = [long]5000; FolderCount = [long]5; UnreadableFolderCount = [long]2
                    UnreadableFolders = "C:\System Volume Information\`nC:\Recovery\"; CloudOnlyBytes = (3 * $gb); CloudOnlyFileCount = [long]12
                    SkippedLinkCount = [long]4; Truncated = [bool]$script:KNATStorageTestTruncated; Method = 'Native'; DurationSeconds = 12.5
                }
            }
            # The real result crosses a remoting session, which turns it into a property bag;
            # the same round trip is made here.
            [System.Management.Automation.PSSerializer]::Deserialize([System.Management.Automation.PSSerializer]::Serialize($outcome, 3))
        }

        It 'returns the drive totals, the tree and a plain summary, and logs totals only' {
            & (Get-Module -Name KNAT) { param($t) $script:KNATStorageTestText = $t; $script:KNATStorageTestTruncated = $false } (New-KNATStorageTestText)
            $log = Join-Path $TestDrive 'storage.jsonl'
            $map = Get-KNATStorageMap -ComputerName 'knat-test-01' -Drive 'c:' -LogPath $log
            $call = & (Get-Module -Name KNAT) { $script:KNATStorageTestCall }
            $call.Operation | Should BeExactly 'ScanStorage'
            $call.ComputerName | Should BeExactly 'KNAT-TEST-01'
            $call.Arguments['Drive'] | Should BeExactly 'C'
            $call.Arguments['MaximumNodes'] | Should Be 10000
            # The scan stops itself before the session's own time limit.
            $call.Arguments['MaximumSeconds'] | Should Be 870
            $call.TimeoutSeconds | Should Be 900

            $map.PSObject.TypeNames[0] | Should BeExactly 'KNAT.StorageMap'
            $map.ComputerName | Should BeExactly 'KNAT-TEST-01'
            $map.Drive | Should BeExactly 'C:'
            $map.FileSystem | Should BeExactly 'NTFS'
            $map.UsedBytes | Should Be (40 * 1073741824)
            $map.MeasuredBytes | Should Be (36 * 1073741824)
            $map.NotMeasuredBytes | Should Be (4 * 1073741824)
            $map.FileCount | Should Be 5000
            $map.UnreadableFolderCount | Should Be 2
            ($map.UnreadableFolders -join ';') | Should BeExactly 'C:\System Volume Information;C:\Recovery'
            $map.CloudOnlyBytes | Should Be (3 * 1073741824)
            $map.Truncated | Should Be $false
            $map.Method | Should BeExactly 'Native'
            $map.DurationSeconds | Should Be 12.5
            $map.NodeCount | Should Be 8
            $map.Nodes.Count | Should Be 8
            $map.Message | Should BeExactly 'Drive C: on KNAT-TEST-01 has 60 GB free of 100 GB (40 GB used). Measured 36 GB in 5,000 files. 2 folders could not be read.'

            $logText = [IO.File]::ReadAllText($log)
            $logText | Should Match 'Get-KNATStorageMap'
            $logText | Should Match 'KNAT-TEST-01'
            # Folder and file names stay out of the log.
            $logText | Should Not Match 'alex\.example|Downloads|installer\.iso'
        }

        It 'says when the scan ran out of time' {
            & (Get-Module -Name KNAT) { param($t) $script:KNATStorageTestText = $t; $script:KNATStorageTestTruncated = $true } (New-KNATStorageTestText)
            $map = Get-KNATStorageMap -ComputerName 'KNAT-TEST-01' -TimeoutSeconds 60 -LogPath (Join-Path $TestDrive 'storage2.jsonl')
            $map.Truncated | Should Be $true
            $map.Message | Should Match 'ran out of time, so the map is not complete'
            (& (Get-Module -Name KNAT) { $script:KNATStorageTestCall }).Arguments['MaximumSeconds'] | Should Be 30
        }

        It 'accepts a drive letter only' {
            foreach ($bad in @('CD', '\\server\share', 'C:\Users', '1')) {
                $failure = Get-KNATStorageTestError { Get-KNATStorageMap -ComputerName 'KNAT-TEST-01' -Drive $bad }
                $failure | Should Not BeNullOrEmpty
                [string]$failure.FullyQualifiedErrorId | Should Match '^ParameterArgumentValidationError'
            }
        }

        It 'is exported with help' {
            (Get-Command -Name Get-KNATStorageMap -Module KNAT).CommandType | Should Be 'Function'
            $help = Get-Help -Name Get-KNATStorageMap
            [string]$help.Synopsis | Should Match 'space on a drive'
            @($help.examples.example).Count | Should Be 1
        }
    }

    Context 'The scan itself' {
        It 'only lists folders: nothing in the operation writes, deletes, opens or starts anything' {
            $seam = [IO.File]::ReadAllText((Join-Path $moduleRoot 'Private\Endpoint\Invoke-KNATRemoteSessionOperation.ps1'))
            $start = $seam.IndexOf('        ScanStorage          = {')
            $start | Should BeGreaterThan 0
            $end = $seam.IndexOf('    $block = $operationBlocks[$Operation]')
            $end | Should BeGreaterThan $start
            $scan = $seam.Substring($start, $end - $start)
            $scan | Should Not Match '(?i)Remove-Item|Set-Content|Add-Content|Out-File|New-Item|Copy-Item|Move-Item|Start-Process|Invoke-Expression|\[scriptblock\]::Create'
            $scan | Should Not Match '(?i)OpenRead|ReadAllText|ReadAllBytes|File\]::Open|CreateFile|DeleteFile|WriteAll|FileStream'
            # The three Windows calls it makes list a folder and close the listing.
            $imports = @([regex]::Matches($scan, 'private static extern \w+ (\w+)\(') | ForEach-Object { $_.Groups[1].Value }) | Sort-Object
            ($imports -join ',') | Should BeExactly 'FindClose,FindFirstFileExW,FindNextFileW'
            # Junctions and folder links are skipped; cloud-only files count as zero.
            $scan | Should Match '0x20000000'
            $scan | Should Match '0x00401000'
        }

        It 'measures the real system drive for two seconds and returns the expected shape' {
            $letter = ([string]$env:SystemDrive).Substring(0, 1).ToUpperInvariant()
            $outcome = & (Get-Module -Name KNAT) {
                param($l)
                Invoke-KNATRemoteSessionOperation -ComputerName $env:COMPUTERNAME -IsLocal $true -Operation ScanStorage -Arguments @{ Drive = $l; MaximumNodes = 200; MaximumSeconds = 2 }
            } $letter
            $outcome.ExitCode | Should Be 0
            $outcome.Details.Drive | Should BeExactly ($letter + ':')
            (@('Native', 'PowerShell') -contains [string]$outcome.Details.Method) | Should Be $true
            [long]$outcome.Details.TotalBytes | Should BeGreaterThan 0
            [long]$outcome.Details.FileCount | Should BeGreaterThan 0
            [double]$outcome.Details.DurationSeconds | Should BeLessThan 30
            $lines = @(([string]$outcome.Output).Split("`n") | Where-Object { $_ })
            $lines[0] | Should Match ('^D\t0\t-1\t\d+\t\d+\t' + $letter + ':\\$')
            # At most the number asked for, give or take items of exactly the same size.
            $lines.Count | Should BeLessThan 400
            $nodes = & (Get-Module -Name KNAT) { param($t) ConvertFrom-KNATStorageScanText -Text $t } ([string]$outcome.Output)
            $nodes.Count | Should Be $lines.Count
            # A folder is never larger than the folder it is in.
            $byId = @{}
            foreach ($node in $nodes) { $byId[$node.Id] = $node }
            $tooLarge = @($nodes | Where-Object { $_.ParentId -ge 0 -and $_.SizeBytes -gt $byId[$_.ParentId].SizeBytes })
            $tooLarge.Count | Should Be 0
        }

        It 'refuses a drive that is not there' {
            $free = @('Z', 'Y', 'X', 'W', 'Q') | Where-Object { -not (Test-Path -LiteralPath ($_ + ':\')) } | Select-Object -First 1
            if ($null -ne $free) {
                $failure = Get-KNATStorageTestError {
                    & (Get-Module -Name KNAT) { param($l) Invoke-KNATRemoteSessionOperation -ComputerName $env:COMPUTERNAME -IsLocal $true -Operation ScanStorage -Arguments @{ Drive = $l; MaximumNodes = 200; MaximumSeconds = 2 } } $free
                }
                [string]$failure.Exception.Message | Should Match 'was not found or is not ready'
            }
        }
    }
}

Describe 'KNAT storage map: blocks and window' {
    BeforeAll {
        Import-Module -Name $moduleManifest -Force
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    }
    AfterAll {
        Remove-Module -Name KNAT -Force -ErrorAction SilentlyContinue
    }

    Mock -ModuleName KNAT Start-Process { throw 'Start-Process tripwire.' }

    Context 'Block layout' {
        It 'gives every size a block of matching area that stays inside the rectangle' {
            $sizes = [double[]]@(600, 250, 100, 30, 15, 5)
            $layout = & (Get-Module -Name KNAT) { param($s) Get-KNATGuiTreemapLayout -Size $s -X 10 -Y 20 -Width 400 -Height 250 } $sizes
            $layout.Length | Should Be 24
            $total = 0.0
            for ($i = 0; $i -lt $sizes.Length; $i++) {
                $x = $layout[$i * 4]; $y = $layout[$i * 4 + 1]; $w = $layout[$i * 4 + 2]; $h = $layout[$i * 4 + 3]
                ($x -ge 9.999 -and $y -ge 19.999 -and ($x + $w) -le 410.001 -and ($y + $h) -le 270.001) | Should Be $true
                [math]::Round($w * $h, 3) | Should Be ([math]::Round($sizes[$i] * 100, 3))
                $total += $w * $h
            }
            [math]::Round($total, 3) | Should Be 100000
            # No two blocks overlap.
            $overlaps = 0
            for ($i = 0; $i -lt $sizes.Length; $i++) {
                for ($j = $i + 1; $j -lt $sizes.Length; $j++) {
                    $ox = [math]::Min($layout[$i * 4] + $layout[$i * 4 + 2], $layout[$j * 4] + $layout[$j * 4 + 2]) - [math]::Max($layout[$i * 4], $layout[$j * 4])
                    $oy = [math]::Min($layout[$i * 4 + 1] + $layout[$i * 4 + 3], $layout[$j * 4 + 1] + $layout[$j * 4 + 3]) - [math]::Max($layout[$i * 4 + 1], $layout[$j * 4 + 1])
                    if ($ox -gt 0.001 -and $oy -gt 0.001) { $overlaps++ }
                }
            }
            $overlaps | Should Be 0
            # Blocks of equal size in a square come out square.
            $four = & (Get-Module -Name KNAT) { Get-KNATGuiTreemapLayout -Size ([double[]]@(1, 1, 1, 1)) -Width 200 -Height 200 }
            [math]::Round($four[2], 3) | Should Be 100
            [math]::Round($four[3], 3) | Should Be 100
        }

        It 'returns empty blocks for nothing to draw' {
            (& (Get-Module -Name KNAT) { Get-KNATGuiTreemapLayout -Size ([double[]]@()) -Width 100 -Height 100 }).Length | Should Be 0
            $zero = & (Get-Module -Name KNAT) { Get-KNATGuiTreemapLayout -Size ([double[]]@(0, 0)) -Width 100 -Height 100 }
            ($zero -join ',') | Should BeExactly '0,0,0,0,0,0,0,0'
            $mixed = & (Get-Module -Name KNAT) { Get-KNATGuiTreemapLayout -Size ([double[]]@(10, 0)) -Width 100 -Height 50 }
            [math]::Round($mixed[2] * $mixed[3], 3) | Should Be 5000
            [math]::Round($mixed[6] * $mixed[7], 3) | Should Be 0
        }
    }

    Context 'Blocks of a drive' {
        BeforeAll {
            $script:StorageNodes = & (Get-Module -Name KNAT) { param($t) ConvertFrom-KNATStorageScanText -Text $t } (New-KNATStorageTestText)
            $script:StorageIndex = & (Get-Module -Name KNAT) { param($n) Get-KNATGuiStorageMapIndex -Node $n } $script:StorageNodes
        }

        It 'lists each folder contents largest first' {
            $script:StorageIndex.Nodes.Count | Should Be 8
            (@($script:StorageIndex.Children[0] | ForEach-Object { $_.Name }) -join ',') | Should BeExactly 'Users,Windows,Program_Files,pagefile.sys'
            $script:StorageIndex.Children.ContainsKey(4) | Should Be $false
        }

        It 'draws folders with their contents inside, a block for the rest, and colours by top folder' {
            $scene = & (Get-Module -Name KNAT) { param($i) Get-KNATGuiStorageMapScene -Index $i -Width 1000 -Height 600 } $script:StorageIndex
            $top = @($scene | Where-Object { $_.Depth -eq 0 })
            (@($top | ForEach-Object { $_.Name }) -join ',') | Should BeExactly 'Users,Windows,Program_Files,pagefile.sys,Smaller files and folders'
            # 36 GB in the drive, 35 GB listed: 1 GB is the rest.
            ($top | Where-Object { $_.Kind -eq 'Other' }).SizeBytes | Should Be 1073741824
            (@($top | ForEach-Object { $_.Slot }) -join ',') | Should BeExactly '0,1,2,3,-1'
            $users = $top | Where-Object { $_.Name -eq 'Users' }
            $users.Container | Should Be $true
            ($top | Where-Object { $_.Name -eq 'Windows' }).Container | Should Be $false
            # Everything inside Users keeps its colour and lies inside its block, under the title strip.
            $inside = @($scene | Where-Object { $_.Depth -ge 1 })
            $inside.Count | Should BeGreaterThan 3
            (@($inside | Where-Object { $_.Slot -ne 0 }).Count) | Should Be 0
            $outside = @($inside | Where-Object { $_.X -lt $users.X -or $_.Y -lt ($users.Y + 18) -or ($_.X + $_.Width) -gt ($users.X + $users.Width + 0.001) -or ($_.Y + $_.Height) -gt ($users.Y + $users.Height + 0.001) })
            $outside.Count | Should Be 0
            ($scene | Where-Object { $_.Name -eq 'installer.iso' }).Kind | Should BeExactly 'File'
            # A folder comes before its contents.
            $names = @($scene | ForEach-Object { $_.Name })
            ([array]::IndexOf($names, 'Users') -lt [array]::IndexOf($names, 'alex.example')) | Should Be $true
            ([array]::IndexOf($names, 'alex.example') -lt [array]::IndexOf($names, 'Downloads')) | Should Be $true
        }

        It 'shows one folder on its own and keeps small areas simple' {
            $scene = & (Get-Module -Name KNAT) { param($i) Get-KNATGuiStorageMapScene -Index $i -RootId 2 -Width 800 -Height 500 } $script:StorageIndex
            (@($scene | Where-Object { $_.Depth -eq 0 } | ForEach-Object { $_.Name }) -join ',') | Should BeExactly 'Downloads,Smaller files and folders'
            # Too small for a title strip: no contents are drawn inside any folder.
            $small = & (Get-Module -Name KNAT) { param($i) Get-KNATGuiStorageMapScene -Index $i -Width 90 -Height 60 } $script:StorageIndex
            (@($small | Where-Object { $_.Container }).Count) | Should Be 0
            (@($small | Where-Object { $_.Depth -gt 0 }).Count) | Should Be 0
            (& (Get-Module -Name KNAT) { param($i) Get-KNATGuiStorageMapScene -Index $i -RootId 999 -Width 800 -Height 500 } $script:StorageIndex).Count | Should Be 0
        }

        It 'finds the innermost block at a point and describes it' {
            $scene = & (Get-Module -Name KNAT) { param($i) Get-KNATGuiStorageMapScene -Index $i -Width 1000 -Height 600 } $script:StorageIndex
            $iso = $scene | Where-Object { $_.Name -eq 'installer.iso' }
            $position = & (Get-Module -Name KNAT) { param($s, $x, $y) Find-KNATGuiStorageMapItem -Scene $s -X $x -Y $y } $scene ($iso.X + $iso.Width / 2) ($iso.Y + $iso.Height / 2)
            $scene[$position].Name | Should BeExactly 'installer.iso'
            (& (Get-Module -Name KNAT) { param($s) Find-KNATGuiStorageMapItem -Scene $s -X 5000 -Y 5 } $scene) | Should Be -1
            (& (Get-Module -Name KNAT) { Find-KNATGuiStorageMapItem -Scene @() -X 5 -Y 5 }) | Should Be -1

            $describe = { param($item) & (Get-Module -Name KNAT) { param($i, $x) Get-KNATGuiStorageMapItemText -Item $i -Index $x -UsedBytes (40 * 1073741824) } $item $script:StorageIndex }
            $file = & $describe $iso
            $file.Text | Should BeExactly 'C:\Users\alex.example\Downloads\installer.iso   |   8 GB   |   20% of the used space   |   File'
            $file.Path | Should BeExactly 'C:\Users\alex.example\Downloads'
            $folder = & $describe ($scene | Where-Object { $_.Name -eq 'Windows' })
            $folder.Text | Should BeExactly 'C:\Windows   |   10 GB   |   25% of the used space   |   1,500 files   |   Folder'
            $rest = & $describe ($scene | Where-Object { $_.Kind -eq 'Other' -and $_.Depth -eq 0 })
            $rest.Text | Should Match '^Smaller files and folders in C:\\   \|   1 GB   \|   2\.5% of the used space'
            $rest.Path | Should BeExactly 'C:\'
        }
    }

    Context 'Colours' {
        It 'has every slot and style, with text that stands out from its fill' {
            $palette = & (Get-Module -Name KNAT) { Get-KNATGuiStorageMapPalette -Surface ([System.Windows.Media.ColorConverter]::ConvertFromString('#111120')) }
            $palette.Count | Should Be 36
            $luminance = {
                param($c)
                $v = foreach ($x in @($c.R, $c.G, $c.B)) { $n = $x / 255.0; if ($n -le 0.03928) { $n / 12.92 } else { [math]::Pow(($n + 0.055) / 1.055, 2.4) } }
                0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2]
            }
            $weak = New-Object System.Collections.Generic.List[string]
            $notFrozen = 0
            foreach ($key in $palette.Keys) {
                $a = & $luminance $palette[$key].Fill.Color
                $b = & $luminance $palette[$key].Text.Color
                $ratio = ([math]::Max($a, $b) + 0.05) / ([math]::Min($a, $b) + 0.05)
                if ($ratio -lt 4.5) { $weak.Add(('{0}={1:N2}' -f $key, $ratio)) }
                if (-not $palette[$key].Fill.IsFrozen) { $notFrozen++ }
            }
            ($weak -join ',') | Should BeExactly ''
            $notFrozen | Should Be 0
            # The eight colours, in their fixed order.
            (@(0..7 | ForEach-Object { $palette[('{0}:File' -f $_)].Fill.Color.ToString() }) -join ',') | Should BeExactly '#FF338CED,#FFE76624,#FF00A888,#FFD28E05,#FFE24D8B,#FF0AAC23,#FF9887EF,#FFEB6263'
            ($null -ne $palette['0:Container'].Pen) | Should Be $true
            ($null -eq $palette['0:File'].Pen) | Should Be $true
        }

        It 'uses the Windows colours in a contrast theme' {
            $palette = & (Get-Module -Name KNAT) { Get-KNATGuiStorageMapPalette -Surface ([System.Windows.Media.Colors]::Black) -HighContrast }
            $palette.Count | Should Be 36
            $palette['3:File'].Fill.Color.ToString() | Should BeExactly ([System.Windows.SystemColors]::WindowColor.ToString())
            $palette['3:File'].Text.Color.ToString() | Should BeExactly ([System.Windows.SystemColors]::WindowTextColor.ToString())
            ($null -ne $palette['-1:Other'].Pen) | Should Be $true
        }
    }

    Context 'The map window (built, never shown)' {
        BeforeAll {
            $nodes = & (Get-Module -Name KNAT) { param($t) ConvertFrom-KNATStorageScanText -Text $t } (New-KNATStorageTestText)
            $script:StorageTestMap = [pscustomobject]@{
                ComputerName = 'KNAT-TEST-01'; Drive = 'C:'; UsedBytes = [long](40 * 1073741824); NotMeasuredBytes = [long](4 * 1073741824)
                CloudOnlyBytes = [long](3 * 1073741824); Truncated = $true; Nodes = $nodes
                Message = 'Drive C: on KNAT-TEST-01 has 60 GB free of 100 GB (40 GB used).'
            }
            $script:StorageMapXaml = Join-Path $moduleRoot 'UI\StorageMapWindow.xaml'
        }

        It 'shows the summary, draws the blocks and moves between folders' {
            $window = & (Get-Module -Name KNAT) { param($m, $x) Show-KNATGuiStorageMapWindow -Map $m -XamlPath $x -NoShow } $script:StorageTestMap $script:StorageMapXaml
            try {
                $window.IsVisible | Should Be $false
                $view = $window.Tag
                $window.Title | Should BeExactly 'Storage map - C: on KNAT-TEST-01'
                $view.Controls.MapSummaryText.Text | Should BeExactly 'Drive C: on KNAT-TEST-01 has 60 GB free of 100 GB (40 GB used).'
                $view.Controls.MapNoteText.Text | Should Match '3 GB of cloud files are not downloaded'
                $view.Controls.MapNoteText.Text | Should Match '4 GB of the used space is not on the map'
                $view.Controls.MapNoteText.Text | Should Match 'ran out of time'
                $view.IsLocal | Should Be $false

                & (Get-Module -Name KNAT) { param($w) Update-KNATGuiStorageMapView -Window $w -Width 1000 -Height 600 } $window
                $view.Scene.Length | Should BeGreaterThan 6
                ($null -ne $view.Controls.MapImage.Source) | Should Be $true
                [math]::Round($view.Controls.MapImage.Source.Width) | Should Be 1000
                [math]::Round($view.Controls.MapImage.Source.Height) | Should Be 600
                # At the drive: the trail is the drive alone, and there is nowhere to go up to.
                $view.Controls.MapBreadcrumbPanel.Children.Count | Should Be 1
                $view.Controls.MapBreadcrumbPanel.Children[0].Text | Should BeExactly 'C:\'
                $view.Controls.MapUpButton.IsEnabled | Should Be $false

                # Into C:\Users\alex.example: two buttons, two separators, the folder as text.
                & $view.ShowFolder $window 2
                $view.RootId | Should Be 2
                $crumbs = @($view.Controls.MapBreadcrumbPanel.Children)
                $crumbs.Count | Should Be 5
                (@($crumbs | Where-Object { $_ -is [System.Windows.Controls.Button] } | ForEach-Object { [string]$_.Content }) -join ',') | Should BeExactly 'C:\,Users'
                $crumbs[4].Text | Should BeExactly 'alex.example'
                [string]$crumbs[2].ToolTip | Should BeExactly 'Shows C:\Users on the map.'
                $crumbs[2].Tag | Should Be 1
                $view.Controls.MapUpButton.IsEnabled | Should Be $true
                (@($view.Scene | Where-Object { $_.Depth -eq 0 } | ForEach-Object { $_.Name }) -join ',') | Should BeExactly 'Downloads,Smaller files and folders'

                # Up one level, then a folder with nothing listed inside: it is not opened, and
                # the line under the map says why.
                & $view.ShowFolder $window 1
                $view.RootId | Should Be 1
                & $view.ShowFolder $window 4
                $view.RootId | Should Be 1
                $view.Controls.MapDetailText.Text | Should BeExactly 'Everything in C:\Windows is too small to show on its own.'
                # A block stands for its folder; a file for the folder it is in.
                & $view.ShowFolder $window 0
                $names = @($view.Scene | ForEach-Object { $_.Name })
                (& $view.FolderOf $view ([array]::IndexOf($names, 'installer.iso'))) | Should Be 3
                (& $view.FolderOf $view ([array]::IndexOf($names, 'Windows'))) | Should Be 4
                (& $view.FolderOf $view -1) | Should Be -1
            }
            finally { $window.Close() }
        }

        It 'keeps an underscore in a folder name out of the access keys' {
            $map = [pscustomobject]@{
                ComputerName = 'KNAT-TEST-01'; Drive = 'C:'; UsedBytes = [long]1000; NotMeasuredBytes = [long]0; CloudOnlyBytes = [long]0; Truncated = $false
                Message = 'Drive C:'
                Nodes = @(
                    [pscustomobject]@{ Id = 0; ParentId = -1; Kind = 'Folder'; Name = 'C:\'; Path = 'C:\'; SizeBytes = [long]900; FileCount = [long]9 },
                    [pscustomobject]@{ Id = 1; ParentId = 0; Kind = 'Folder'; Name = 'my_data'; Path = 'C:\my_data'; SizeBytes = [long]800; FileCount = [long]8 },
                    [pscustomobject]@{ Id = 2; ParentId = 1; Kind = 'Folder'; Name = 'old'; Path = 'C:\my_data\old'; SizeBytes = [long]700; FileCount = [long]7 },
                    [pscustomobject]@{ Id = 3; ParentId = 2; Kind = 'File'; Name = 'a.bin'; Path = 'C:\my_data\old\a.bin'; SizeBytes = [long]600; FileCount = [long]1 }
                )
            }
            $window = & (Get-Module -Name KNAT) { param($m, $x) Show-KNATGuiStorageMapWindow -Map $m -XamlPath $x -NoShow } $map $script:StorageMapXaml
            try {
                $view = $window.Tag
                $view.RootId = 2
                & (Get-Module -Name KNAT) { param($w) Update-KNATGuiStorageMapView -Window $w -Width 600 -Height 400 } $window
                $buttons = @($view.Controls.MapBreadcrumbPanel.Children | Where-Object { $_ -is [System.Windows.Controls.Button] })
                [string]$buttons[1].Content | Should BeExactly 'my__data'
                $view.Controls.MapNoteText.Text | Should BeExactly 'Each block is a folder or a large file; a bigger block uses more space.'
            }
            finally { $window.Close() }
        }

        It 'has its controls, takes colours from brush keys and is wired into the Endpoint page' {
            $xamlText = [IO.File]::ReadAllText($script:StorageMapXaml)
            [xml]$xaml = $xamlText
            $xaml.DocumentElement.GetAttribute('FontFamily') | Should BeExactly 'Corbel, Segoe UI'
            @([regex]::Matches($xamlText, '(Background|Foreground|Fill|Stroke|BorderBrush)="#[0-9A-Fa-f]{6,8}"')).Count | Should Be 0
            foreach ($name in @('MapSummaryText', 'MapNoteText', 'MapUpButton', 'MapBreadcrumbPanel', 'MapHost', 'MapImage', 'MapHighlight', 'MapDetailText', 'MapMenu', 'MapMenuZoom', 'MapMenuCopy', 'MapMenuExplorer')) {
                $xamlText | Should Match ('x:Name="' + $name + '"')
            }
            $core = [IO.File]::ReadAllText((Join-Path $moduleRoot 'Private\UI\Show-KNATMainWindowCore.ps1'))
            $core | Should Match ([regex]::Escape('Get-KNATStorageMap -ComputerName $request.Target -Drive $request.Drive -Configuration $Configuration'))
            $core | Should Match ([regex]::Escape('Show-KNATGuiStorageMapWindow -Map $state.StorageMap -XamlPath $storageMapXamlPath -Owner $window'))
            $core | Should Match ([regex]::Escape('$controls.EndpointStorageShowButton.Add_Click({ & $showStorageMap })'))
            # The map window closes with the main window.
            $core | Should Match '(?s)finally \{.*\$state\.StorageMapWindow\.Close\(\)'
            # Handlers of the map window never let an error escape into the main window's loop.
            $show = [IO.File]::ReadAllText((Join-Path $moduleRoot 'Private\UI\Show-KNATGuiStorageMapWindow.ps1'))
            $handlers = @([regex]::Matches($show, '\.Add_\w+\(\{')).Count
            $guarded = @([regex]::Matches($show, '\.Add_\w+\(\{\s+try \{')).Count
            $handlers | Should Be 12
            $guarded | Should Be $handlers
        }
    }
}
