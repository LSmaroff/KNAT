function Import-KNATDRAGroupMovePlan {
    <#
    .SYNOPSIS
        Imports and structurally validates a bounded CSV plan for DRA group moves.
    .DESCRIPTION
        Accepts distinguishedName plus TargetContainer or the legacy MoveToOU column.
        Import performs no directory lookup and no DRA operation. Duplicate source groups,
        cross-domain moves, malformed distinguished names, and no-op rows are reported.
        RowNumber is the file line on which the row starts.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [ValidateNotNullOrEmpty()][string]$DistinguishedNameColumn = 'distinguishedName',
        [string]$TargetContainerColumn,
        [ValidateNotNullOrEmpty()][string]$DomainColumn = 'Domain',
        [ValidateNotNullOrEmpty()][string]$TicketColumn = 'Ticket',
        [ValidateNotNullOrEmpty()][string]$ReasonColumn = 'Reason',
        [ValidateRange(1, 1000)][int]$MaximumRows = 1000
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "DRA group-move CSV was not found: $Path" }
    $resolvedPath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    $rows = @(Import-Csv -LiteralPath $resolvedPath -ErrorAction Stop)
    if ($rows.Count -eq 0) { throw 'DRA group-move CSV contains no data rows.' }
    if ($rows.Count -gt $MaximumRows) { throw "DRA group-move CSV contains $($rows.Count) rows, exceeding the maximum of $MaximumRows." }
    $columnNames = @($rows[0].PSObject.Properties.Name)
    if ($columnNames -notcontains $DistinguishedNameColumn) {
        throw "DRA group-move CSV does not contain required column '$DistinguishedNameColumn'."
    }
    if ([string]::IsNullOrWhiteSpace($TargetContainerColumn)) {
        if ($columnNames -contains 'TargetContainer') { $TargetContainerColumn = 'TargetContainer' }
        elseif ($columnNames -contains 'MoveToOU') { $TargetContainerColumn = 'MoveToOU' }
        else { throw "DRA group-move CSV must contain 'TargetContainer' or 'MoveToOU'." }
    }
    elseif ($columnNames -notcontains $TargetContainerColumn) {
        throw "DRA group-move CSV does not contain target column '$TargetContainerColumn'."
    }

    # Import-Csv skips comment lines such as #TYPE before the header and blank lines, and a quoted
    # field can span lines, so a record's position does not give its line. If the line scan fails or
    # does not find one line per imported row, a row keeps its position plus one (the header is line 1).
    $lineNumbers = $null
    try { $lineNumbers = @(Get-KNATCsvRecordLineNumber -LiteralPath $resolvedPath) }
    catch { $lineNumbers = $null }
    $useLineNumbers = ($null -ne $lineNumbers -and $lineNumbers.Count -eq $rows.Count)

    $planId = [guid]::NewGuid()
    $seenSources = @{}
    $items = New-Object System.Collections.Generic.List[object]
    for ($index = 0; $index -lt $rows.Count; $index++) {
        $row = $rows[$index]
        $rowNumber = if ($useLineNumbers) { [int]$lineNumbers[$index] } else { $index + 2 }
        $source = ([string]$row.$DistinguishedNameColumn).Trim()
        $target = ([string]$row.$TargetContainerColumn).Trim()
        $domain = if ($columnNames -contains $DomainColumn) { ([string]$row.$DomainColumn).Trim() } else { '' }
        $ticket = if ($columnNames -contains $TicketColumn) { ([string]$row.$TicketColumn).Trim() } else { '' }
        $reason = if ($columnNames -contains $ReasonColumn) { ([string]$row.$ReasonColumn).Trim() } else { '' }
        $errors = New-Object System.Collections.Generic.List[string]
        $warnings = New-Object System.Collections.Generic.List[string]
        $sourceParts = @()
        $targetParts = @()
        $sourceDomain = $null
        $targetDomain = $null
        $expected = $null
        $isNoOp = $false
        $isDuplicate = $false
        $duplicateOfRow = $null

        if ([string]::IsNullOrWhiteSpace($source)) { $errors.Add("Column '$DistinguishedNameColumn' is empty.") }
        else {
            try {
                $sourceParts = @(Split-KNATDistinguishedName -DistinguishedName $source)
                if ($sourceParts.Count -lt 2 -or $sourceParts[0] -notmatch '^(?i:CN)=.+$') { $errors.Add('Source group must be a full distinguished name beginning with CN=.') }
                $sourceDomain = Get-KNATDnsDomainFromDistinguishedName -DistinguishedName $source
            }
            catch { $errors.Add($_.Exception.Message) }
        }
        if ([string]::IsNullOrWhiteSpace($target)) { $errors.Add("Column '$TargetContainerColumn' is empty.") }
        else {
            try {
                $targetParts = @(Split-KNATDistinguishedName -DistinguishedName $target)
                if ($targetParts.Count -lt 2 -or $targetParts[0] -notmatch '^(?i:OU)=.+$') { $errors.Add('Target container must be a full organizational-unit distinguished name beginning with OU=.') }
                $targetDomain = Get-KNATDnsDomainFromDistinguishedName -DistinguishedName $target
            }
            catch { $errors.Add($_.Exception.Message) }
        }
        if (-not [string]::IsNullOrWhiteSpace($sourceDomain) -and -not [string]::IsNullOrWhiteSpace($targetDomain) -and $sourceDomain -ne $targetDomain) {
            $errors.Add("Cross-domain group move is not supported: '$sourceDomain' to '$targetDomain'.")
        }
        if ([string]::IsNullOrWhiteSpace($domain)) { $domain = $sourceDomain }
        elseif ($domain -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?$') { $errors.Add("Domain '$domain' is not a valid DNS domain name.") }
        elseif (-not [string]::IsNullOrWhiteSpace($sourceDomain) -and $domain -ine $sourceDomain) { $errors.Add("Domain '$domain' does not match source domain '$sourceDomain'.") }
        elseif (-not [string]::IsNullOrWhiteSpace($targetDomain) -and $domain -ine $targetDomain) { $errors.Add("Domain '$domain' does not match target domain '$targetDomain'.") }

        if ($sourceParts.Count -gt 1 -and -not [string]::IsNullOrWhiteSpace($target)) {
            $expected = '{0},{1}' -f $sourceParts[0], $target
            $currentParent = ($sourceParts[1..($sourceParts.Count - 1)] -join ',')
            $isNoOp = [string]::Equals($currentParent, $target, [StringComparison]::OrdinalIgnoreCase)
            if ($isNoOp) { $warnings.Add('Group is already in the requested target container.') }
        }
        if (-not [string]::IsNullOrWhiteSpace($source)) {
            if ($seenSources.ContainsKey($source)) {
                $isDuplicate = $true
                $duplicateOfRow = [int]$seenSources[$source]
                $errors.Add("Source group duplicates CSV row $duplicateOfRow.")
            }
            else { $seenSources[$source] = $rowNumber }
        }
        if ($ticket.Length -gt 256) { $errors.Add('Ticket cannot exceed 256 characters.') }
        if ($reason.Length -gt 2048) { $errors.Add('Reason cannot exceed 2048 characters.') }

        $item = [pscustomobject][ordered]@{
            SchemaVersion = '1.0'; PlanId = $planId; RowNumber = $rowNumber; SourcePath = $resolvedPath
            DistinguishedName = $source; TargetContainer = $target; Domain = $domain
            Ticket = $ticket; Reason = $reason; ExpectedDistinguishedName = $expected
            IsDuplicate = $isDuplicate; DuplicateOfRow = $duplicateOfRow; IsNoOp = $isNoOp
            IsValid = ($errors.Count -eq 0); EligibleForExecution = ($errors.Count -eq 0 -and -not $isNoOp)
            ValidationErrors = $errors.ToArray(); ValidationWarnings = $warnings.ToArray()
            OnlineValidated = $false; SourceResolved = $false; TargetResolved = $false
            # The CSV structure errors, kept apart so that validation carries over only these.
            ImportValidationErrors = $errors.ToArray()
        }
        $item.PSObject.TypeNames.Insert(0, 'KNAT.DRA.GroupMovePlanItem')
        $items.Add($item)
    }

    $itemArray = $items.ToArray()
    $plan = [pscustomobject][ordered]@{
        SchemaVersion = '1.0'; PlanId = $planId; SourcePath = $resolvedPath; ImportedAt = [datetimeoffset]::Now
        ValidationMode = 'Offline'; RowCount = $itemArray.Count
        ValidCount = @($itemArray | Where-Object IsValid).Count
        InvalidCount = @($itemArray | Where-Object { -not $_.IsValid }).Count
        NoOpCount = @($itemArray | Where-Object IsNoOp).Count
        EligibleCount = @($itemArray | Where-Object EligibleForExecution).Count
        DRAEnabled = $false; GroupMoveEnabled = $false; ProviderReady = $false; MoveCommandReady = $false
        ReadyForExecution = $false; ValidationErrors = @(); ValidationWarnings = @('Online validation is required before execution.')
        Items = $itemArray
    }
    $plan.PSObject.TypeNames.Insert(0, 'KNAT.DRA.GroupMovePlan')
    return $plan
}
