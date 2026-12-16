function Remove-KNATCimQueryContext {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][object]$Context
    )

    if ($Context.PSObject.TypeNames -notcontains 'KNAT.CimQueryContext') {
        throw 'Context must be a KNAT.CimQueryContext object.'
    }
    if (-not $Context.IsDisposed -and $Context.OwnsSession -and $null -ne $Context.CimSession) {
        Remove-CimSession -CimSession $Context.CimSession -ErrorAction SilentlyContinue
    }
    $Context.IsDisposed = $true
}
