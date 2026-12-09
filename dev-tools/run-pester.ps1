param($pkg, $out)
Set-Location $pkg
Import-Module Pester
$r = Invoke-Pester -Path '.\Tests\Unit' -PassThru -Quiet
"Host=$($PSVersionTable.PSVersion) Pester=$((Get-Module Pester).Version)"
"Total=$($r.TotalCount) Passed=$($r.PassedCount) Failed=$($r.FailedCount) Skipped=$($r.SkippedCount) Pending=$($r.PendingCount) Time=$($r.Time)"
$r.TestResult | Where-Object { $_.Result -ne 'Passed' } | ForEach-Object { "--- [$($_.Result)] $($_.Describe) > $($_.Context) > $($_.Name)"; "    $($_.FailureMessage)"; "    $($_.StackTrace)" }
$r.TestResult | Group-Object { Split-Path $_.Describe -Leaf } | ForEach-Object { }
