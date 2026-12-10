function Get-KNATGuiResultNotice {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][AllowEmptyCollection()][object[]]$InputObject
    )

    $notices = New-Object 'System.Collections.Generic.List[string]'
    foreach ($item in @($InputObject)) {
        if ($null -eq $item) {
            continue
        }

        $candidate = $item
        $dataProperty = $item.PSObject.Properties['Data']
        if ($null -ne $dataProperty -and $null -ne $dataProperty.Value) {
            $candidate = $dataProperty.Value
        }

        $truncatedProperty = $candidate.PSObject.Properties['Truncated']
        if ($null -ne $truncatedProperty -and [bool]$truncatedProperty.Value) {
            $notices.Add('The response reached its result limit and may be truncated.')
        }

        $completeProperty = $candidate.PSObject.Properties['IsComplete']
        if ($null -ne $completeProperty -and -not [bool]$completeProperty.Value) {
            $notices.Add('The response reports incomplete directory results.')
        }

        $warningProperty = $candidate.PSObject.Properties['Warnings']
        if ($null -ne $warningProperty) {
            foreach ($warning in @($warningProperty.Value)) {
                $warningText = [string]$warning
                if (-not [string]::IsNullOrWhiteSpace($warningText)) {
                    $notices.Add($warningText.Trim())
                }
            }
        }

        $submissionProperty = $candidate.PSObject.Properties['SubmissionState']
        if ($null -ne $submissionProperty -and [string]$submissionProperty.Value -eq 'NotSubmitted') {
            $notices.Add('The DRA handoff artifact is local only and has not been submitted.')
        }
    }

    if ($notices.Count -eq 0) {
        return $null
    }
    return [string](@($notices | Select-Object -Unique) -join ' ')
}
