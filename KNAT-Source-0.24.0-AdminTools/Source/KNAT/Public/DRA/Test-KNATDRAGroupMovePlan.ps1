function Test-KNATDRAGroupMovePlan {
    <#
    .SYNOPSIS
        Validates an imported DRA group-move plan offline or against DRA.
    .DESCRIPTION
        Offline validation applies KNAT safety requirements without network activity.
        -Online performs read-only DRA lookups and checks the installed Move-DRAGroup
        command contract. No group is moved by this command.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ValueFromPipeline)][ValidateNotNull()][object]$Plan,
        [switch]$Online,
        [string]$Ticket,
        [string]$Reason,
        [string]$DRARestServer,
        [ValidateRange(0, 65535)][int]$DRARestPort = 0,
        [string]$DRAHostServer,
        [ValidateRange(0, 65535)][int]$DRAHostPort = 0,
        [ValidateRange(1, 300)][int]$TimeoutSeconds = 100,
        [AllowNull()][object]$Configuration
    )

    process {
        if ($Plan.PSObject.TypeNames -notcontains 'KNAT.DRA.GroupMovePlan') { throw 'Plan must be created by Import-KNATDRAGroupMovePlan.' }
        if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
        $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration } else { $Configuration }
        if ([string]::IsNullOrWhiteSpace($DRARestServer)) { $DRARestServer = [string]$effective.DRA.restServer }
        if ($DRARestPort -eq 0) { $DRARestPort = [int]$effective.DRA.restPort }
        if ([string]::IsNullOrWhiteSpace($DRAHostServer)) { $DRAHostServer = [string]$effective.DRA.hostServer }
        if ($DRAHostPort -eq 0) { $DRAHostPort = [int]$effective.DRA.hostPort }
        if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) { $TimeoutSeconds = [int]$effective.DRA.timeoutSeconds }

        $planErrors = New-Object System.Collections.Generic.List[string]
        $planWarnings = New-Object System.Collections.Generic.List[string]
        $providerReady = $false
        $moveCommandReady = $false
        # Gates accept only the Boolean value true: a string such as 'false' must never open them.
        $draEnabledSetting = $effective.DRA.enabled
        $groupMoveSetting = $effective.DRA.allowGroupMove
        $draEnabled = ($draEnabledSetting -is [bool] -and $draEnabledSetting)
        $groupMoveEnabled = ($groupMoveSetting -is [bool] -and $groupMoveSetting)
        if ($Online) {
            if (-not $draEnabled) { $planErrors.Add('DRA integration is disabled in effective configuration.') }
            else {
                try {
                    $provider = Get-KNATDRAProvider -Import
                    $providerReady = [bool]$provider.Ready
                    if (-not $providerReady) { $planErrors.Add("DRA read provider is not ready. $($provider.Reason)") }
                }
                catch { $planErrors.Add($_.Exception.Message) }
                try {
                    $null = Get-KNATDRACommand -Name 'Move-DRAGroup' -RequiredParameter @('Identifier','TargetContainer','Domain','Timeout')
                    $moveCommandReady = $true
                }
                catch { $planErrors.Add($_.Exception.Message) }
            }
            if (-not $groupMoveEnabled) { $planErrors.Add('DRA group moves are disabled by DRA.allowGroupMove.') }
        }
        else { $planWarnings.Add('Offline validation does not resolve groups or target OUs and cannot authorize execution.') }
        if ([int]$Plan.RowCount -gt [int]$effective.Targeting.maximumTargets) {
            $planErrors.Add("Plan row count $($Plan.RowCount) exceeds configured maximum $($effective.Targeting.maximumTargets).")
        }
        if ([int]$Plan.EligibleCount -ge [int]$effective.Targeting.warningThreshold) {
            $planWarnings.Add("Plan contains $($Plan.EligibleCount) eligible moves, meeting the configured warning threshold of $($effective.Targeting.warningThreshold).")
        }

        # When both DRA lookups for one row throw, DRA is probably unavailable. Later rows then skip
        # their lookups, so an outage costs a few lookup timeouts instead of two for every row. A row
        # whose lookup failed is invalid, so the plan cannot become ready either way.
        $lookupOutageRow = $null
        $validatedItems = New-Object System.Collections.Generic.List[object]
        foreach ($sourceItem in @($Plan.Items)) {
            # Only the import-time (CSV structure) errors carry over. Errors from an earlier
            # validation are found again by this one when they still apply, so a row that failed an
            # earlier online lookup can pass once DRA resolves it. A plan item without
            # ImportValidationErrors keeps all of its errors.
            $importErrorsProperty = $sourceItem.PSObject.Properties['ImportValidationErrors']
            $importErrors = if ($null -ne $importErrorsProperty) { @($importErrorsProperty.Value) } else { @($sourceItem.ValidationErrors) }
            $errors = New-Object System.Collections.Generic.List[string]
            foreach ($message in $importErrors) { if (-not [string]::IsNullOrWhiteSpace([string]$message)) { $errors.Add([string]$message) } }
            $importErrorArray = $errors.ToArray()
            $warnings = New-Object System.Collections.Generic.List[string]
            foreach ($message in @($sourceItem.ValidationWarnings)) { if (-not [string]::IsNullOrWhiteSpace([string]$message)) { $warnings.Add([string]$message) } }
            $resolvedTicket = if (-not [string]::IsNullOrWhiteSpace($Ticket)) { $Ticket.Trim() } else { [string]$sourceItem.Ticket }
            $resolvedReason = if (-not [string]::IsNullOrWhiteSpace($Reason)) { $Reason.Trim() } else { [string]$sourceItem.Reason }
            try {
                $sourceParts = @(Split-KNATDistinguishedName -DistinguishedName ([string]$sourceItem.DistinguishedName))
                $expected = '{0},{1}' -f $sourceParts[0], ([string]$sourceItem.TargetContainer)
                if (-not [string]::Equals($expected, [string]$sourceItem.ExpectedDistinguishedName, [StringComparison]::OrdinalIgnoreCase)) {
                    $errors.Add('Expected distinguished name does not match the source RDN and target container.')
                }
                $sourceDomain = Get-KNATDnsDomainFromDistinguishedName -DistinguishedName ([string]$sourceItem.DistinguishedName)
                $targetDomain = Get-KNATDnsDomainFromDistinguishedName -DistinguishedName ([string]$sourceItem.TargetContainer)
                if ($sourceDomain -ne $targetDomain -or [string]$sourceItem.Domain -ine $sourceDomain) {
                    $errors.Add('Plan domain no longer matches the source and target distinguished names.')
                }
            }
            catch { $errors.Add("Plan structural revalidation failed. $($_.Exception.Message)") }
            if ([bool]$effective.Safety.requireTicket -and [string]::IsNullOrWhiteSpace($resolvedTicket)) { $errors.Add('A ticket is required by effective safety configuration.') }
            if ([bool]$effective.Safety.requireReason -and [string]::IsNullOrWhiteSpace($resolvedReason)) { $errors.Add('A reason is required by effective safety configuration.') }
            if ($resolvedTicket.Length -gt 256) { $errors.Add('Ticket cannot exceed 256 characters.') }
            if ($resolvedReason.Length -gt 2048) { $errors.Add('Reason cannot exceed 2048 characters.') }

            if ($null -ne $lookupOutageRow -and $Online -and $providerReady -and $moveCommandReady -and $errors.Count -eq 0 -and -not [bool]$sourceItem.IsNoOp) {
                $errors.Add("Online lookup skipped because both DRA lookups failed for row $lookupOutageRow.")
            }
            $sourceResolved = $false
            $targetResolved = $false
            $sourceLookupFailed = $false
            $targetLookupFailed = $false
            if ($Online -and $providerReady -and $moveCommandReady -and $errors.Count -eq 0 -and -not [bool]$sourceItem.IsNoOp) {
                try {
                    $query = @{ ObjectType='Group'; Identity=[string]$sourceItem.DistinguishedName; Domain=[string]$sourceItem.Domain; Attribute=@('DistinguishedName'); TimeoutSeconds=$TimeoutSeconds; Configuration=$Configuration }
                    if (-not [string]::IsNullOrWhiteSpace($DRARestServer)) { $query.DRARestServer=$DRARestServer }
                    if ($DRARestPort -gt 0) { $query.DRARestPort=$DRARestPort }
                    if (-not [string]::IsNullOrWhiteSpace($DRAHostServer)) { $query.DRAHostServer=$DRAHostServer }
                    if ($DRAHostPort -gt 0) { $query.DRAHostPort=$DRAHostPort }
                    $sourceResults = @(Get-KNATDRAObject @query)
                    foreach ($sourceResult in $sourceResults) {
                        $resolvedDn = Get-KNATDRAObjectDistinguishedName -InputObject $sourceResult
                        if ([string]::Equals($resolvedDn, [string]$sourceItem.DistinguishedName, [StringComparison]::OrdinalIgnoreCase)) {
                            $sourceResolved = $true
                            break
                        }
                    }
                    if (-not $sourceResolved) { $errors.Add('DRA did not resolve the exact source-group distinguished name.') }
                }
                catch {
                    $errors.Add("Source group lookup failed. $($_.Exception.Message)")
                    $sourceLookupFailed = $true
                }
                try {
                    $query = @{ ObjectType='OrganizationalUnit'; Identity=[string]$sourceItem.TargetContainer; Domain=[string]$sourceItem.Domain; Attribute=@('DistinguishedName'); TimeoutSeconds=$TimeoutSeconds; Configuration=$Configuration }
                    if (-not [string]::IsNullOrWhiteSpace($DRARestServer)) { $query.DRARestServer=$DRARestServer }
                    if ($DRARestPort -gt 0) { $query.DRARestPort=$DRARestPort }
                    if (-not [string]::IsNullOrWhiteSpace($DRAHostServer)) { $query.DRAHostServer=$DRAHostServer }
                    if ($DRAHostPort -gt 0) { $query.DRAHostPort=$DRAHostPort }
                    $targetResults = @(Get-KNATDRAObject @query)
                    foreach ($targetResult in $targetResults) {
                        $resolvedDn = Get-KNATDRAObjectDistinguishedName -InputObject $targetResult
                        if ([string]::Equals($resolvedDn, [string]$sourceItem.TargetContainer, [StringComparison]::OrdinalIgnoreCase)) {
                            $targetResolved = $true
                            break
                        }
                    }
                    if (-not $targetResolved) { $errors.Add('DRA did not resolve the exact target-OU distinguished name.') }
                }
                catch {
                    $errors.Add("Target OU lookup failed. $($_.Exception.Message)")
                    $targetLookupFailed = $true
                }
                if ($sourceLookupFailed -and $targetLookupFailed) { $lookupOutageRow = [int]$sourceItem.RowNumber }
            }

            $isValid = ($errors.Count -eq 0)
            $item = [pscustomobject][ordered]@{
                SchemaVersion=[string]$sourceItem.SchemaVersion; PlanId=[guid]$sourceItem.PlanId; RowNumber=[int]$sourceItem.RowNumber
                SourcePath=[string]$sourceItem.SourcePath; DistinguishedName=[string]$sourceItem.DistinguishedName
                TargetContainer=[string]$sourceItem.TargetContainer; Domain=[string]$sourceItem.Domain
                Ticket=$resolvedTicket; Reason=$resolvedReason; ExpectedDistinguishedName=[string]$sourceItem.ExpectedDistinguishedName
                IsDuplicate=[bool]$sourceItem.IsDuplicate; DuplicateOfRow=$sourceItem.DuplicateOfRow; IsNoOp=[bool]$sourceItem.IsNoOp
                IsValid=$isValid; EligibleForExecution=($isValid -and -not [bool]$sourceItem.IsNoOp)
                ValidationErrors=$errors.ToArray(); ValidationWarnings=$warnings.ToArray()
                OnlineValidated=[bool]$Online; SourceResolved=$sourceResolved; TargetResolved=$targetResolved
                ImportValidationErrors=$importErrorArray
            }
            $item.PSObject.TypeNames.Insert(0, 'KNAT.DRA.GroupMovePlanItem')
            $validatedItems.Add($item)
        }

        $items = $validatedItems.ToArray()
        $invalidCount = @($items | Where-Object { -not $_.IsValid }).Count
        $eligibleCount = @($items | Where-Object EligibleForExecution).Count
        $ready = [bool]$Online -and $planErrors.Count -eq 0 -and $invalidCount -eq 0 -and $eligibleCount -gt 0 -and $providerReady -and $moveCommandReady
        $result = [pscustomobject][ordered]@{
            SchemaVersion='1.0'; PlanId=[guid]$Plan.PlanId; SourcePath=[string]$Plan.SourcePath; ImportedAt=$Plan.ImportedAt
            ValidatedAt=[datetimeoffset]::Now; ValidationMode=if ($Online) { 'Online' } else { 'Offline' }
            RowCount=$items.Count; ValidCount=@($items | Where-Object IsValid).Count; InvalidCount=$invalidCount
            NoOpCount=@($items | Where-Object IsNoOp).Count; EligibleCount=$eligibleCount
            DRAEnabled=$draEnabled; GroupMoveEnabled=$groupMoveEnabled
            ProviderReady=$providerReady; MoveCommandReady=$moveCommandReady; ReadyForExecution=$ready
            ValidationErrors=$planErrors.ToArray(); ValidationWarnings=$planWarnings.ToArray(); Items=$items
        }
        $result.PSObject.TypeNames.Insert(0, 'KNAT.DRA.GroupMovePlan')
        return $result
    }
}
