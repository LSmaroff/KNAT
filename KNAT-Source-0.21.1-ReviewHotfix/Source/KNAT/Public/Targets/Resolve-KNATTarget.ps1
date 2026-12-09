function Resolve-KNATTarget {
    <#
    .SYNOPSIS
        Normalizes and validates local or remote computer targets.

    .DESCRIPTION
        Converts strings or objects with ComputerName, DnsHostName, or Name
        properties into KNAT.Target records. Invalid and duplicate inputs remain
        visible. Duplicate targets are not eligible for execution unless
        KeepDuplicates is specified. No network connection is performed.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [AllowEmptyCollection()][object[]]$InputObject,
        [switch]$AllowIPAddress,
        [switch]$KeepDuplicates,
        [ValidateRange(1, 1000)][int]$MaximumTargets = 1000,
        [string]$InputSource = 'Direct'
    )

    begin {
        $items = New-Object System.Collections.Generic.List[object]
    }
    process {
        foreach ($item in $InputObject) {
            $items.Add($item)
        }
    }
    end {
        return Resolve-KNATTargetCollection `
            -InputObjects $items.ToArray() `
            -InputSource $InputSource `
            -AllowIPAddress:$AllowIPAddress `
            -KeepDuplicates:$KeepDuplicates `
            -MaximumTargets $MaximumTargets
    }
}
