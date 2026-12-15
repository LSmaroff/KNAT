function New-KNATTaniumOperationContext {
    <#
    .SYNOPSIS
        Starts the operation record of a Tanium command and returns its running context.

    .DESCRIPTION
        Follows the record pattern of Invoke-KNATDRAGroupMove: resolves (and creates) the
        operation root, writes operation.json with Status Running and a first progress event,
        and returns a KNAT.Tanium.OperationContext that Add-KNATTaniumTargetResult and
        Complete-KNATTaniumOperation update. Cached reads use Category Tanium and -ReadOnly;
        live questions use Category TaniumLiveQuestion and -StateChanging (endpoints run a
        sensor), never with Changed = $true. The context holds counts, paths and times only:
        no token, header, request body or cursor.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$FunctionName,

        [Parameter(Mandatory)]
        [ValidateSet('Tanium', 'TaniumLiveQuestion')]
        [string]$Category,

        [switch]$StateChanging,

        [Parameter(Mandatory)]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$TargetCount,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$OperationRoot,

        [ValidateNotNullOrEmpty()]
        [string]$Message = 'Tanium Gateway operation started.'
    )

    $root = Get-KNATOperationRoot -OperationRoot $OperationRoot -EnsureExists
    $context = [pscustomobject]@{
        SchemaVersion  = '1.0'
        OperationId    = [guid]::NewGuid()
        OperationRoot  = $root
        FunctionName   = $FunctionName
        Category       = $Category
        StateChanging  = [bool]$StateChanging
        StartTime      = [datetime]::Now
        TargetCount    = $TargetCount
        CompletedCount = 0
        SucceededCount = 0
        FailedCount    = 0
        SkippedCount   = 0
        CancelledCount = 0
        TimedOutCount  = 0
        ReportPath     = $null
        Status         = 'Running'
        Finalized      = $false
    }
    $context.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.OperationContext')

    $mode = if ($StateChanging) { @{ StateChanging = $true } } else { @{ ReadOnly = $true } }
    $operation = New-KNATOperation @mode -FunctionName $FunctionName -Category $Category `
        -OperationId $context.OperationId -StartTime $context.StartTime -TargetCount $TargetCount -Status Running
    $null = Save-KNATOperationRecord -Operation $operation -OperationRoot $root
    $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $context.OperationId `
            -FunctionName $FunctionName -Status Running -TotalCount $TargetCount -Message $Message) -OperationRoot $root
    return $context
}
