function Update-KNATTaniumQuestionState {
    <#
    .SYNOPSIS
        Copies the answer of a live-question request or refresh into the question state.

    .DESCRIPTION
        Keeps the non-null edge nodes (LastNodes), the last collectionInfo (LastCollectionInfo),
        pageInfo.hasNextPage and the newest collectionInfo.startCursor (a refresh may return a
        new one; an empty value keeps the previous cursor). Partial-result warnings of the
        response are added to the state's warnings. The cursor stays in memory only; it is never
        written to an operation record.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [object]$State,

        [Parameter(Mandatory)]
        [object]$Response
    )

    $connection = Get-KNATTaniumJsonValue -InputObject $Response.Data -Path 'endpoints'
    $State.LastNodes = @(
        foreach ($edge in @(Get-KNATTaniumJsonValue -InputObject $connection -Path 'edges')) {
            $node = Get-KNATTaniumJsonValue -InputObject $edge -Path 'node'
            if ($null -ne $node) {
                $node
            }
        }
    )
    $State.LastCollectionInfo = Get-KNATTaniumJsonValue -InputObject $connection -Path 'collectionInfo'
    $hasNextPage = Get-KNATTaniumJsonValue -InputObject $connection -Path 'pageInfo.hasNextPage'
    $State.HasNextPage = ($hasNextPage -is [bool] -and $hasNextPage)
    $cursor = Get-KNATTaniumJsonValue -InputObject $State.LastCollectionInfo -Path 'startCursor'
    if (-not [string]::IsNullOrEmpty([string]$cursor)) {
        $State.StartCursor = [string]$cursor
    }
    foreach ($warning in @($Response.Warnings)) {
        $State.Warnings.Add([string]$warning)
    }
}
