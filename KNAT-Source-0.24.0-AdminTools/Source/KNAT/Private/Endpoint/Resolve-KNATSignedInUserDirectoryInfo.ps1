function Resolve-KNATSignedInUserDirectoryInfo {
    <#
    .SYNOPSIS
        Looks up the display name and title of signed-in users in Active Directory.

    .DESCRIPTION
        Runs one read-only search for all given sAMAccountName values against the default
        Active Directory domain profile, through the same provider path as the directory
        commands (native LDAP first, the ActiveDirectory module as fallback). The search runs
        from the operator's computer, never on the endpoint. It never throws: when the
        directory cannot be searched, Available is false and Message says why.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$SamAccountName,
        [AllowNull()][object]$Configuration,
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 30
    )

    $entries = @{}
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($candidate in $SamAccountName) {
        $text = ([string]$candidate).Trim()
        if ([string]::IsNullOrWhiteSpace($text)) { continue }
        $key = $text.ToLowerInvariant()
        if (-not $entries.ContainsKey($key)) {
            $entries[$key] = $null
            $names.Add($text)
        }
    }
    $resolved = @{}
    if ($names.Count -eq 0) {
        return [pscustomobject]@{ Available = $true; Entries = $resolved; Message = $null; Provider = $null }
    }

    try {
        $domainProfile = Get-KNATADDomainProfile -Name $null -Configuration $Configuration
        # The lookup is a courtesy for the operator; it must not hold a connection for long.
        if ([int]$domainProfile.ClientTimeoutSeconds -gt $TimeoutSeconds) { $domainProfile.ClientTimeoutSeconds = $TimeoutSeconds }
        if ([int]$domainProfile.ServerTimeLimitSeconds -gt $TimeoutSeconds) { $domainProfile.ServerTimeLimitSeconds = $TimeoutSeconds }

        $limit = [int][Math]::Max(1, [Math]::Min($names.Count, [int]$domainProfile.MaximumResultLimit))
        $clauses = foreach ($name in @($names | Select-Object -First $limit)) {
            '(sAMAccountName={0})' -f (Escape-KNATLdapFilterValue -Value $name)
        }
        $filter = '(&(objectCategory=person)(objectClass=user)(|{0}))' -f (@($clauses) -join '')
        $converter = {
            param ($row, $profileOfRow)
            [pscustomobject]@{
                SamAccountName = [string](Get-KNATADFirstAttribute $row 'sAMAccountName')
                DisplayName    = [string](Get-KNATADFirstAttribute $row 'displayName')
                Title          = [string](Get-KNATADFirstAttribute $row 'title')
            }
        }
        $response = Invoke-KNATADSearch -DomainProfile $domainProfile -LdapFilter $filter `
            -Properties @('sAMAccountName', 'displayName', 'title') -Converter $converter `
            -Provider 'Auto' -ResultLimit $limit -ObjectType 'User'
        foreach ($item in @($response.Items)) {
            if ($null -eq $item -or [string]::IsNullOrWhiteSpace([string]$item.SamAccountName)) { continue }
            $resolved[([string]$item.SamAccountName).ToLowerInvariant()] = [pscustomobject]@{
                DisplayName = if ([string]::IsNullOrWhiteSpace([string]$item.DisplayName)) { $null } else { [string]$item.DisplayName }
                Title       = if ([string]::IsNullOrWhiteSpace([string]$item.Title)) { $null } else { [string]$item.Title }
            }
        }
        return [pscustomobject]@{ Available = $true; Entries = $resolved; Message = $null; Provider = [string]$response.Provider }
    }
    catch {
        return [pscustomobject]@{ Available = $false; Entries = @{}; Message = [string]$_.Exception.Message; Provider = $null }
    }
}
