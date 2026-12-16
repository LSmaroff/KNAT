function Wait-KNATDRAGroupMoveVerification {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ExpectedDistinguishedName,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Domain,
        [AllowEmptyString()][string]$DRARestServer,
        [ValidateRange(0, 65535)][int]$DRARestPort = 0,
        [AllowEmptyString()][string]$DRAHostServer,
        [ValidateRange(0, 65535)][int]$DRAHostPort = 0,
        [ValidateRange(1, 300)][int]$QueryTimeoutSeconds = 100,
        [ValidateRange(1, 300)][int]$VerificationTimeoutSeconds = 30,
        [ValidateRange(1, 30)][int]$PollSeconds = 2,
        [AllowNull()][object]$Configuration
    )

    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $attempts = 0
    $lastError = $null
    $observed = $null
    do {
        $attempts++
        try {
            $queryParameters = @{
                ObjectType = 'Group'; Identity = $ExpectedDistinguishedName; Domain = $Domain
                Attribute = @('DistinguishedName'); TimeoutSeconds = $QueryTimeoutSeconds; Configuration = $Configuration
            }
            if (-not [string]::IsNullOrWhiteSpace($DRARestServer)) { $queryParameters.DRARestServer = $DRARestServer }
            if ($DRARestPort -gt 0) { $queryParameters.DRARestPort = $DRARestPort }
            if (-not [string]::IsNullOrWhiteSpace($DRAHostServer)) { $queryParameters.DRAHostServer = $DRAHostServer }
            if ($DRAHostPort -gt 0) { $queryParameters.DRAHostPort = $DRAHostPort }
            $records = @(Get-KNATDRAObject @queryParameters)
            foreach ($record in $records) {
                $candidate = Get-KNATDRAObjectDistinguishedName -InputObject $record
                if (-not [string]::IsNullOrWhiteSpace($candidate)) { $observed = $candidate }
                if ([string]::Equals($candidate, $ExpectedDistinguishedName, [StringComparison]::OrdinalIgnoreCase)) {
                    $stopwatch.Stop()
                    return [pscustomobject]@{
                        SchemaVersion = '1.0'; Verified = $true; Attempts = $attempts
                        ExpectedDistinguishedName = $ExpectedDistinguishedName
                        ObservedDistinguishedName = $candidate; LastError = $null
                        DurationMs = [long]$stopwatch.ElapsedMilliseconds
                    }
                }
            }
        }
        catch { $lastError = [string]$_.Exception.Message }
        if ($stopwatch.Elapsed.TotalSeconds -ge $VerificationTimeoutSeconds) { break }
        $remainingMilliseconds = [int][math]::Max(0, ($VerificationTimeoutSeconds * 1000) - $stopwatch.ElapsedMilliseconds)
        if ($remainingMilliseconds -gt 0) {
            Start-Sleep -Milliseconds ([math]::Min($PollSeconds * 1000, $remainingMilliseconds))
        }
    } while ($stopwatch.Elapsed.TotalSeconds -lt $VerificationTimeoutSeconds)
    $stopwatch.Stop()

    return [pscustomobject]@{
        SchemaVersion = '1.0'; Verified = $false; Attempts = $attempts
        ExpectedDistinguishedName = $ExpectedDistinguishedName
        ObservedDistinguishedName = $observed; LastError = $lastError
        DurationMs = [long]$stopwatch.ElapsedMilliseconds
    }
}
