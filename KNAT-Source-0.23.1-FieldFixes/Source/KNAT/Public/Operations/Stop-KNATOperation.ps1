function Stop-KNATOperation {
    <#
    .SYNOPSIS
        Requests cancellation of a running KNAT operation.

    .DESCRIPTION
        Writes an operation-scoped cancellation request. Cooperative KNAT workers
        stop scheduling new targets after observing the request. This command does
        not claim that already submitted remote work has stopped.

        Invoke-KNATDRAGroupMove reads the request between rows: the row being submitted
        or verified finishes and keeps its outcome, and every later row is recorded as
        Cancelled and is not submitted.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][guid]$OperationId,
        [string]$OperationRoot
    )

    if ($OperationId -eq [guid]::Empty) {
        throw 'OperationId cannot be an empty GUID.'
    }

    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot
    $operationDirectory = Join-Path -Path $root -ChildPath $OperationId.ToString('D')
    if (-not (Test-Path -LiteralPath $operationDirectory -PathType Container)) {
        throw "KNAT operation directory was not found: $operationDirectory"
    }

    $path = Get-KNATCancellationRequestPath -OperationId $OperationId -OperationRoot $root
    if ($PSCmdlet.ShouldProcess($OperationId.ToString('D'), 'Request KNAT operation cancellation')) {
        $requestedBy = [Environment]::UserName
        try {
            $requestedBy = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        }
        catch {
            $requestedBy = [Environment]::UserName
        }

        $record = [pscustomobject][ordered]@{
            SchemaVersion = '1.0'
            OperationId   = $OperationId.ToString('D')
            RequestedAt   = [datetimeoffset]::Now
            RequestedBy   = $requestedBy
            SourceComputer = [Environment]::MachineName
            ProcessId     = $PID
        }
        Write-KNATJsonFile -Path $path -InputObject $record
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        OperationId   = $OperationId
        CancellationPath = $path
        Requested     = (Test-Path -LiteralPath $path -PathType Leaf)
        RequestedAt   = [datetimeoffset]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.CancellationRequest')
    return $result
}
