function Get-KNATOperation {
    <#
    .SYNOPSIS
        Reads KNAT operation records from local operation history.

    .DESCRIPTION
        Reads the authoritative operation.json records beneath the KNAT operation
        root. The history index is not required for retrieval. This command performs
        no remote or administrative operations.
    #>
    [CmdletBinding(DefaultParameterSetName = 'List')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ParameterSetName = 'ById')]
        [guid]$OperationId,
        [string]$OperationRoot,
        [AllowNull()][string]$FunctionName,
        [AllowNull()][string]$Status,

        [Parameter(ParameterSetName = 'List')]
        [ValidateRange(1, 5000)]
        [int]$Tail = 100
    )

    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot
    if (-not (Test-Path -LiteralPath $root -PathType Container)) {
        return
    }

    if ($PSCmdlet.ParameterSetName -eq 'ById') {
        if ($OperationId -eq [guid]::Empty) {
            throw 'OperationId cannot be an empty GUID.'
        }
        $path = Join-Path -Path $root -ChildPath (
            '{0}\operation.json' -f $OperationId.ToString('D')
        )
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            return
        }
        return Read-KNATOperationRecord -Path $path
    }

    $records = New-Object System.Collections.Generic.List[object]
    foreach ($directory in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction Stop)) {
        $path = Join-Path -Path $directory.FullName -ChildPath 'operation.json'
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            continue
        }
        $operation = Read-KNATOperationRecord -Path $path
        if (-not [string]::IsNullOrWhiteSpace($FunctionName) -and
            $operation.Function -ne $FunctionName) {
            continue
        }
        if (-not [string]::IsNullOrWhiteSpace($Status) -and
            $operation.Status -ne $Status) {
            continue
        }
        $records.Add($operation)
    }

    # Sort on UTC so operations that start in the repeated hour after a daylight-saving change keep
    # their real order.
    return @(
        $records |
            Sort-Object -Property @{ Expression = { ([datetime]$_.StartTime).ToUniversalTime() }; Descending = $true } |
            Select-Object -First $Tail
    )
}
