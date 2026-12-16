#Requires -Version 5.1

$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'
$module = Import-Module -Name $moduleManifest -Force -PassThru -ErrorAction Stop

Describe 'KNAT path services' {
    It 'resolves the application root to the loaded module directory' {
        $actual = & $module { Get-KNATApplicationRoot }
        $actual | Should Be $module.ModuleBase
    }

    It 'resolves the data root beneath the current identity Documents folder' {
        $documentsPath = [Environment]::GetFolderPath(
            [Environment+SpecialFolder]::MyDocuments
        )
        $expected = [IO.Path]::GetFullPath(
            (Join-Path -Path $documentsPath -ChildPath 'KNAT')
        )

        $actual = & $module { Get-KNATDataRoot }
        $actual | Should Be $expected
    }

    It 'builds an operation path beneath the KNAT temporary root' {
        $operationId = [guid]::NewGuid()
        $expectedBase = [IO.Path]::GetFullPath(
            (Join-Path -Path ([IO.Path]::GetTempPath()) -ChildPath 'KNAT')
        )
        $expected = [IO.Path]::GetFullPath(
            (Join-Path -Path $expectedBase -ChildPath $operationId.ToString('D'))
        )

        $actual = & $module {
            param([guid]$Id)
            Get-KNATTemporaryRoot -OperationId $Id
        } $operationId

        $actual | Should Be $expected
    }

    It 'rejects an explicitly supplied empty operation identifier' {
        $rejected = $false
        try {
            $null = & $module {
                Get-KNATTemporaryRoot -OperationId ([guid]::Empty)
            }
        }
        catch {
            $rejected = $true
        }
        $rejected | Should Be $true
    }

    Context 'File-system path resolution' {
        It 'resolves a relative path against the PowerShell location, not the process directory' {
            $locationRoot = Join-Path -Path $TestDrive -ChildPath 'location'
            $processRoot = Join-Path -Path $TestDrive -ChildPath 'process'
            $null = New-Item -Path $locationRoot -ItemType Directory -Force
            $null = New-Item -Path $processRoot -ItemType Directory -Force
            $savedDirectory = [Environment]::CurrentDirectory
            Push-Location -LiteralPath $locationRoot
            try {
                [Environment]::CurrentDirectory = $processRoot
                $actual = & $module { Resolve-KNATFileSystemPath -Path '.\sub\knat.user.json' }
                $parent = & $module { Resolve-KNATFileSystemPath -Path '..\process\x.json' }
            }
            finally {
                [Environment]::CurrentDirectory = $savedDirectory
                Pop-Location
            }
            $actual | Should Be ([IO.Path]::Combine($locationRoot, 'sub\knat.user.json'))
            $parent | Should Be ([IO.Path]::Combine($processRoot, 'x.json'))
        }

        It 'returns an absolute file-system path unchanged' {
            $path = Join-Path -Path $TestDrive -ChildPath 'absolute.json'
            (& $module { param($Path) Resolve-KNATFileSystemPath -Path $Path } $path) | Should Be $path
        }

        It 'rejects a relative path while the location is in another provider' {
            Push-Location -LiteralPath 'HKCU:\'
            try {
                { & $module { Resolve-KNATFileSystemPath -Path 'knat.user.json' } } | Should Throw 'must be a file-system path'
            }
            finally {
                Pop-Location
            }
        }

        It 'keeps an absolute path on a drive letter that is not mapped' {
            $used = @(Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Name.ToUpperInvariant() })
            $letter = @([char[]]'QRSTUVWXYZ' | Where-Object { $used -notcontains ([string]$_) })[0]
            $path = '{0}:\Data\..\KNAT\knat.user.json' -f $letter
            (& $module { param($Path) Resolve-KNATFileSystemPath -Path $Path } $path) | Should Be ('{0}:\KNAT\knat.user.json' -f $letter)
        }
    }
}

Remove-Module -Name $module.Name -Force -ErrorAction SilentlyContinue
