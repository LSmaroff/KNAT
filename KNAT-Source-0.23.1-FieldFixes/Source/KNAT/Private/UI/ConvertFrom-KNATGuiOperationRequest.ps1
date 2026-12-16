function ConvertFrom-KNATGuiOperationRequest {
    <#
    .SYNOPSIS
        Validates GUI Operations workspace input and returns a bounded request.

    .DESCRIPTION
        Converts the operator-entered operation-history folder, row limit (Tail),
        function filter, status filter, and optional operation ID into a typed
        request. The row limit defaults to 100 and must be a whole number from 1
        through 1000. This function performs no operation-history read.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()][AllowEmptyString()][string]$OperationRootText,
        [AllowNull()][AllowEmptyString()][string]$TailText,
        [AllowNull()][AllowEmptyString()][string]$FunctionText,
        [AllowNull()][AllowEmptyString()][string]$StatusText,
        [AllowNull()][AllowEmptyString()][string]$OperationIdText,
        [switch]$RequireOperationId
    )

    $defaultTail = 100
    $maximumTail = 1000
    $allowedStatuses = @(
        'Initialized', 'Planned', 'Running', 'CancellationRequested',
        'Cancelling', 'Cancelled', 'Completed', 'CompletedWithErrors',
        'Failed', 'Interrupted'
    )

    $tail = $defaultTail
    if (-not [string]::IsNullOrWhiteSpace($TailText)) {
        $trimmedTail = $TailText.Trim()
        if ($trimmedTail -notmatch '^[0-9]{1,5}$' -or
            -not [int]::TryParse($trimmedTail, [ref]$tail) -or
            $tail -lt 1 -or $tail -gt $maximumTail) {
            throw "Row limit must be a whole number from 1 through $maximumTail."
        }
    }

    $functionName = $null
    if (-not [string]::IsNullOrWhiteSpace($FunctionText)) {
        $functionName = $FunctionText.Trim()
        if ($functionName.Length -gt 128 -or $functionName -notmatch '^[A-Za-z]+-[A-Za-z0-9]+$') {
            throw 'Function filter must be one command name, such as Get-KNATComputerSummary.'
        }
    }

    $status = $null
    if (-not [string]::IsNullOrWhiteSpace($StatusText)) {
        $status = $StatusText.Trim()
        if ($allowedStatuses -notcontains $status) {
            throw "Status filter '$status' is not a recognized operation status."
        }
        $status = [string]($allowedStatuses | Where-Object { $_ -eq $status } | Select-Object -First 1)
    }

    $operationId = $null
    if (-not [string]::IsNullOrWhiteSpace($OperationIdText)) {
        $parsedOperationId = [guid]::Empty
        if (-not [guid]::TryParse($OperationIdText.Trim(), [ref]$parsedOperationId) -or
            $parsedOperationId -eq [guid]::Empty) {
            throw 'Operation ID must be a non-empty GUID. Select an operation in the list or paste its ID.'
        }
        $operationId = $parsedOperationId
    }
    elseif ($RequireOperationId) {
        throw 'Select an operation in the list or enter an operation ID first.'
    }

    $operationRoot = Resolve-KNATGuiOperationRoot -OperationRoot $OperationRootText

    $request = [pscustomobject]@{
        OperationRoot = $operationRoot
        Tail          = $tail
        FunctionName  = $functionName
        Status        = $status
        OperationId   = $operationId
    }
    $request.PSObject.TypeNames.Insert(0, 'KNAT.GuiOperationRequest')
    return $request
}
