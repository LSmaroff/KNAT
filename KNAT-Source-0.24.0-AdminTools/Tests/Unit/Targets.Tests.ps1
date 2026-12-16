#Requires -Version 5.1
$sourceRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$moduleManifest = Join-Path -Path $sourceRoot -ChildPath 'Source\KNAT\KNAT.psd1'

function Write-KNATTestCsv {
    # Writes the lines exactly as given (CRLF, UTF-8 without a byte-order mark).
    param ([string]$Path, [string[]]$Lines)
    $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    [IO.File]::WriteAllText($Path, (($Lines -join "`r`n") + "`r`n"), $encoding)
}

function Get-KNATTestRowSummary {
    param ([object[]]$Targets)
    return (@($Targets | ForEach-Object { '{0}={1}' -f $_.InputValue, $_.RowNumber }) -join ',')
}

Describe 'KNAT target services' {
    BeforeAll { Import-Module $moduleManifest -Force }
    AfterAll { Remove-Module KNAT -Force -ErrorAction SilentlyContinue }
    It 'retains invalid and duplicate inputs' {
        $targets = @(Resolve-KNATTarget @('TEST-A', 'test-a', 'bad/name'))
        $targets.Count | Should Be 3
        $targets[1].IsDuplicate | Should Be $true
        $targets[1].EligibleForExecution | Should Be $false
        $targets[2].ValidationStatus | Should Be 'Invalid'
    }
    It 'does no network work at ProbeLevel None' {
        $result = @(Test-KNATTarget 'TEST-A' -ProbeLevel None)[0]
        $result.State | Should Be 'NotTested'
        @($result.Capabilities | Where-Object State -ne 'NotTested').Count | Should Be 0
    }

    Context 'CSV computer-name column' {
        It 'reads the name only from -ComputerNameColumn and keeps other name columns as metadata' {
            $path = Join-Path -Path $TestDrive -ChildPath 'both-columns.csv'
            Write-KNATTestCsv -Path $path -Lines @('ComputerName,TargetHost,Site', 'OLDPC01,NEWPC01,North')
            $target = @(Import-KNATTarget -Path $path -ComputerNameColumn TargetHost)[0]
            $target.InputValue | Should Be 'NEWPC01'
            $target.ComputerName | Should Be 'NEWPC01'
            $target.Metadata['ComputerName'] | Should Be 'OLDPC01'
            $target.Metadata['Site'] | Should Be 'North'
            $target.Metadata.Contains('TargetHost') | Should Be $false
        }

        It 'reports a blank computer-name cell as an empty target instead of using the Name column' {
            $path = Join-Path -Path $TestDrive -ChildPath 'blank-name.csv'
            Write-KNATTestCsv -Path $path -Lines @('ComputerName,Name', ',PC-FALLBACK', 'PC02,PC02-LABEL')
            $targets = @(Import-KNATTarget -Path $path)
            $targets.Count | Should Be 2
            $targets[0].ValidationStatus | Should Be 'Invalid'
            $targets[0].ValidationMessage | Should Be 'Target value is empty.'
            $targets[0].EligibleForExecution | Should Be $false
            $targets[0].Metadata['Name'] | Should Be 'PC-FALLBACK'
            $targets[1].ComputerName | Should Be 'PC02'
            $targets[1].Metadata['Name'] | Should Be 'PC02-LABEL'
        }

        It 'still takes the name from ComputerName, DnsHostName or Name for objects passed directly' {
            $targets = @(Resolve-KNATTarget -InputObject @(
                    [pscustomobject]@{ Name = 'PC03'; Site = 'South' },
                    [pscustomobject]@{ ComputerName = ''; DnsHostName = 'PC04' }
                ))
            $targets[0].ComputerName | Should Be 'PC03'
            $targets[0].Metadata['Site'] | Should Be 'South'
            $targets[1].ComputerName | Should Be 'PC04'
        }
    }

    Context 'RowNumber on input objects' {
        It 'ignores a RowNumber that is not a positive whole number and the run still completes' {
            $target = @(Resolve-KNATTarget -InputObject ([pscustomobject]@{ ComputerName = 'HOSTA'; RowNumber = '0' }))[0]
            $target.RowNumber | Should BeNullOrEmpty
            $target.Metadata['RowNumber'] | Should Be '0'

            $root = Join-Path -Path $TestDrive -ChildPath 'rownumber-ops'
            $run = & (Get-Module KNAT) {
                param($Target, $Root)
                $plan = New-KNATExecutionPlan -FunctionName Test -Category Test -ReadOnly -Targets @($Target) -ThrottleLimit 1
                $worker = { param($Target, $Context) [pscustomobject]@{ Succeeded = $true; Status = 'Succeeded'; Data = $null } }
                Invoke-KNATExecutionPlan -ExecutionPlan $plan -WorkerScript $worker -OperationRoot $Root -RetryCount 0 -PollMilliseconds 10
            } $target $root
            $run.Operation.Status | Should Be 'Completed'
            $run.Results[0].RowNumber | Should BeNullOrEmpty
        }

        It 'uses a valid RowNumber as an integer' {
            $target = @(Resolve-KNATTarget -InputObject ([pscustomobject]@{ ComputerName = 'HOSTB'; RowNumber = '5' }))[0]
            $target.RowNumber | Should Be 5
            ($target.RowNumber -is [int]) | Should Be $true
        }
    }

    Context 'CSV row numbers' {
        It 'gives each row of a plain file its line number' {
            $path = Join-Path -Path $TestDrive -ChildPath 'plain.csv'
            Write-KNATTestCsv -Path $path -Lines @('ComputerName', 'PC01', 'PC02', 'bad name')
            Get-KNATTestRowSummary -Targets @(Import-KNATTarget -Path $path) | Should Be 'PC01=2,PC02=3,bad name=4'
        }

        It 'counts the #TYPE line that Windows PowerShell Export-Csv writes' {
            $path = Join-Path -Path $TestDrive -ChildPath 'typeheader.csv'
            Write-KNATTestCsv -Path $path -Lines @('#TYPE System.Management.Automation.PSCustomObject', '"ComputerName"', '"PC01"', '"bad name"')
            Get-KNATTestRowSummary -Targets @(Import-KNATTarget -Path $path) | Should Be 'PC01=3,bad name=4'
        }

        It 'counts blank and empty-value lines that Import-Csv skips' {
            $path = Join-Path -Path $TestDrive -ChildPath 'blanklines.csv'
            Write-KNATTestCsv -Path $path -Lines @('ComputerName', 'PC01', '', 'PC02', '""', 'bad name')
            Get-KNATTestRowSummary -Targets @(Import-KNATTarget -Path $path) | Should Be 'PC01=2,PC02=4,bad name=6'
        }

        It 'numbers a row whose quoted value spans two lines by its first line' {
            $path = Join-Path -Path $TestDrive -ChildPath 'multiline.csv'
            Write-KNATTestCsv -Path $path -Lines @('ComputerName,Note', 'PC01,"line one', 'line two"', 'bad name,x')
            Get-KNATTestRowSummary -Targets @(Import-KNATTarget -Path $path) | Should Be 'PC01=2,bad name=4'
        }
    }

    Context 'DNS probe failure reason' {
        # The success path of the probe fails the way Task.Wait does when DNS reports that the
        # name does not exist. The probe resolves an IP literal, which is parsed locally.
        Mock New-KNATCapabilityResult -ModuleName KNAT -ParameterFilter { $State -eq 'Available' } {
            $source = New-Object -TypeName 'System.Threading.Tasks.TaskCompletionSource[System.Net.IPAddress[]]'
            $null = $source.TrySetException((New-Object -TypeName System.Net.Sockets.SocketException -ArgumentList 11001))
            $null = $source.Task.Wait(1000)
        }

        It 'reports the resolver error instead of the Task.Wait wrapper text' {
            $expected = (New-Object -TypeName System.Net.Sockets.SocketException -ArgumentList 11001).Message
            $result = & (Get-Module KNAT) { Test-KNATDnsCapability -Target ([pscustomobject]@{ ComputerName = '127.0.0.1' }) }
            $result.State | Should Be 'Unavailable'
            $result.Reason | Should Be $expected
            $result.Error.Summary | Should Be $expected
            $result.Error.Code | Should Be 'HostNotFound'
            $result.Error.ExceptionType | Should Be 'System.Net.Sockets.SocketException'
            $result.Error.Category | Should Be 'NameResolution'
            $result.Error.TechnicalMessage | Should Match ([regex]::Escape($expected))
            Assert-MockCalled New-KNATCapabilityResult -ModuleName KNAT -ParameterFilter { $State -eq 'Available' } -Exactly 1 -Scope It
        }
    }

    Context 'DNS probe success' {
        It 'reports an IP literal as available' {
            $result = & (Get-Module KNAT) { Test-KNATDnsCapability -Target ([pscustomobject]@{ ComputerName = '127.0.0.1' }) }
            $result.State | Should Be 'Available'
            (@($result.Evidence.Addresses) -join ',') | Should Be '127.0.0.1'
        }
    }

    Context 'ICMP probe failure reason' {
        # A stand-in for Ping, so no echo request is sent. Send fails the way Ping.Send does for a
        # name that does not resolve.
        Mock New-Object -ModuleName KNAT -ParameterFilter { $TypeName -eq 'Net.NetworkInformation.Ping' } {
            $fake = New-Object -TypeName psobject
            $fake | Add-Member -MemberType ScriptMethod -Name Send -Value {
                param($HostName, $Timeout)
                $cause = New-Object -TypeName System.Net.Sockets.SocketException -ArgumentList 11001
                throw (New-Object -TypeName System.Net.NetworkInformation.PingException -ArgumentList 'An exception occurred during a Ping request.', $cause)
            }
            $fake | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
            $fake
        }

        It 'reports the underlying cause instead of the PingException text' {
            $expected = (New-Object -TypeName System.Net.Sockets.SocketException -ArgumentList 11001).Message
            $result = & (Get-Module KNAT) { Test-KNATIcmpCapability -Target ([pscustomobject]@{ ComputerName = 'NXHOST.TEST' }) }
            $result.State | Should Be 'Unavailable'
            $result.Reason | Should Be $expected
            $result.Error.Summary | Should Be $expected
            $result.Error.Code | Should Be 'HostNotFound'
            $result.Error.ExceptionType | Should Be 'System.Net.Sockets.SocketException'
            $result.Error.Category | Should Be 'Connectivity'
            Assert-MockCalled New-Object -ModuleName KNAT -ParameterFilter { $TypeName -eq 'Net.NetworkInformation.Ping' } -Exactly 1 -Scope It
        }
    }

    Context 'ICMP probe success' {
        Mock New-Object -ModuleName KNAT -ParameterFilter { $TypeName -eq 'Net.NetworkInformation.Ping' } {
            $fake = New-Object -TypeName psobject
            $fake | Add-Member -MemberType ScriptMethod -Name Send -Value {
                param($HostName, $Timeout)
                [pscustomobject]@{ Status = [Net.NetworkInformation.IPStatus]::Success; Address = [Net.IPAddress]::Loopback; RoundtripTime = [long]1 }
            }
            $fake | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
            $fake
        }

        It 'reports a successful echo reply as available' {
            $result = & (Get-Module KNAT) { Test-KNATIcmpCapability -Target ([pscustomobject]@{ ComputerName = 'PC01' }) }
            $result.State | Should Be 'Available'
            $result.Evidence.Address | Should Be '127.0.0.1'
            Assert-MockCalled New-Object -ModuleName KNAT -ParameterFilter { $TypeName -eq 'Net.NetworkInformation.Ping' } -Exactly 1 -Scope It
        }
    }
}
